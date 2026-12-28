import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:posthog_flutter/posthog_flutter.dart';

/// One thing worth counting.
///
/// Details are only ever yes or no, a rough length or a fixed word. There's
/// deliberately no way to pass text: a title, a transcript or an email
/// address must never end up here.
@immutable
class UsageEvent {
  const new _(this.name, [this.details = const {}]);

  factory signedIn({required bool google}) =>
      UsageEvent._('signed_in', {'google': google});

  factory recordingSaved(Duration length, {required bool video}) =>
      UsageEvent._('recording_saved', {
        'length': roughLength(length),
        'video': video,
      });

  factory transcriptDone({required bool onPhone}) =>
      UsageEvent._('transcript_done', {'on_phone': onPhone});

  factory transcriptFailed(UsageFailure reason) =>
      UsageEvent._('transcript_failed', {'reason': reason.name});

  factory questionAsked({required bool withFiles}) =>
      UsageEvent._('question_asked', {'with_files': withFiles});

  factory exported(UsageExport what) =>
      UsageEvent._('exported', {'what': what.name});

  factory purchaseStarted({required bool yearly, required bool trial}) =>
      UsageEvent._('purchase_started', {'yearly': yearly, 'trial': trial});

  factory purchaseDone({required bool yearly, required bool trial}) =>
      UsageEvent._('purchase_done', {'yearly': yearly, 'trial': trial});

  /// Said yes to sharing at the end of setup.
  static const setupFinished = UsageEvent._('setup_finished');
  static const appOpened = UsageEvent._('app_opened');
  static const signedUp = UsageEvent._('signed_up');
  static const summaryOpened = UsageEvent._('summary_opened');
  static const plansOpened = UsageEvent._('plans_opened');
  static const offlineModeOn = UsageEvent._('offline_mode_on');

  final String name;
  final Map<String, Object> details;

  /// A range rather than the exact length.
  static String roughLength(Duration d) => switch (d.inMinutes) {
    < 1 => 'under 1 min',
    < 5 => '1-5 min',
    < 15 => '5-15 min',
    < 30 => '15-30 min',
    < 60 => '30-60 min',
    _ => 'over 60 min',
  };

  @override
  String toString() => 'UsageEvent($name, $details)';
}

/// Why a transcript or summary wasn't made.
enum UsageFailure { noSpeech, connection, service, other }

/// What was exported.
enum UsageExport { document, sharedAudio, savedAudio }

/// Counts what people do in the app, if they said yes to it.
abstract interface class UsageData {
  /// Whether this build can send usage data, so the app knows to ask.
  bool get isSupported;

  /// Starts or stops sharing.
  Future<void> setEnabled({required bool enabled});

  /// Counts [event]; does nothing while sharing is off.
  void count(UsageEvent event);
}

/// PostHog, in its EU region. It isn't started before sharing is turned on.
class PostHogUsageData implements UsageData {
  new(this._key);

  final String _key;
  bool _started = false;
  bool _on = false;

  /// One thing at a time, so nothing is counted before PostHog is ready.
  Future<void> _queue = Future.value();

  @override
  bool get isSupported => true;

  @override
  Future<void> setEnabled({required bool enabled}) {
    _on = enabled;
    return _quietly(() => _switch(on: enabled));
  }

  Future<void> _switch({required bool on}) async {
    if (on == _started) return;
    if (on) {
      await Posthog().setup(config(_key));
      _started = true;
      // Still marked from the last no: this yes gets a new random ID.
      if (await Posthog().isOptOut()) {
        await Posthog().reset();
        await Posthog().optIn();
      }
    } else {
      _started = false;
      // Not with reset(), which asks PostHog's server for feature flags.
      // Closing sends what was counted before the no, then nothing more.
      await Posthog().optOut();
      await Posthog().close();
    }
  }

  /// Only what [count] is given is sent: everything PostHog can collect by
  /// itself is off.
  @visibleForTesting
  static PostHogConfig config(String key) => PostHogConfig(key)
    ..host = 'https://eu.i.posthog.com'
    ..personProfiles = PostHogPersonProfiles.never
    ..disableGeoIp = true
    ..captureApplicationLifecycleEvents = false
    ..sessionReplay = false
    ..surveys = false
    ..preloadFeatureFlags = false
    ..sendFeatureFlagEvent = false;

  @override
  void count(UsageEvent event) {
    if (!_on) return;
    // Not waited for: counting must never hold anything up.
    // ignore: discarded_futures
    _quietly(
      () => Posthog().capture(eventName: event.name, properties: event.details),
    );
  }

  /// Counting must never cause a failure.
  Future<void> _quietly(Future<void> Function() work) =>
      _queue = _queue.then((_) async {
        try {
          await work();
        } on Exception catch (e) {
          debugPrint('Usage data failed: ${e.runtimeType}');
        }
      });
}

/// For builds without usage data.
class NoUsageData implements UsageData {
  const new();

  @override
  bool get isSupported => false;

  @override
  Future<void> setEnabled({required bool enabled}) async {}

  @override
  void count(UsageEvent event) {}
}

/// Remembers what it was told: for tests.
class FakeUsageData implements UsageData {
  /// Not offered unless a test turns it on.
  @override
  bool isSupported = false;

  bool? enabled;
  final events = <UsageEvent>[];

  Iterable<String> get names => events.map((e) => e.name);

  @override
  Future<void> setEnabled({required bool enabled}) async =>
      this.enabled = enabled;

  @override
  void count(UsageEvent event) => events.add(event);
}

final usageDataProvider = Provider<UsageData>((ref) => const NoUsageData());
