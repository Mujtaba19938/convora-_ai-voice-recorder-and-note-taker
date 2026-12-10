import 'package:flutter/foundation.dart';

/// Where a recording is in the transcribe → summarize pipeline.
enum AiStatus { none, transcribing, rewriting, summarizing, done, failed }

/// One to-do from a recording: an action item the speaker mentioned, which
/// the user can tick off and be reminded about.
@immutable
class ActionItem {
  const new({
    required this.text,
    this.due,
    this.dueHasTime = false,
    this.done = false,
    this.remindAt,
    this.reminderOff = false,
  });

  /// Reads a saved or backend to-do map (`text`, `due`, `done`,
  /// `remindAtMs`, `reminderOff`), or a bare string as summaries saved
  /// before 0.12 have it. Null when there's no text.
  static ActionItem? fromJson(Object? json) {
    if (json is String) {
      final text = json.trim();
      return text.isEmpty ? null : ActionItem(text: text);
    }
    if (json is! Map<String, Object?>) return null;
    final text = (json['text'] as String?)?.trim() ?? '';
    if (text.isEmpty) return null;
    final due = parseDue(json['due']);
    final remindMs = json['remindAtMs'];
    return ActionItem(
      text: text,
      due: due?.at,
      dueHasTime: due?.hasTime ?? false,
      done: json['done'] == true,
      remindAt: remindMs is int
          ? DateTime.fromMillisecondsSinceEpoch(remindMs, isUtc: true).toLocal()
          : null,
      reminderOff: json['reminderOff'] == true,
    );
  }

  final String text;

  /// When the speaker said it's due, in local wall-clock time; midnight of
  /// that day when only a day was said ([dueHasTime] false).
  final DateTime? due;
  final bool dueHasTime;
  final bool done;

  /// A reminder time the user picked; it replaces the automatic one.
  final DateTime? remindAt;

  /// Whether the user turned this to-do's reminder off, automatic included.
  final bool reminderOff;

  /// Parses the backend's `"YYYY-MM-DD"` or `"YYYY-MM-DDTHH:MM"`.
  static ({DateTime at, bool hasTime})? parseDue(Object? value) {
    if (value is! String) return null;
    final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})(?:T(\d{2}):(\d{2}))?$')
        .firstMatch(value.trim());
    if (m == null) return null;
    int part(int i) => int.parse(m.group(i)!);
    final hasTime = m.group(4) != null;
    final month = part(2);
    final day = part(3);
    final hour = hasTime ? part(4) : 0;
    final minute = hasTime ? part(5) : 0;
    if (month < 1 || month > 12 || day < 1 || day > 31) return null;
    if (hour > 23 || minute > 59) return null;
    return (at: DateTime(part(1), month, day, hour, minute), hasTime: hasTime);
  }

  /// A copy with the given changes. Picking a [remindAt] turns the reminder
  /// back on; [clearReminder] forgets a picked time.
  ActionItem copyWith({
    bool? done,
    DateTime? remindAt,
    bool clearReminder = false,
    bool? reminderOff,
  }) => ActionItem(
    text: text,
    due: due,
    dueHasTime: dueHasTime,
    done: done ?? this.done,
    remindAt: clearReminder ? null : remindAt ?? this.remindAt,
    reminderOff: reminderOff ?? (remindAt == null && this.reminderOff),
  );

  Map<String, Object?> toJson() => {
    'text': text,
    'due': due == null ? null : _formatDue(due!, dueHasTime),
    'done': done,
    'remindAtMs': remindAt?.toUtc().millisecondsSinceEpoch,
    if (reminderOff) 'reminderOff': true,
  };

  static String _formatDue(DateTime d, bool withTime) {
    String two(int n) => n.toString().padLeft(2, '0');
    final day =
        '${d.year.toString().padLeft(4, '0')}-${two(d.month)}-'
        '${two(d.day)}';
    return withTime ? '${day}T${two(d.hour)}:${two(d.minute)}' : day;
  }

  @override
  bool operator ==(Object other) =>
      other is ActionItem &&
      other.text == text &&
      other.due == due &&
      other.dueHasTime == dueHasTime &&
      other.done == done &&
      other.remindAt == remindAt &&
      other.reminderOff == reminderOff;

  @override
  int get hashCode =>
      Object.hash(text, due, dueHasTime, done, remindAt, reminderOff);
}

/// Claude's structured summary of one recording.
@immutable
class AiSummary {
  const new({
    required this.title,
    required this.overview,
    this.keyPoints = const [],
    this.actionItems = const [],
  });

  /// Reads the backend's reply or a saved summary. Action items come from
  /// `tasks` (0.12 and later) or the older `actionItems` strings.
  factory fromJson(Map<String, Object?> json) {
    final tasks = json['tasks'];
    final source = tasks is List ? tasks : json['actionItems'];
    return AiSummary(
      title: (json['title'] as String?)?.trim() ?? '',
      overview: (json['overview'] as String?)?.trim() ?? '',
      keyPoints: _strings(json['keyPoints']),
      actionItems: [
        if (source is List)
          for (final item in source) ?ActionItem.fromJson(item),
      ],
    );
  }

  final String title;
  final String overview;
  final List<String> keyPoints;
  final List<ActionItem> actionItems;

  AiSummary copyWith({List<ActionItem>? actionItems}) => AiSummary(
    title: title,
    overview: overview,
    keyPoints: keyPoints,
    actionItems: actionItems ?? this.actionItems,
  );

  Map<String, Object?> toJson() => {
    'title': title,
    'overview': overview,
    'keyPoints': keyPoints,
    'tasks': [for (final a in actionItems) a.toJson()],
  };

  /// Plain-text version for copying, with the list headings given.
  String toPlainText({
    String keyPointsHeading = 'Key points',
    String actionItemsHeading = 'Action items',
  }) {
    final b = StringBuffer()
      ..writeln(title)
      ..writeln()
      ..writeln(overview);
    if (keyPoints.isNotEmpty) {
      b
        ..writeln()
        ..writeln(keyPointsHeading);
      for (final p in keyPoints) {
        b.writeln('• $p');
      }
    }
    if (actionItems.isNotEmpty) {
      b
        ..writeln()
        ..writeln(actionItemsHeading);
      for (final a in actionItems) {
        b.writeln('${a.done ? '✓' : '•'} ${a.text}');
      }
    }
    return b.toString().trim();
  }

  static List<String> _strings(Object? value) => [
    if (value is List)
      for (final v in value)
        if (v is String && v.trim().isNotEmpty) v.trim(),
  ];
}

/// Why an AI step failed, as something the UI can explain.
sealed class AiFailure implements Exception {
  const new();

  String get message;
}

final class AiNotConfigured extends AiFailure {
  const new();

  @override
  String get message =>
      "AI isn't set up yet. Add the API keys to the Convora backend.";
}

final class AiTooLong extends AiFailure {
  const new();

  @override
  String get message => 'This recording is too long to transcribe.';
}

final class AiNetworkFailure extends AiFailure {
  const new();

  @override
  String get message => "Couldn't reach the AI service. Check your connection.";
}

final class AiServerFailure extends AiFailure {
  const new(this.message, {this.code});

  @override
  final String message;

  /// The backend's error code, such as `ai_failed`, when it sent one.
  final String? code;
}
