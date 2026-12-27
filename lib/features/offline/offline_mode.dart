import 'dart:async';

import 'package:convora/features/ai/ai_models.dart';
import 'package:convora/features/billing/billing_service.dart';
import 'package:convora/features/billing/plans.dart';
import 'package:convora/features/offline/phone_speech.dart';
import 'package:convora/features/offline/speech_model.dart';
import 'package:convora/features/settings/settings_repository.dart';
import 'package:convora/features/usage/usage_data.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Why offline mode can't be turned on, or stopped.
enum OfflineProblem {
  /// A 32-bit phone, or one with too little memory for the model.
  phoneTooSmall,

  /// Not enough room for the download.
  noSpace,

  /// The download was cut off.
  connection,

  /// The plan couldn't be looked up.
  planUnknown,
}

/// How long transcribing took on this phone.
typedef PhoneRun = ({Duration sound, Duration took});

/// Where offline mode is in its work.
@immutable
class OfflineState {
  const new({
    this.supported = false,
    this.on = false,
    this.model,
    this.bytes = 0,
    this.downloading = false,
    this.problem,
    this.working = const {},
    this.lastRun,
  });

  /// False on devices that don't have it, where it isn't shown.
  final bool supported;

  /// Whether the user wants it.
  final bool on;

  /// The model's path once it's here.
  final String? model;

  /// How much of the model is here so far.
  final int bytes;
  final bool downloading;
  final OfflineProblem? problem;

  /// Recordings being transcribed on this phone, with how far along each
  /// is, 0 to 100.
  final Map<String, int> working;

  final PhoneRun? lastRun;

  /// Whether recordings can be transcribed without internet.
  bool get isReady => on && model != null;

  OfflineState copyWith({
    bool? on,
    String? model,
    bool clearModel = false,
    int? bytes,
    bool? downloading,
    OfflineProblem? problem,
    bool clearProblem = false,
    Map<String, int>? working,
    PhoneRun? lastRun,
  }) => OfflineState(
    supported: supported,
    on: on ?? this.on,
    model: clearModel ? null : model ?? this.model,
    bytes: bytes ?? this.bytes,
    downloading: downloading ?? this.downloading,
    problem: clearProblem ? null : problem ?? this.problem,
    working: working ?? this.working,
    lastRun: lastRun ?? this.lastRun,
  );
}

/// Offline mode: the model's download, and transcribing with it.
class OfflineMode extends Notifier<OfflineState> {
  /// The lowest plan that has it.
  static const Plan minPlan = Plan.pro;

  /// Phones sold as "4 GB" report about 3.6; the model needs about 0.7.
  static const int minMemory = 3400 * 1024 * 1024;

  /// Below this much free memory Android would close the app midway.
  static const int minFreeMemory = 750 * 1024 * 1024;

  /// Room left over after the download, for the recordings themselves.
  static const int spareSpace = 300 * 1024 * 1024;

  Completer<void>? _stopDownload;

  /// Done once the download has stopped and closed its file.
  Future<void> _downloaded = Future.value();
  final _stopWork = <String, Completer<void>>{};
  late Future<void> _loaded;

  SpeechModelStore get _store => ref.read(speechModelStoreProvider);
  PhoneSpeech get _speech => ref.read(phoneSpeechProvider);

  @override
  OfflineState build() {
    ref.onDispose(() {
      _finish(_stopDownload);
      _stopWork.values.forEach(_finish);
    });
    // Settings are reset when the account is deleted.
    ref.listen(settingsProvider.select((s) => s.offlineMode), (_, on) {
      if (!on && state.on) turnOff();
    });
    // The download stays, for when they subscribe again. An unknown plan
    // changes nothing: without internet it's always unknown.
    ref.listen(knownPlanProvider, (_, _) {
      if (_planTooLow && state.on) turnOff();
    });
    final supported = ref.read(phoneSpeechProvider).isSupported;
    _loaded = supported ? _load() : Future.value();
    return OfflineState(
      supported: supported,
      on: supported && ref.read(settingsProvider).offlineMode,
    );
  }

  /// Done once it's known whether the model is here.
  Future<void> get ready => _loaded;

  Future<void> _load() async {
    // After build has returned.
    await Future<void>.value();
    try {
      final model = await _store.find();
      final bytes = model == null ? await _store.partial() : _store.size;
      if (!ref.mounted) return;
      state = state.copyWith(model: model, bytes: bytes);
    } on Object catch (e) {
      debugPrint("Couldn't look for the speech model: $e");
    }
    if (!ref.mounted) return;
    if (_planTooLow && state.on) turnOff();
    await resume();
  }

  /// Whether the plan surely doesn't have offline mode.
  bool get _planTooLow {
    final plan = ref.read(knownPlanProvider)?.plan;
    return plan != null && !plan.isAtLeast(minPlan);
  }

  /// Goes on with a download that was cut off, unless that would use up
  /// someone's mobile data. For when the app opens or comes back.
  Future<void> resume() async {
    if (!state.on || state.model != null || state.downloading) return;
    try {
      if ((await _facts()).metered) return;
    } on Object {
      return;
    }
    if (ref.mounted) _startDownload();
  }

  Future<PhoneFacts> _facts() async {
    final dir = await _store.directory();
    return await _speech.facts(dir);
  }

  /// Turns it on: checks the phone and starts the download when the model
  /// isn't here yet. [allowMetered] is the user's yes to using mobile data;
  /// without it, this returns false when that needs asking.
  /// Does nothing on a plan that doesn't have it.
  Future<bool> turnOn({bool allowMetered = false}) async {
    await _loaded;
    if (!ref.mounted || (state.on && state.downloading)) return true;
    await _downloaded; // one stopped a moment ago
    if (!ref.mounted) return true;
    if (state.model == null && ref.read(knownPlanProvider) == null) {
      await ref.read(planProvider.notifier).refresh();
      if (!ref.mounted) return true;
      if (ref.read(knownPlanProvider) == null) {
        state = state.copyWith(problem: OfflineProblem.planUnknown);
        return true;
      }
    }
    if (_planTooLow) return true;
    if (state.model == null) {
      final facts = await _facts();
      if (!ref.mounted) return true;
      if (!facts.arm64 || facts.totalMemory < minMemory) {
        state = state.copyWith(problem: OfflineProblem.phoneTooSmall);
        return true;
      }
      if (facts.freeSpace < _store.size - state.bytes + spareSpace) {
        state = state.copyWith(problem: OfflineProblem.noSpace);
        return true;
      }
      if (facts.metered && !allowMetered) return false;
    }
    _setOn(on: true);
    state = state.copyWith(clearProblem: true);
    if (state.model == null) _startDownload();
    return true;
  }

  /// Turns it off, keeping what was downloaded.
  void turnOff() {
    _finish(_stopDownload);
    _stopWork.values.forEach(_finish);
    _setOn(on: false);
    state = state.copyWith(clearProblem: true);
  }

  /// Turns it off and frees the space.
  Future<void> delete() async {
    turnOff();
    await _downloaded;
    await _store.delete();
    if (ref.mounted) state = state.copyWith(clearModel: true, bytes: 0);
  }

  void _setOn({required bool on}) {
    if (on) ref.read(usageDataProvider).count(UsageEvent.offlineModeOn);
    state = state.copyWith(on: on);
    ref.read(settingsProvider.notifier).setOfflineMode(enabled: on);
  }

  void _startDownload() {
    if (!state.downloading) _downloaded = _download();
  }

  Future<void> _download() async {
    final stop = _stopDownload = Completer<void>();
    state = state.copyWith(downloading: true, clearProblem: true);
    var shown = -1;
    String? model;
    OfflineProblem? problem;
    try {
      model = await _store.download(
        cancel: stop.future,
        onProgress: (bytes) {
          // The screen shows whole percents.
          final percent = bytes * 100 ~/ _store.size;
          if (percent == shown || !ref.mounted) return;
          shown = percent;
          state = state.copyWith(bytes: bytes);
        },
      );
    } on Object catch (e) {
      debugPrint('Downloading the speech model failed: $e');
      problem = OfflineProblem.connection;
    }
    if (!ref.mounted) return;
    _finish(stop);
    state = state.copyWith(
      downloading: false,
      model: model,
      bytes: model != null ? _store.size : await _store.partial(),
      problem: problem,
    );
  }

  /// Transcribes recording [id]'s audio at [path] on this phone.
  /// [duration] is its length. Throws [SpeechException].
  Future<Transcription> transcribe(
    String id,
    String path, {
    required Duration duration,
    String? language,
  }) async {
    final model = state.model;
    if (!state.isReady || model == null) {
      throw const SpeechException(SpeechError.model);
    }
    if ((await _facts()).freeMemory < minFreeMemory) {
      debugPrint('Too little free memory to transcribe on the phone');
      throw const SpeechException(SpeechError.failed);
    }
    final stop = _stopWork[id] = Completer<void>();
    // The model fills the memory once: one recording at a time.
    final turn = _queue;
    final done = Completer<void>();
    _queue = done.future;
    _progress(id, 0);
    try {
      await turn;
      if (stop.isCompleted) throw const SpeechException(SpeechError.cancelled);
      final clock = Stopwatch()..start();
      final heard = await _speech.transcribe(
        path,
        model: model,
        language: language,
        cancel: stop.future,
        onProgress: (percent) => _progress(id, percent),
      );
      if (ref.mounted) {
        state = state.copyWith(lastRun: (sound: duration, took: clock.elapsed));
      }
      return heard;
    } finally {
      done.complete();
      _stopWork.remove(id);
      if (ref.mounted) {
        state = state.copyWith(working: {...state.working}..remove(id));
      }
    }
  }

  Future<void> _queue = Future.value();

  /// Stops transcribing [id], e.g. because it was deleted.
  void cancel(String id) => _finish(_stopWork[id]);

  void _progress(String id, int percent) {
    if (!ref.mounted || state.working[id] == percent) return;
    state = state.copyWith(working: {...state.working, id: percent});
  }

  static void _finish(Completer<void>? c) {
    if (c != null && !c.isCompleted) c.complete();
  }
}

final offlineModeProvider = NotifierProvider<OfflineMode, OfflineState>(
  OfflineMode.new,
);
