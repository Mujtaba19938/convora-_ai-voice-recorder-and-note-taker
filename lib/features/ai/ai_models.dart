import 'package:flutter/foundation.dart';

/// Where a recording is in the transcribe → summarize pipeline.
enum AiStatus { none, transcribing, rewriting, summarizing, done, failed }

/// Claude's structured summary of one recording.
@immutable
class AiSummary {
  const new({
    required this.title,
    required this.overview,
    this.keyPoints = const [],
    this.actionItems = const [],
  });

  factory fromJson(Map<String, Object?> json) => AiSummary(
    title: (json['title'] as String?)?.trim() ?? '',
    overview: (json['overview'] as String?)?.trim() ?? '',
    keyPoints: _strings(json['keyPoints']),
    actionItems: _strings(json['actionItems']),
  );

  final String title;
  final String overview;
  final List<String> keyPoints;
  final List<String> actionItems;

  Map<String, Object?> toJson() => {
    'title': title,
    'overview': overview,
    'keyPoints': keyPoints,
    'actionItems': actionItems,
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
        b.writeln('• $a');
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
