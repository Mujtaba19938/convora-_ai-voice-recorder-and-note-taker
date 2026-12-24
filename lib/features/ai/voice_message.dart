import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:clock/clock.dart';
import 'package:convora/features/ai/ai_models.dart';
import 'package:convora/features/ai/ai_service.dart';
import 'package:convora/features/ai/chat_controller.dart';
import 'package:convora/features/billing/billing_service.dart';
import 'package:convora/features/recording/recorder_service.dart';
import 'package:convora/features/settings/settings_repository.dart';
import 'package:convora/l10n/l10n.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Where a voice message in the AI chat has got to.
enum VoicePhase {
  /// No voice message: the text box shows.
  idle,

  /// The microphone is on.
  listening,

  /// It's being turned into text.
  transcribing,

  /// That didn't work; it can be tried again.
  failed,

  /// The AI is answering it.
  answering,
}

@immutable
class VoiceState {
  const new({
    this.phase = VoicePhase.idle,
    this.elapsed = Duration.zero,
    this.error,
    this.heardNothing = false,
    this.planLimited = false,
  });

  final VoicePhase phase;

  /// How long the message is so far, in whole seconds.
  final Duration elapsed;

  /// What went wrong, for [VoicePhase.failed].
  final String? error;

  /// Whether there was nothing to understand, so trying the same sound
  /// again won't help.
  final bool heardNothing;

  /// Whether [error] is the plan's monthly limit, which a retry won't fix.
  final bool planLimited;

  bool get isActive => phase != VoicePhase.idle;
}

/// A question asked by voice: records it, turns it into text and hands that
/// to the chat. The sound is deleted afterwards.
class VoiceMessage extends Notifier<VoiceState> {
  /// Long enough for any question; it's sent by itself then.
  static const maxLength = Duration(minutes: 2);

  /// Shorter than this is a slip of the finger: it isn't sent, so it doesn't
  /// count towards the plan either.
  static const minLength = Duration(milliseconds: 700);

  late RecorderService _recorder;

  StreamSubscription<double>? _levels;
  Timer? _clock;
  final Stopwatch _watch = clock.stopwatch();
  String? _path;
  Duration _length = Duration.zero;
  void Function(String text)? _onText;

  /// Changes with every message, so a late reply to an old one is dropped.
  int _turn = 0;
  bool _starting = false;

  /// How loud it is now, on the waveform's scale. Not in the state: the glow
  /// reads it on every frame.
  double level = 0;

  @override
  VoiceState build() {
    _recorder = ref.watch(recorderServiceProvider);
    ref
      ..listen(chatProvider.select((c) => c.streaming), (_, streaming) {
        if (!streaming && state.phase == VoicePhase.answering) {
          state = const VoiceState();
        }
      })
      ..onDispose(() => unawaited(_release()));
    return const VoiceState();
  }

  /// Starts listening. The text goes to [onText] once it's understood.
  /// Returns what the person allowed; nothing starts without the microphone.
  Future<MicPermission> start(void Function(String text) onText) async {
    final free =
        state.phase == VoicePhase.idle || state.phase == VoicePhase.failed;
    if (!free || _starting) return MicPermission.granted;
    _starting = true;
    try {
      final allowed = await _recorder.ensurePermission();
      if (allowed != MicPermission.granted || !ref.mounted) return allowed;
      _onText = onText;
      _turn++;
      level = 0;
      try {
        await _recorder.start();
      } on Object catch (e) {
        if (!ref.mounted) return allowed;
        state = VoiceState(
          phase: VoicePhase.failed,
          error: ref.read(l10nProvider).recErrStart('$e'),
          heardNothing: true,
        );
        return allowed;
      }
      if (!ref.mounted) return allowed;
      _levels = _recorder.levels.listen((l) => level = l);
      _watch
        ..reset()
        ..start();
      _clock = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
      state = const VoiceState(phase: VoicePhase.listening);
      return allowed;
    } finally {
      _starting = false;
    }
  }

  void _tick() {
    final elapsed = Duration(seconds: _watch.elapsed.inSeconds);
    state = VoiceState(phase: VoicePhase.listening, elapsed: elapsed);
    if (elapsed >= maxLength) unawaited(send());
  }

  /// Stops listening and sends what was said.
  Future<void> send() async {
    if (state.phase != VoicePhase.listening) return;
    final turn = _turn;
    _length = _watch.elapsed;
    _stopClock();
    state = const VoiceState(phase: VoicePhase.transcribing);
    String? path;
    try {
      path = await _recorder.stop();
    } on Object catch (e) {
      debugPrint('Voice message did not stop: $e');
    }
    if (!ref.mounted || turn != _turn) return await _delete(path);
    if (_length < minLength) {
      unawaited(_delete(path));
      state = VoiceState(
        phase: VoicePhase.failed,
        error: ref.read(l10nProvider).voiceNothingHeard,
        heardNothing: true,
      );
      return;
    }
    _path = path;
    await _transcribe(turn);
  }

  /// Tries the same sound again, or listens anew when there was nothing in
  /// it.
  Future<void> retry() async {
    if (state.phase != VoicePhase.failed) return;
    final onText = _onText;
    if (state.heardNothing || _path == null) {
      await _release();
      if (ref.mounted && onText != null) await start(onText);
      return;
    }
    state = const VoiceState(phase: VoicePhase.transcribing);
    await _transcribe(_turn);
  }

  Future<void> _transcribe(int turn) async {
    final path = _path;
    final l = ref.read(l10nProvider);
    if (path == null) {
      state = VoiceState(
        phase: VoicePhase.failed,
        error: l.somethingWentWrong,
        heardNothing: true,
      );
      return;
    }
    String text;
    try {
      final heard = await ref
          .read(aiServiceProvider)
          .transcribe(
            path,
            language: ref.read(settingsProvider).spokenLanguage.code,
            duration: _length,
            question: true,
          );
      text = heard.text.trim();
    } on Object catch (e) {
      if (!ref.mounted || turn != _turn) return;
      if (e is! AiFailure) debugPrint('Voice message failed: $e');
      if (e is AiPlanLimit) {
        unawaited(ref.read(planProvider.notifier).refresh());
      }
      state = VoiceState(
        phase: VoicePhase.failed,
        error: e is AiFailure ? e.localized(l) : l.somethingWentWrong,
        planLimited: e is AiPlanLimit,
      );
      return;
    }
    if (!ref.mounted || turn != _turn) return;
    unawaited(_delete(path));
    _path = null;
    if (text.isEmpty) {
      state = VoiceState(
        phase: VoicePhase.failed,
        error: l.voiceNothingHeard,
        heardNothing: true,
      );
      return;
    }
    state = const VoiceState(phase: VoicePhase.answering);
    _onText?.call(text);
    // Nothing to wait for, e.g. another answer was still arriving.
    if (!ref.read(chatProvider).streaming) state = const VoiceState();
  }

  /// Gives up on the message, or stops the answer to it. Completes once the
  /// microphone is free.
  Future<void> cancel() async {
    switch (state.phase) {
      case VoicePhase.idle:
        return;
      case VoicePhase.answering:
        // The end of the answer ends the voice message as well.
        ref.read(chatProvider.notifier).stop();
      case VoicePhase.listening || VoicePhase.transcribing || VoicePhase.failed:
        _turn++;
        final released = _release();
        state = const VoiceState();
        await released;
    }
  }

  /// Gives up on a message that isn't sent yet; an answer may go on.
  Future<void> leave() async {
    if (state.phase != VoicePhase.answering) await cancel();
  }

  void _stopClock() {
    _clock?.cancel();
    _watch.stop();
    unawaited(_levels?.cancel());
    _levels = null;
    level = 0;
  }

  Future<void> _release() async {
    // The clock runs exactly while the microphone is on.
    final recording = _clock?.isActive ?? false;
    final path = _path;
    _path = null;
    _stopClock();
    if (recording) {
      try {
        await _recorder.cancel();
      } on Object catch (e) {
        debugPrint('Voice message did not cancel: $e');
      }
    }
    await _delete(path);
  }

  static Future<void> _delete(String? path) async {
    if (path == null || kIsWeb) return;
    try {
      await File(path).delete();
    } on FileSystemException {
      // Already gone.
    }
  }
}

final voiceMessageProvider = NotifierProvider<VoiceMessage, VoiceState>(
  VoiceMessage.new,
);

/// How strongly the glow shows a waveform [level].
///
/// The level is the loudest sample on a scale made for bars, where even a
/// quiet room stands well above zero. The glow expects the average loudness,
/// about 12 dB lower in speech, times the gain it was tuned with.
double glowFromLevel(double level) {
  if (level <= 0) return 0;
  final db = level * 50 - 50 - 12;
  return math.min(1, math.pow(10, db / 20) * 15.5).toDouble();
}
