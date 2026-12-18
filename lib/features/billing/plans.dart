import 'package:flutter/foundation.dart';

/// The subscription plans. The server decides which one a user has.
enum Plan {
  free,
  pro,
  ultra;

  static Plan parse(Object? value) => switch (value) {
    'pro' => Plan.pro,
    'ultra' => Plan.ultra,
    _ => Plan.free,
  };

  bool isAtLeast(Plan other) => index >= other.index;
}

/// Which of a plan's limits a request ran into.
enum PlanLimitKind {
  transcriptions,
  minutes,
  length,
  messages,
  files,
  backup,
  summaries,
  rewrites;

  static PlanLimitKind parse(Object? value) => PlanLimitKind.values.firstWhere(
    (k) => k.name == value,
    orElse: () => PlanLimitKind.messages,
  );
}

/// What the cloud backup keeps on a plan.
enum BackupLevel { none, text, all }

/// What a plan allows each month; mirrors PLAN_LIMITS on the server.
@immutable
class PlanLimits {
  const new({
    required this.transcriptions,
    required this.minutes,
    required this.maxMinutes,
    required this.messages,
    required this.files,
    required this.backup,
    required this.beta,
  });

  factory of(Plan plan) => switch (plan) {
    Plan.free => const PlanLimits(
      transcriptions: 15,
      minutes: null,
      maxMinutes: 30,
      messages: 20,
      files: 3,
      backup: BackupLevel.none,
      beta: false,
    ),
    Plan.pro => const PlanLimits(
      transcriptions: null,
      minutes: 1500,
      maxMinutes: 50,
      messages: 300,
      files: 3,
      backup: BackupLevel.text,
      beta: false,
    ),
    Plan.ultra => const PlanLimits(
      transcriptions: null,
      minutes: 6000,
      maxMinutes: 50,
      messages: 1500,
      files: 10,
      backup: BackupLevel.all,
      beta: true,
    ),
  };

  /// The server's limits, falling back to [plan]'s known ones field by field.
  factory fromJson(Object? json, Plan plan) {
    final known = PlanLimits.of(plan);
    if (json is! Map<String, Object?>) return known;
    int? count(String key, int? fallback) => switch (json[key]) {
      final num n => n.toInt(),
      null when json.containsKey(key) => null,
      _ => fallback,
    };
    return PlanLimits(
      transcriptions: count('transcriptions', known.transcriptions),
      minutes: count('minutes', known.minutes),
      maxMinutes: count('maxMinutes', known.maxMinutes) ?? known.maxMinutes,
      messages: count('messages', known.messages) ?? known.messages,
      files: count('files', known.files) ?? known.files,
      backup: switch (json['backup']) {
        'none' => BackupLevel.none,
        'text' => BackupLevel.text,
        'all' => BackupLevel.all,
        _ => known.backup,
      },
      beta: json['beta'] is bool ? json['beta']! as bool : known.beta,
    );
  }

  /// Transcriptions a month; null when [minutes] count instead.
  final int? transcriptions;

  /// Transcribed minutes a month; null when [transcriptions] count instead.
  final int? minutes;

  /// The longest recording one transcription may be, in minutes.
  final int maxMinutes;

  /// Chat questions plus notes made, a month.
  final int messages;

  /// Photos and files per recording.
  final int files;

  final BackupLevel backup;

  /// Whether new features show up early.
  final bool beta;

  @override
  bool operator ==(Object other) =>
      other is PlanLimits &&
      other.transcriptions == transcriptions &&
      other.minutes == minutes &&
      other.maxMinutes == maxMinutes &&
      other.messages == messages &&
      other.files == files &&
      other.backup == backup &&
      other.beta == beta;

  @override
  int get hashCode => Object.hash(
    transcriptions,
    minutes,
    maxMinutes,
    messages,
    files,
    backup,
    beta,
  );
}

/// What the user used this calendar month.
@immutable
class PlanUsage {
  const new({this.transcriptions = 0, this.minutes = 0, this.messages = 0});

  factory fromJson(Object? json) {
    if (json is! Map<String, Object?>) return const PlanUsage();
    num n(String key) => switch (json[key]) {
      final num v => v,
      final String v => num.tryParse(v) ?? 0,
      _ => 0,
    };
    return PlanUsage(
      transcriptions: n('transcriptions').toInt(),
      minutes: n('minutes').toDouble(),
      messages: n('messages').toInt(),
    );
  }

  final int transcriptions;
  final double minutes;
  final int messages;

  @override
  bool operator ==(Object other) =>
      other is PlanUsage &&
      other.transcriptions == transcriptions &&
      other.minutes == minutes &&
      other.messages == messages;

  @override
  int get hashCode => Object.hash(transcriptions, minutes, messages);
}

/// The signed-in user's plan, as the server's `/plan` route tells it.
@immutable
class PlanInfo {
  const new({
    required this.plan,
    required this.limits,
    this.usage = const PlanUsage(),
    this.expiresAt,
  });

  factory free() => PlanInfo(plan: Plan.free, limits: PlanLimits.of(Plan.free));

  factory fromJson(Map<String, Object?> json) {
    final plan = Plan.parse(json['plan']);
    return PlanInfo(
      plan: plan,
      limits: PlanLimits.fromJson(json['limits'], plan),
      usage: PlanUsage.fromJson(json['usage']),
      expiresAt: switch (json['expiresAt']) {
        final String s => DateTime.tryParse(s)?.toLocal(),
        _ => null,
      },
    );
  }

  final Plan plan;
  final PlanLimits limits;
  final PlanUsage usage;

  /// When a paid plan ends unless it renews; null on Free.
  final DateTime? expiresAt;

  @override
  bool operator ==(Object other) =>
      other is PlanInfo &&
      other.plan == plan &&
      other.limits == limits &&
      other.usage == usage &&
      other.expiresAt == expiresAt;

  @override
  int get hashCode => Object.hash(plan, limits, usage, expiresAt);
}

/// Something the user can buy: a paid plan, billed monthly or yearly.
@immutable
class PlanOffer {
  const new({
    required this.plan,
    required this.yearly,
    required this.price,
    this.trialDays = 0,
    this.handle,
  });

  final Plan plan;
  final bool yearly;

  /// The store's price in the user's currency, e.g. "Rs 2,250".
  final String price;

  /// Free days before the first charge; 0 when there's no trial.
  final int trialDays;

  /// The store's own object for this offer.
  final Object? handle;
}

/// How a purchase ended.
enum PurchaseOutcome { bought, cancelled }

/// A purchase or restore that failed for a reason worth telling.
final class BillingFailure implements Exception {
  const new(this.reason);

  final String reason;

  @override
  String toString() => 'BillingFailure($reason)';
}
