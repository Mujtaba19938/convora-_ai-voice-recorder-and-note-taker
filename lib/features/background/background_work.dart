import 'dart:async';
import 'dart:ui' show Color;

import 'package:convora/features/ai/ai_models.dart';
import 'package:convora/features/library/recordings_repository.dart';
import 'package:convora/features/offline/offline_mode.dart';
import 'package:convora/features/offline/speech_model.dart';
import 'package:convora/features/recording/recording_controller.dart';
import 'package:convora/l10n/l10n.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart' as ph;

/// Ids of the notification's buttons.
abstract final class NoticeButtons {
  static const pause = 'pause';
  static const resume = 'resume';
  static const stop = 'stop';
  static const mark = 'mark';
}

/// A notification button: what it sends back, and what it says.
typedef NoticeButton = ({String id, String label});

/// The manifest meta-data that names the status-bar icon (see
/// tool/android_branding.py).
const String _iconMetaData = 'com.convora.notification_icon';

/// Convora's sage, for the icon circle and accents.
const Color _brand = Color(0xFF2F5D4E);

/// Android's ongoing notification that lets Convora keep the microphone and
/// network while the phone is locked.
abstract interface class BackgroundService {
  /// Shows the notification. [microphone] when a recording is running.
  Future<void> start({
    required String title,
    required String text,
    required bool microphone,
    NoticeButton? toggle,
    String? markLabel,
    String? stopLabel,
  });

  /// Changes the notification; a null [toggle], [markLabel] or [stopLabel]
  /// hides that button.
  Future<void> update({
    required String title,
    required String text,
    NoticeButton? toggle,
    String? markLabel,
    String? stopLabel,
  });

  Future<void> stop();

  /// Whether Android still runs the service.
  Future<bool> isRunning();

  /// Ids of pressed notification buttons; see [NoticeButtons].
  Stream<String> get buttonPresses;
}

/// Runs in the service's own isolate; only passes button presses back.
@pragma('vm:entry-point')
void backgroundTaskCallback() {
  FlutterForegroundTask.setTaskHandler(_ButtonForwarder());
}

class _ButtonForwarder extends TaskHandler {
  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {}

  @override
  void onRepeatEvent(DateTime timestamp) {}

  @override
  Future<void> onDestroy(DateTime timestamp, bool isTimeout) async {}

  @override
  void onNotificationButtonPressed(String id) {
    FlutterForegroundTask.sendDataToMain(id);
  }

  @override
  void onNotificationPressed() => FlutterForegroundTask.launchApp();
}

class PluginBackgroundService implements BackgroundService {
  new() {
    FlutterForegroundTask.initCommunicationPort();
    FlutterForegroundTask.addTaskDataCallback(_onData);
    FlutterForegroundTask.init(
      androidNotificationOptions: AndroidNotificationOptions(
        channelId: 'convora_background',
        channelName: 'Recording and transcribing',
      ),
      iosNotificationOptions: const IOSNotificationOptions(),
      foregroundTaskOptions: ForegroundTaskOptions(
        eventAction: ForegroundTaskEventAction.nothing(),
        allowAutoRestart: false,
        // Not stopWithTask here: in this plugin it stops the service as soon
        // as the app leaves the screen, i.e. when the phone locks. Swiping
        // the app away is handled by the manifest's android:stopWithTask.
      ),
    );
  }

  final _presses = StreamController<String>.broadcast();

  void _onData(Object data) {
    if (data is String) _presses.add(data);
  }

  @override
  Stream<String> get buttonPresses => _presses.stream;

  static const _icon = NotificationIcon(
    metaDataName: _iconMetaData,
    backgroundColor: _brand,
  );

  List<NotificationButton> _buttons(
    NoticeButton? toggle,
    String? markLabel,
    String? stopLabel,
  ) => [
    if (toggle != null) NotificationButton(id: toggle.id, text: toggle.label),
    if (stopLabel != null)
      NotificationButton(
        id: NoticeButtons.stop,
        text: stopLabel,
        textColor: _brand,
      ),
  ];

  @override
  Future<void> start({
    required String title,
    required String text,
    required bool microphone,
    NoticeButton? toggle,
    String? markLabel,
    String? stopLabel,
  }) async {
    final result = await FlutterForegroundTask.startService(
      serviceTypes: [
        if (microphone) ForegroundServiceTypes.microphone,
        ForegroundServiceTypes.dataSync,
      ],
      notificationTitle: title,
      notificationText: text,
      notificationIcon: _icon,
      notificationButtons: _buttons(toggle, markLabel, stopLabel),
      callback: backgroundTaskCallback,
    );
    if (result case ServiceRequestFailure(:final error)) {
      throw StateError('$error');
    }
  }

  @override
  Future<void> update({
    required String title,
    required String text,
    NoticeButton? toggle,
    String? markLabel,
    String? stopLabel,
  }) async {
    final result = await FlutterForegroundTask.updateService(
      notificationTitle: title,
      notificationText: text,
      notificationIcon: _icon,
      notificationButtons: _buttons(toggle, markLabel, stopLabel),
    );
    if (result case ServiceRequestFailure(:final error)) {
      throw StateError('$error');
    }
  }

  @override
  Future<void> stop() async {
    await FlutterForegroundTask.stopService();
  }

  @override
  Future<bool> isRunning() => FlutterForegroundTask.isRunningService;
}

/// No background service (web, desktop): recording works while on screen.
class NoBackgroundService implements BackgroundService {
  const new();

  @override
  Future<void> start({
    required String title,
    required String text,
    required bool microphone,
    NoticeButton? toggle,
    String? markLabel,
    String? stopLabel,
  }) async {}

  @override
  Future<void> update({
    required String title,
    required String text,
    NoticeButton? toggle,
    String? markLabel,
    String? stopLabel,
  }) async {}

  @override
  Future<void> stop() async {}

  @override
  Future<bool> isRunning() async => false;

  @override
  Stream<String> get buttonPresses => const Stream.empty();
}

/// Records what the app asked of the notification: for tests.
class FakeBackgroundService implements BackgroundService {
  final _presses = StreamController<String>.broadcast();

  /// The notification as shown now; null when there is none.
  ({
    String title,
    String text,
    NoticeButton? toggle,
    String? markLabel,
    String? stopLabel,
    bool microphone,
  })?
  shown;
  int starts = 0;
  int stops = 0;
  bool failStart = false;

  /// Simulates Android stopping the service on its own.
  void killBySystem() => shown = null;

  /// Simulates a press of a notification button; see [NoticeButtons].
  void press(String id) => _presses.add(id);

  @override
  Future<void> start({
    required String title,
    required String text,
    required bool microphone,
    NoticeButton? toggle,
    String? markLabel,
    String? stopLabel,
  }) async {
    starts++;
    if (failStart) throw StateError('no service');
    shown = (
      title: title,
      text: text,
      toggle: toggle,
      markLabel: markLabel,
      stopLabel: stopLabel,
      microphone: microphone,
    );
  }

  @override
  Future<void> update({
    required String title,
    required String text,
    NoticeButton? toggle,
    String? markLabel,
    String? stopLabel,
  }) async {
    final now = shown;
    if (now == null) return;
    shown = (
      title: title,
      text: text,
      toggle: toggle,
      markLabel: markLabel,
      stopLabel: stopLabel,
      microphone: now.microphone,
    );
  }

  @override
  Future<void> stop() async {
    stops++;
    shown = null;
  }

  @override
  Future<bool> isRunning() async => shown != null;

  @override
  Stream<String> get buttonPresses => _presses.stream;
}

bool get _onAndroid =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

final backgroundServiceProvider = Provider<BackgroundService>(
  (ref) => _onAndroid ? PluginBackgroundService() : const NoBackgroundService(),
);

/// What Android must allow for recording with the phone locked: showing the
/// notification, and running without battery limits.
abstract interface class BackgroundPermissions {
  /// Whether this platform needs asking at all.
  bool get isNeeded;

  Future<bool> isAllowed();

  /// Asks for whatever is missing; returns whether all is allowed now.
  Future<bool> request();

  /// The app's page in system settings, for phones with their own
  /// battery savers.
  Future<void> openAppSettings();
}

class PluginBackgroundPermissions implements BackgroundPermissions {
  const new();

  @override
  bool get isNeeded => true;

  @override
  Future<bool> isAllowed() async {
    final notifications =
        await FlutterForegroundTask.checkNotificationPermission();
    return notifications == NotificationPermission.granted &&
        await FlutterForegroundTask.isIgnoringBatteryOptimizations;
  }

  @override
  Future<bool> request() async {
    if (await FlutterForegroundTask.checkNotificationPermission() !=
        NotificationPermission.granted) {
      await FlutterForegroundTask.requestNotificationPermission();
    }
    if (!await FlutterForegroundTask.isIgnoringBatteryOptimizations) {
      await FlutterForegroundTask.requestIgnoreBatteryOptimization();
    }
    final allowed = await isAllowed();
    return allowed;
  }

  @override
  Future<void> openAppSettings() async {
    await ph.openAppSettings();
  }
}

class NoBackgroundPermissions implements BackgroundPermissions {
  const new();

  @override
  bool get isNeeded => false;

  @override
  Future<bool> isAllowed() async => true;

  @override
  Future<bool> request() async => true;

  @override
  Future<void> openAppSettings() async {}
}

class FakeBackgroundPermissions implements BackgroundPermissions {
  new({this.allowed = true, this.grantOnRequest = true});

  bool allowed;
  bool grantOnRequest;
  int requests = 0;
  int settingsOpened = 0;

  @override
  bool get isNeeded => true;

  @override
  Future<bool> isAllowed() async => allowed;

  @override
  Future<bool> request() async {
    requests++;
    if (grantOnRequest) allowed = true;
    return allowed;
  }

  @override
  Future<void> openAppSettings() async => settingsOpened++;
}

final backgroundPermissionsProvider = Provider<BackgroundPermissions>(
  (ref) => _onAndroid
      ? const PluginBackgroundPermissions()
      : const NoBackgroundPermissions(),
);

/// Whether recording with the phone locked is allowed; re-read on demand.
final FutureProvider<bool> backgroundAllowedProvider =
    FutureProvider.autoDispose<bool>(
      (ref) => ref.read(backgroundPermissionsProvider).isAllowed(),
    );

/// What the notification is for right now.
enum BackgroundJob { none, recording, paused, processing, downloading }

/// The only owner of [BackgroundService]: shows the notification while a
/// recording runs, any recording is being transcribed or offline mode is
/// downloading, and hides it after.
class BackgroundKeeper extends Notifier<BackgroundJob> {
  /// How long the notification stays after the work ends, so processing
  /// that starts right after a recording keeps the same notification.
  static const linger = Duration(seconds: 5);

  RecordingState? _recording;
  bool _running = false;
  bool _microphone = false;
  ({
    String title,
    String text,
    NoticeButton? toggle,
    String? markLabel,
    String? stopLabel,
  })?
  _last;
  Future<void> _queue = Future.value();
  Timer? _stopTimer;

  /// Set after a failed start; the next try waits for it.
  Timer? _retryTimer;

  /// How long to wait before trying again after a failed start.
  static const retryAfter = Duration(seconds: 10);

  late BackgroundService _service;

  @override
  BackgroundJob build() {
    _service = ref.read(backgroundServiceProvider);
    ref
      ..listen(recordingsProvider, (_, _) => _refresh())
      ..listen(offlineModeProvider, (_, _) => _refresh())
      ..onDispose(() {
        _stopTimer?.cancel();
        _retryTimer?.cancel();
      });
    return BackgroundJob.none;
  }

  /// Starts the notification again if Android stopped it, e.g. on coming
  /// back to the app.
  void recheck() {
    _enqueue(() async {
      if (!_running || await _service.isRunning()) return;
      _running = false;
      _last = null;
      _refresh();
    });
  }

  /// Called by the recording screen's controller on every change; null when
  /// the screen closes.
  void track(RecordingState? recording) {
    if (!ref.mounted) return;
    _recording = recording;
    _refresh();
  }

  void _refresh() {
    final l = ref.read(l10nProvider);
    final recording = _recording;
    final offline = ref.read(offlineModeProvider);
    final busy = ref
        .read(recordingsProvider)
        .where((r) => r.isProcessing)
        .toList();
    final BackgroundJob job;
    final ({
      String title,
      String text,
      NoticeButton? toggle,
      String? markLabel,
      String? stopLabel,
    })?
    notice;
    if (recording != null && recording.isActive) {
      final paused = !recording.isRecording;
      job = paused ? BackgroundJob.paused : BackgroundJob.recording;
      notice = (
        title: paused ? l.bgPausedTitle : l.bgRecordingTitle,
        text: formatClock(recording.elapsed),
        toggle: paused
            ? (id: NoticeButtons.resume, label: l.bgResume)
            : (id: NoticeButtons.pause, label: l.bgPause),
        markLabel: l.markMoment,
        stopLabel: l.bgStop,
      );
    } else if (busy.isNotEmpty) {
      job = BackgroundJob.processing;
      final first = busy.first;
      final step = switch (first.aiStatus) {
        AiStatus.rewriting => l.bgConvertingTitle,
        AiStatus.summarizing => l.bgSummarizingTitle,
        _ => l.bgTranscribingTitle,
      };
      notice = (
        title: busy.length == 1 ? step : l.bgWorkingMany(busy.length),
        text: [
          first.name,
          if (busy.length > 1) step,
          if (offline.working[first.id] case final percent?) '$percent%',
        ].join(' · '),
        toggle: null,
        markLabel: null,
        stopLabel: null,
      );
    } else if (offline.downloading) {
      job = BackgroundJob.downloading;
      final size = ref.read(speechModelStoreProvider).size;
      notice = (
        title: l.bgDownloadingOffline,
        text: '${offline.bytes * 100 ~/ size}%',
        toggle: null,
        markLabel: null,
        stopLabel: null,
      );
    } else {
      job = BackgroundJob.none;
      notice = null;
    }
    if (state != job) state = job;
    _apply(notice, microphone: job == BackgroundJob.recording);
  }

  void _apply(
    ({
      String title,
      String text,
      NoticeButton? toggle,
      String? markLabel,
      String? stopLabel,
    })?
    notice, {
    required bool microphone,
  }) {
    if (notice == null) {
      if (_running && _stopTimer == null) {
        _stopTimer = Timer(linger, () {
          _stopTimer = null;
          _enqueue(() async {
            if (!_running || _last != null) return;
            _running = false;
            await _service.stop();
          });
        });
      }
      _last = null;
      return;
    }
    _stopTimer?.cancel();
    _stopTimer = null;
    if (notice == _last && _running) return;
    _last = notice;
    _enqueue(() async {
      // Only the latest notice matters by the time this runs.
      final latest = _last;
      if (latest == null) return;
      if (_running && microphone && !_microphone) {
        // Only processing was running; the microphone needs a new start.
        _running = false;
        await _service.stop();
      }
      if (_running) {
        await _service.update(
          title: latest.title,
          text: latest.text,
          toggle: latest.toggle,
          markLabel: latest.markLabel,
          stopLabel: latest.stopLabel,
        );
      } else {
        // A failed start (e.g. a missing permission) is tried again a
        // little later; recording itself never depends on it.
        if (_retryTimer != null) return;
        try {
          await _service.start(
            title: latest.title,
            text: latest.text,
            toggle: latest.toggle,
            markLabel: latest.markLabel,
            stopLabel: latest.stopLabel,
            microphone: microphone,
          );
        } on Object {
          _retryTimer = Timer(retryAfter, () {
            _retryTimer = null;
            if (!ref.mounted) return;
            _last = null;
            _refresh();
          });
          rethrow;
        }
        _running = true;
        _microphone = microphone;
      }
    });
  }

  void _enqueue(Future<void> Function() step) {
    _queue = _queue.then((_) async {
      if (!ref.mounted) return;
      try {
        await step();
      } on Object catch (e) {
        debugPrint('Background notification failed: $e');
      }
    });
  }
}

final NotifierProvider<BackgroundKeeper, BackgroundJob>
backgroundKeeperProvider = NotifierProvider<BackgroundKeeper, BackgroundJob>(
  BackgroundKeeper.new,
);
