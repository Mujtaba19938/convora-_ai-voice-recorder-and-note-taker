import 'package:convora/features/billing/plans.dart';
import 'package:flutter/foundation.dart';

/// Where a recording is in the transcribe → summarize pipeline.
///
/// `waiting` is for the internet: it goes on by itself once there is some.
enum AiStatus {
  none,
  transcribing,
  rewriting,
  summarizing,
  waiting,
  done,
  failed,
}

/// How often a to-do comes back once done.
enum Repeat { none, daily, weekdays, weekly, monthly }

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
    this.repeat = Repeat.none,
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
      repeat: due == null
          ? Repeat.none
          : Repeat.values.asNameMap()[json['repeat']] ?? Repeat.none,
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

  /// How often it comes back; only a to-do with a [due] day repeats.
  final Repeat repeat;

  bool get repeats => repeat != Repeat.none && due != null;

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
    DateTime? due,
    Repeat? repeat,
  }) => ActionItem(
    text: text,
    due: due ?? this.due,
    dueHasTime: dueHasTime,
    done: done ?? this.done,
    remindAt: clearReminder ? null : remindAt ?? this.remindAt,
    reminderOff: reminderOff ?? (remindAt == null && this.reminderOff),
    repeat: repeat ?? this.repeat,
  );

  Map<String, Object?> toJson() => {
    'text': text,
    'due': due == null ? null : _formatDue(due!, dueHasTime),
    'done': done,
    'remindAtMs': remindAt?.toUtc().millisecondsSinceEpoch,
    if (reminderOff) 'reminderOff': true,
    if (repeat != Repeat.none) 'repeat': repeat.name,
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
      other.reminderOff == reminderOff &&
      other.repeat == repeat;

  @override
  int get hashCode =>
      Object.hash(text, due, dueHasTime, done, remindAt, reminderOff, repeat);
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

/// A request went past what the user's plan allows this month.
final class AiPlanLimit extends AiFailure {
  const new(this.limit, {this.plan = Plan.free});

  final PlanLimitKind limit;

  /// The plan the server says the user is on.
  final Plan plan;

  @override
  String get message => 'This is past what your plan allows this month.';
}

/// A stretch of the recording and the words spoken in it, from the
/// transcriber; lets a transcript line play from where it was said.
@immutable
class TranscriptSegment {
  const new({required this.start, required this.end, required this.text});

  /// Reads the app's compact form, or the backend's seconds form.
  /// Returns null for anything unusable.
  static TranscriptSegment? tryParse(Object? json) {
    if (json is! Map<String, Object?>) return null;
    final text = json['t'] ?? json['text'];
    if (text is! String || text.trim().isEmpty) return null;
    Duration? at(String ms, String sec) => switch ((json[ms], json[sec])) {
      (final int v, _) => Duration(milliseconds: v),
      (_, final num v) => Duration(milliseconds: (v * 1000).round()),
      _ => null,
    };
    final start = at('s', 'start');
    final end = at('e', 'end');
    if (start == null || end == null || end < start) return null;
    return TranscriptSegment(start: start, end: end, text: text.trim());
  }

  final Duration start;
  final Duration end;
  final String text;

  Map<String, Object?> toJson() => {
    's': start.inMilliseconds,
    'e': end.inMilliseconds,
    't': text,
  };

  @override
  bool operator ==(Object other) =>
      other is TranscriptSegment &&
      other.start == start &&
      other.end == end &&
      other.text == text;

  @override
  int get hashCode => Object.hash(start, end, text);
}

/// Reads a list of segments, skipping bad entries.
List<TranscriptSegment> parseSegments(Object? json) => [
  if (json is List)
    for (final item in json) ?TranscriptSegment.tryParse(item),
];

/// What the transcriber heard: the text, and when each piece was said.
typedef Transcription = ({String text, List<TranscriptSegment> segments});

/// The kinds of notes a recording can be turned into, besides its summary.
enum NoteStyle { minutes, lecture, study, email }

/// One part of [StyledNote]: a heading with prose and/or bullets.
@immutable
class NoteSection {
  const new({required this.heading, this.text = '', this.bullets = const []});

  static NoteSection? fromJson(Object? json) {
    if (json is! Map<String, Object?>) return null;
    final heading = (json['heading'] as String?)?.trim() ?? '';
    final text = (json['text'] as String?)?.trim() ?? '';
    final bullets = AiSummary._strings(json['bullets']);
    if (heading.isEmpty && text.isEmpty && bullets.isEmpty) return null;
    return NoteSection(heading: heading, text: text, bullets: bullets);
  }

  final String heading;
  final String text;
  final List<String> bullets;

  Map<String, Object?> toJson() => {
    'heading': heading,
    'text': text,
    'bullets': bullets,
  };

  @override
  bool operator ==(Object other) =>
      other is NoteSection &&
      other.heading == heading &&
      other.text == text &&
      listEquals(other.bullets, bullets);

  @override
  int get hashCode => Object.hash(heading, text, Object.hashAll(bullets));
}

/// A question and its answer, for studying.
typedef Flashcard = ({String question, String answer});

/// Notes in one [NoteStyle], made from a recording's transcript.
@immutable
class StyledNote {
  const new({
    required this.title,
    this.sections = const [],
    this.flashcards = const [],
  });

  /// Reads the backend's reply or saved notes; null when there's nothing.
  static StyledNote? fromJson(Object? json) {
    if (json is! Map<String, Object?>) return null;
    final sections = [
      if (json['sections'] case final List<Object?> list)
        for (final s in list) ?NoteSection.fromJson(s),
    ];
    final flashcards = <Flashcard>[
      if (json['flashcards'] case final List<Object?> list)
        for (final c in list)
          if (c case {'question': final String q, 'answer': final String a}
              when q.trim().isNotEmpty && a.trim().isNotEmpty)
            (question: q.trim(), answer: a.trim()),
    ];
    if (sections.isEmpty && flashcards.isEmpty) return null;
    return StyledNote(
      title: (json['title'] as String?)?.trim() ?? '',
      sections: sections,
      flashcards: flashcards,
    );
  }

  final String title;
  final List<NoteSection> sections;
  final List<Flashcard> flashcards;

  Map<String, Object?> toJson() => {
    'title': title,
    'sections': [for (final s in sections) s.toJson()],
    if (flashcards.isNotEmpty)
      'flashcards': [
        for (final c in flashcards)
          {'question': c.question, 'answer': c.answer},
      ],
  };

  /// The notes as text, to copy or share. [cardsHeading] titles the
  /// flashcards; [questionLabel] and [answerLabel] start their lines.
  String toPlainText({
    String cardsHeading = 'Flashcards',
    String questionLabel = 'Q',
    String answerLabel = 'A',
  }) {
    final out = StringBuffer();
    if (title.isNotEmpty) out.writeln(title);
    for (final s in sections) {
      if (out.isNotEmpty) out.writeln();
      if (s.heading.isNotEmpty) out.writeln(s.heading);
      if (s.text.isNotEmpty) out.writeln(s.text);
      for (final b in s.bullets) {
        out.writeln('• $b');
      }
    }
    if (flashcards.isNotEmpty) {
      out
        ..writeln()
        ..writeln(cardsHeading);
      for (final c in flashcards) {
        out
          ..writeln('$questionLabel: ${c.question}')
          ..writeln('$answerLabel: ${c.answer}');
      }
    }
    return out.toString().trimRight();
  }

  @override
  bool operator ==(Object other) =>
      other is StyledNote &&
      other.title == title &&
      listEquals(other.sections, sections) &&
      listEquals(other.flashcards, flashcards);

  @override
  int get hashCode =>
      Object.hash(title, Object.hashAll(sections), Object.hashAll(flashcards));
}

/// Saved notes by style, skipping unknown styles and empty notes.
Map<NoteStyle, StyledNote> parseNotes(Object? json) {
  if (json is! Map<String, Object?>) return const {};
  final styles = NoteStyle.values.asNameMap();
  return {
    for (final MapEntry(:key, :value) in json.entries)
      ?styles[key]: ?StyledNote.fromJson(value),
  };
}
