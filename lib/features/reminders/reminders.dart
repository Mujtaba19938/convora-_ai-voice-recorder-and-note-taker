import 'dart:async';
import 'dart:ui' show Color;

import 'package:convora/features/ai/ai_models.dart';
import 'package:convora/features/library/recordings_repository.dart';
import 'package:convora/features/recording/recorder_service.dart';
import 'package:convora/l10n/l10n.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

/// One phone reminder for a to-do.
typedef Reminder = ({
  int id,
  DateTime at,
  String title,
  String body,
  String recordingId,
});

/// Schedules phone notifications for to-do reminders.
///
/// The recordings are the source of truth; [ReminderKeeper] makes the
/// phone's pending reminders match them.
abstract interface class ReminderScheduler {
  /// Sets up the plugin; [onTap] gets the recording id of a tapped reminder.
  Future<void> init({required void Function(String recordingId) onTap});

  /// The recording id of the reminder the app was opened from, if any.
  Future<String?> launchRecordingId();

  Future<void> schedule(Reminder reminder, {required String channelName});

  Future<void> cancel(int id);

  /// Ids of reminders the phone has waiting.
  Future<Set<int>> pending();

  /// Asks to show notifications; true when allowed.
  Future<bool> requestPermission();
}

bool get _onAndroid =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

class PluginReminderScheduler implements ReminderScheduler {
  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;

  static const _channelId = 'convora_reminders';
  static const _brand = Color(0xFF2F5D4E);

  @override
  Future<void> init({required void Function(String recordingId) onTap}) async {
    if (_ready) return;
    tz_data.initializeTimeZones();
    try {
      final zone = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(zone.identifier));
    } on Object catch (e) {
      // Unknown zone name: fall back to UTC offsets, still the right instant.
      debugPrint('Time zone lookup failed: $e');
    }
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@drawable/ic_stat_convora'),
      ),
      onDidReceiveNotificationResponse: (response) {
        final id = response.payload;
        if (id != null && id.isNotEmpty) onTap(id);
      },
    );
    _ready = true;
  }

  @override
  Future<String?> launchRecordingId() async {
    final details = await _plugin.getNotificationAppLaunchDetails();
    if (details?.didNotificationLaunchApp != true) return null;
    final id = details?.notificationResponse?.payload;
    return id == null || id.isEmpty ? null : id;
  }

  @override
  Future<void> schedule(Reminder reminder, {required String channelName}) =>
      _plugin.zonedSchedule(
        id: reminder.id,
        scheduledDate: tz.TZDateTime.from(reminder.at, tz.local),
        title: reminder.title,
        body: reminder.body,
        payload: reminder.recordingId,
        // Inexact needs no alarm permission; a few minutes late is fine.
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            _channelId,
            channelName,
            importance: Importance.high,
            priority: Priority.high,
            color: _brand,
            category: AndroidNotificationCategory.reminder,
            styleInformation: const BigTextStyleInformation(''),
          ),
        ),
      );

  @override
  Future<void> cancel(int id) => _plugin.cancel(id: id);

  @override
  Future<Set<int>> pending() async => {
    for (final p in await _plugin.pendingNotificationRequests()) p.id,
  };

  @override
  Future<bool> requestPermission() async {
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android == null) return false;
    if (await android.areNotificationsEnabled() ?? false) return true;
    return await android.requestNotificationsPermission() ?? false;
  }
}

/// For platforms without reminders.
class NoReminderScheduler implements ReminderScheduler {
  const new();

  @override
  Future<void> init({required void Function(String recordingId) onTap}) async {}

  @override
  Future<String?> launchRecordingId() async => null;

  @override
  Future<void> schedule(
    Reminder reminder, {
    required String channelName,
  }) async {}

  @override
  Future<void> cancel(int id) async {}

  @override
  Future<Set<int>> pending() async => const {};

  @override
  Future<bool> requestPermission() async => false;
}

/// In-memory stand-in for tests.
class FakeReminderScheduler implements ReminderScheduler {
  final scheduled = <int, Reminder>{};
  bool allowed = true;
  int permissionRequests = 0;
  String? launchedFrom;
  void Function(String recordingId)? _onTap;

  /// Simulates tapping the reminder for [recordingId].
  void tap(String recordingId) => _onTap?.call(recordingId);

  @override
  Future<void> init({required void Function(String recordingId) onTap}) async =>
      _onTap = onTap;

  @override
  Future<String?> launchRecordingId() async => launchedFrom;

  @override
  Future<void> schedule(
    Reminder reminder, {
    required String channelName,
  }) async => scheduled[reminder.id] = reminder;

  @override
  Future<void> cancel(int id) async => scheduled.remove(id);

  @override
  Future<Set<int>> pending() async => scheduled.keys.toSet();

  @override
  Future<bool> requestPermission() async {
    permissionRequests++;
    return allowed;
  }
}

final reminderSchedulerProvider = Provider<ReminderScheduler>(
  (ref) => _onAndroid ? PluginReminderScheduler() : const NoReminderScheduler(),
);

/// The notification id for action item [index] of recording [recordingId]:
/// stable across launches (FNV-1a), kept clear of the recording
/// notification's id.
int reminderId(String recordingId, int index) {
  var hash = 0x811c9dc5;
  for (final unit in '$recordingId#$index'.codeUnits) {
    hash = ((hash ^ unit) * 0x01000193) & 0x7fffffff;
  }
  return hash < 1000 ? hash + 1000 : hash;
}

/// The reminders the recordings ask for: open to-dos whose reminder time
/// is still ahead.
List<Reminder> wantedReminders(
  List<Recording> recordings,
  DateTime now,
  AppLocalizations l,
) => [
  for (final r in recordings)
    for (final (i, item)
        in (r.summary?.actionItems ?? const <ActionItem>[]).indexed)
      if (!item.done && item.remindAt != null && item.remindAt!.isAfter(now))
        (
          id: reminderId(r.id, i),
          at: item.remindAt!,
          title: item.text,
          body: l.reminderFrom(r.name),
          recordingId: r.id,
        ),
];

/// Keeps the phone's pending reminders in step with the to-dos: ticking
/// one done, deleting its recording or summarizing again cancels it.
///
/// Its state is the recording id of a tapped reminder, for the app to
/// open; [opened] clears it.
class ReminderKeeper extends Notifier<String?> {
  late final ReminderScheduler _scheduler;

  /// What this keeper last scheduled, by id.
  Map<int, Reminder>? _scheduled;
  Future<void> _queue = Future.value();

  @override
  String? build() {
    _scheduler = ref.read(reminderSchedulerProvider);
    ref.listen(recordingsProvider, (_, _) => _enqueue(_reconcile));
    _enqueue(_start);
    return null;
  }

  /// The app has opened the tapped reminder's recording.
  void opened() => state = null;

  void _enqueue(Future<void> Function() work) {
    _queue = _queue.then((_) async {
      if (!ref.mounted) return;
      try {
        await work();
      } on Object catch (e, st) {
        debugPrint('Reminders: $e\n$st');
      }
    });
  }

  Future<void> _start() async {
    await _scheduler.init(
      onTap: (id) {
        if (ref.mounted) state = id;
      },
    );
    final launched = await _scheduler.launchRecordingId();
    if (launched != null && ref.mounted) state = launched;
    await ref.read(recordingsProvider.notifier).ready;
    if (!ref.mounted) return;
    // First pass: drop anything the phone has that the to-dos no longer
    // want, then (re)schedule the rest.
    final wanted = _wanted();
    for (final id in await _scheduler.pending()) {
      if (!wanted.containsKey(id)) await _scheduler.cancel(id);
    }
    for (final r in wanted.values) {
      await _scheduler.schedule(r, channelName: _channelName);
    }
    _scheduled = wanted;
  }

  Future<void> _reconcile() async {
    final before = _scheduled;
    if (before == null) return; // _start does the first pass.
    final wanted = _wanted();
    for (final id in before.keys) {
      if (!wanted.containsKey(id)) await _scheduler.cancel(id);
    }
    for (final r in wanted.values) {
      if (before[r.id] != r) {
        await _scheduler.schedule(r, channelName: _channelName);
      }
    }
    _scheduled = wanted;
  }

  Map<int, Reminder> _wanted() => {
    for (final r in wantedReminders(
      ref.read(recordingsProvider),
      ref.read(clockProvider)(),
      ref.read(l10nProvider),
    ))
      r.id: r,
  };

  String get _channelName => ref.read(l10nProvider).remindersChannel;

  /// Waits for queued work; for tests.
  Future<void> flush() => _queue;
}

final NotifierProvider<ReminderKeeper, String?> reminderKeeperProvider =
    NotifierProvider<ReminderKeeper, String?>(ReminderKeeper.new);
