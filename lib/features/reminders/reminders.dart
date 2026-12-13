import 'dart:async';
import 'dart:ui' show Color;

import 'package:convora/features/ai/ai_models.dart';
import 'package:convora/features/library/recordings_repository.dart';
import 'package:convora/features/recording/recorder_service.dart';
import 'package:convora/features/reminders/manual_todos.dart';
import 'package:convora/features/reminders/todos.dart';
import 'package:convora/features/settings/settings_repository.dart';
import 'package:convora/l10n/l10n.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:intl/intl.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

/// One phone reminder for a to-do; `recordingId` is empty for a to-do
/// added by hand.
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

  /// Whether Android lets reminders come on the minute rather than
  /// whenever it next batches alarms.
  Future<bool> canBeExact();

  /// Opens Android's "Alarms & reminders" setting for Convora.
  Future<void> askForExact();

  /// Whether notifications are allowed, without asking.
  Future<bool> notificationsAllowed();

  /// The time zone reminders are scheduled in, e.g. "Asia/Karachi".
  String get timeZone;

  /// Why the time zone couldn't be read, if it couldn't.
  String? get setupProblem;
}

bool get _onAndroid =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

bool get _onIos => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

class PluginReminderScheduler implements ReminderScheduler {
  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;

  @override
  String? setupProblem;

  @override
  String get timeZone => tz.local.name;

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
      setupProblem = 'Time zone lookup failed: $e';
    }
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@drawable/ic_stat_convora'),
        // Ask when the first reminder is set, not when the app opens.
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestSoundPermission: false,
          requestBadgePermission: false,
        ),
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
  Future<void> schedule(
    Reminder reminder, {
    required String channelName,
  }) async => await _plugin.zonedSchedule(
    id: reminder.id,
    scheduledDate: tz.TZDateTime.from(reminder.at, tz.local),
    title: reminder.title,
    body: reminder.body,
    payload: reminder.recordingId,
    // On the minute when Android allows it; otherwise Android may
    // deliver it some minutes late.
    androidScheduleMode: await canBeExact()
        ? AndroidScheduleMode.exactAllowWhileIdle
        : AndroidScheduleMode.inexactAllowWhileIdle,
    notificationDetails: _details(channelName, reminder.body),
  );

  NotificationDetails _details(String channelName, String body) =>
      NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          channelName,
          importance: Importance.high,
          priority: Priority.high,
          color: _brand,
          category: AndroidNotificationCategory.reminder,
          // Long titles and bodies wrap when the reminder is opened out.
          styleInformation: BigTextStyleInformation(body),
        ),
        iOS: const DarwinNotificationDetails(),
      );

  @override
  Future<bool> notificationsAllowed() async {
    if (_ios case final ios?) {
      return (await ios.checkPermissions())?.isEnabled ?? false;
    }
    return await _android?.areNotificationsEnabled() ?? false;
  }

  @override
  Future<void> cancel(int id) => _plugin.cancel(id: id);

  @override
  Future<Set<int>> pending() async => {
    for (final p in await _plugin.pendingNotificationRequests()) p.id,
  };

  @override
  Future<bool> requestPermission() async {
    if (_ios case final ios?) {
      return await ios.requestPermissions(alert: true, sound: true) ?? false;
    }
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android == null) return false;
    if (await android.areNotificationsEnabled() ?? false) return true;
    return await android.requestNotificationsPermission() ?? false;
  }

  AndroidFlutterLocalNotificationsPlugin? get _android => _plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  IOSFlutterLocalNotificationsPlugin? get _ios => _plugin
      .resolvePlatformSpecificImplementation<
        IOSFlutterLocalNotificationsPlugin
      >();

  /// iPhone delivers scheduled notifications on time; only Android batches.
  @override
  Future<bool> canBeExact() async =>
      _ios != null ||
      (await _android?.canScheduleExactNotifications() ?? false);

  @override
  Future<void> askForExact() async {
    await _android?.requestExactAlarmsPermission();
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

  @override
  Future<bool> canBeExact() async => false;

  @override
  Future<void> askForExact() async {}

  @override
  String get timeZone => 'UTC';

  @override
  Future<bool> notificationsAllowed() async => false;

  @override
  String? get setupProblem => null;
}

/// In-memory stand-in for tests.
class FakeReminderScheduler implements ReminderScheduler {
  final scheduled = <int, Reminder>{};
  bool allowed = true;
  int permissionRequests = 0;

  /// Whether exact reminders are allowed; tests flip it.
  bool exactAllowed = true;
  int exactAsks = 0;

  /// Whether each scheduled reminder was set to come on the minute.
  final exact = <int, bool>{};

  /// Thrown by [schedule] when set; tests use it to make scheduling fail.
  Exception? scheduleError;

  @override
  String? setupProblem;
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
  }) async {
    if (scheduleError case final e?) throw e;
    scheduled[reminder.id] = reminder;
    exact[reminder.id] = exactAllowed;
  }

  @override
  Future<void> cancel(int id) async => scheduled.remove(id);

  @override
  Future<Set<int>> pending() async => scheduled.keys.toSet();

  @override
  Future<bool> requestPermission() async {
    permissionRequests++;
    return allowed;
  }

  @override
  Future<bool> canBeExact() async => exactAllowed;

  @override
  Future<void> askForExact() async => exactAsks++;

  @override
  Future<bool> notificationsAllowed() async => allowed;

  @override
  String get timeZone => 'Asia/Karachi';
}

final reminderSchedulerProvider = Provider<ReminderScheduler>(
  (ref) => _onAndroid || _onIos
      ? PluginReminderScheduler()
      : const NoReminderScheduler(),
);

/// The notification id for action item [index] of recording [recordingId]
/// (or `m:<id>`, 0 for a hand-added to-do): stable across launches
/// (FNV-1a), kept clear of the recording notification's id.
int reminderId(String recordingId, int index) {
  var hash = 0x811c9dc5;
  for (final unit in '$recordingId#$index'.codeUnits) {
    hash = ((hash ^ unit) * 0x01000193) & 0x7fffffff;
  }
  return hash < 1000 ? hash + 1000 : hash;
}

/// The notification id for [todo].
int todoReminderId(TodoRef todo) => switch (todo) {
  RecordingTodo(:final recordingId, :final index) => reminderId(
    recordingId,
    index,
  ),
  ManualTodoRef() => reminderId(todo.key, 0),
};

/// The reminders the to-dos ask for: those whose [reminderTime] is still
/// ahead. The text says when the to-do is due and where it came from.
/// How many upcoming reminders a repeating to-do keeps set, so they keep
/// coming while the app stays closed.
const repeatRemindersAhead = 7;

/// How many mornings ahead the morning summary is set for.
const morningSummaryDays = 7;

/// The reminders the to-dos ask for: those whose [reminderTime] is still
/// ahead of [now], and for a repeating one its next few.
List<Reminder> wantedReminders(
  List<TodoEntry> todos,
  DateTime now,
  AppLocalizations l, {
  required Duration lead,
  required bool auto,
}) => [
  for (final t in todos)
    for (final (k, next) in upcomingReminders(
      t.item,
      lead: lead,
      auto: auto,
      now: now,
      count: repeatRemindersAhead,
    ).indexed)
      (
        id: k == 0 ? todoReminderId(t.ref) : reminderId('${t.ref.key}~$k', 0),
        at: next.at,
        title: t.item.text,
        body: _body(t, next.occurrence, next.at, l),
        recordingId: t.recording?.id ?? '',
      ),
];

/// How long before a free trial ends its reminder comes.
const trialReminderLead = Duration(days: 2);

/// The notification [trialReminderLead] before a free trial bought on this
/// phone ends, so it doesn't turn into a charge unnoticed; none once that
/// time has passed.
Reminder? trialReminder(DateTime? endsAt, DateTime now, AppLocalizations l) {
  if (endsAt == null) return null;
  final at = endsAt.subtract(trialReminderLead);
  if (!at.isAfter(now)) return null;
  return (
    id: reminderId('trial', 0),
    at: at,
    title: l.trialReminderTitle,
    body: l.trialReminderBody,
    recordingId: '',
  );
}

/// One notification on each of the next [morningSummaryDays] mornings,
/// at [minutes] past midnight, listing that day's open to-dos; days with
/// nothing on are skipped.
List<Reminder> morningSummaries(
  List<TodoEntry> todos,
  DateTime now,
  AppLocalizations l, {
  required int minutes,
}) {
  final out = <Reminder>[];
  for (var d = 0; d < morningSummaryDays; d++) {
    final day = DateTime(now.year, now.month, now.day + d);
    final at = DateTime(day.year, day.month, day.day, 0, minutes);
    if (!at.isAfter(now)) continue;
    bool falls(ActionItem a) => a.repeats
        ? repeatDays(a, now, from: day, to: day).isNotEmpty
        : todoDay(a) == day;
    final onDay = [
      for (final t in todos)
        if (!t.item.done && falls(t.item)) t.item,
    ];
    if (onDay.isEmpty) continue;
    int minuteOf(ActionItem a) =>
        a.dueHasTime ? a.due!.hour * 60 + a.due!.minute : 24 * 60;
    onDay.sort((a, b) => minuteOf(a).compareTo(minuteOf(b)));
    const shownMax = 6;
    final lines = [
      for (final a in onDay.take(shownMax))
        if (a.dueHasTime)
          '${formatDate(l, DateFormat.jm, a.due!)}  ${a.text}'
        else
          a.text,
      if (onDay.length > shownMax) l.morningMore(onDay.length - shownMax),
    ];
    out.add((
      id: reminderId('morning~${day.year}-${day.month}-${day.day}', 0),
      at: at,
      title: l.morningTitle(onDay.length),
      body: lines.join('\n'),
      recordingId: '',
    ));
  }
  return out;
}

String _body(
  TodoEntry t,
  ActionItem occurrence,
  DateTime at,
  AppLocalizations l,
) {
  final source = switch (t.recording) {
    final r? => l.reminderFrom(r.name),
    null => l.addedByYou,
  };
  final due = occurrence.due;
  if (due == null) return source;
  // Relative to when the reminder shows: "Today, 7:00 PM".
  return l.reminderBody(
    whenLabel(l, due, withTime: occurrence.dueHasTime, now: at),
    source,
  );
}

/// The last thing that went wrong setting reminders, for the reminder
/// check; kept in memory only.
class ReminderProblem extends Notifier<String?> {
  @override
  String? build() => null;

  void report(Object error) => state = '$error';
}

final NotifierProvider<ReminderProblem, String?> reminderProblemProvider =
    NotifierProvider<ReminderProblem, String?>(ReminderProblem.new);

/// Keeps the phone's pending reminders in step with the to-dos: ticking
/// one done, deleting its recording or summarizing again cancels it.
///
/// Its state is the recording id of a tapped reminder, for the app to
/// open; [opened] clears it.
class ReminderKeeper extends Notifier<String?> {
  late final ReminderScheduler _scheduler;

  /// What this keeper last scheduled, by id.
  Map<int, Reminder>? _scheduled;

  /// Whether those were scheduled on the minute; see [recheckExact].
  bool? _exact;
  Future<void> _queue = Future.value();

  @override
  String? build() {
    _scheduler = ref.read(reminderSchedulerProvider);
    ref
      ..listen(allTodosProvider, (_, _) => _enqueue(_reconcile))
      ..listen(
        settingsProvider.select(
          (s) => (
            s.autoReminders,
            s.reminderLeadMinutes,
            s.morningSummary,
            s.morningSummaryMinutes,
            s.trialEndsAt,
          ),
        ),
        (_, _) => _enqueue(_reconcile),
      );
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
        if (ref.mounted) ref.read(reminderProblemProvider.notifier).report(e);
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
    await (
      ref.read(recordingsProvider.notifier).ready,
      ref.read(manualTodosProvider.notifier).ready,
    ).wait;
    if (!ref.mounted) return;
    // First pass: drop anything the phone has that the to-dos no longer
    // want, then (re)schedule the rest.
    final wanted = _wanted();
    for (final id in await _scheduler.pending()) {
      // Ids under 1000 aren't reminders (e.g. the recording notification).
      if (id >= 1000 && !wanted.containsKey(id)) await _scheduler.cancel(id);
    }
    _exact = await _scheduler.canBeExact();
    for (final r in wanted.values) {
      await _scheduler.schedule(r, channelName: _channelName);
    }
    _scheduled = wanted;
    await _askOnce(wanted);
  }

  /// Called when the app comes back, e.g. from Android's settings: if
  /// reminders may now come on the minute (or no longer may), sets the
  /// pending ones again so they follow.
  void recheckExact() => _enqueue(() async {
    final scheduled = _scheduled;
    if (scheduled == null) return;
    final exact = await _scheduler.canBeExact();
    if (exact == _exact) return;
    _exact = exact;
    for (final r in scheduled.values) {
      await _scheduler.schedule(r, channelName: _channelName);
    }
  });

  /// The first time there's something to remind about, asks to show
  /// notifications, so automatic reminders aren't silently blocked.
  Future<void> _askOnce(Map<int, Reminder> wanted) async {
    if (wanted.isEmpty || !ref.mounted) return;
    final settings = ref.read(settingsProvider.notifier);
    if (ref.read(settingsProvider).remindersAsked) return;
    settings.markRemindersAsked();
    await _scheduler.requestPermission();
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
    await _askOnce(wanted);
  }

  Map<int, Reminder> _wanted() {
    final settings = ref.read(settingsProvider);
    final todos = ref.read(allTodosProvider);
    final now = ref.read(clockProvider)();
    final l = ref.read(l10nProvider);
    return {
      for (final r in wantedReminders(
        todos,
        now,
        l,
        lead: settings.reminderLead,
        auto: settings.autoReminders,
      ))
        r.id: r,
      if (settings.morningSummary)
        for (final r in morningSummaries(
          todos,
          now,
          l,
          minutes: settings.morningSummaryMinutes,
        ))
          r.id: r,
      for (final r in [?trialReminder(settings.trialEndsAt, now, l)]) r.id: r,
    };
  }

  /// Sets reminders afresh, e.g. when the app comes back: time has moved
  /// on, so repeating to-dos and morning summaries reach further ahead.
  void refresh() => _enqueue(_reconcile);

  String get _channelName => ref.read(l10nProvider).remindersChannel;

  /// What this keeper last asked the phone for, by id.
  Map<int, Reminder> get scheduled => _scheduled ?? const {};

  /// Waits for queued work; for tests.
  Future<void> flush() => _queue;
}

final NotifierProvider<ReminderKeeper, String?> reminderKeeperProvider =
    NotifierProvider<ReminderKeeper, String?>(ReminderKeeper.new);
