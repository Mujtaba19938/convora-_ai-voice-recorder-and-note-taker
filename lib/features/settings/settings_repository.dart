import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Recording quality. Both are mono AAC; [high] doubles the file size.
enum AudioQuality {
  standard(64000, 16000, 'Standard', 'About 0.5 MB a minute. Best for speech.'),
  high(128000, 44100, 'High', 'About 1 MB a minute. Up to ~25 min for AI.');

  new(this.bitRate, this.sampleRate, this.label, this.detail);

  final int bitRate;
  final int sampleRate;
  final String label;
  final String detail;
}

/// The user's preferences.
@immutable
class AppSettings {
  const new({
    this.userName = '',
    this.autoProcess = true,
    this.audioQuality = AudioQuality.standard,
  });

  factory fromJson(Map<String, Object?> json) => AppSettings(
    userName: (json['userName'] as String?) ?? '',
    autoProcess: (json['autoProcess'] as bool?) ?? true,
    audioQuality:
        AudioQuality.values.asNameMap()[json['audioQuality']] ??
        AudioQuality.standard,
  );

  /// Shown in the Home greeting; empty until the user sets it.
  final String userName;

  /// Whether a saved recording is transcribed and summarized straight away.
  final bool autoProcess;

  final AudioQuality audioQuality;

  AppSettings copyWith({
    String? userName,
    bool? autoProcess,
    AudioQuality? audioQuality,
  }) => AppSettings(
    userName: userName ?? this.userName,
    autoProcess: autoProcess ?? this.autoProcess,
    audioQuality: audioQuality ?? this.audioQuality,
  );

  Map<String, Object?> toJson() => {
    'userName': userName,
    'autoProcess': autoProcess,
    'audioQuality': audioQuality.name,
  };
}

/// Where settings are kept between launches.
abstract interface class SettingsStore {
  Future<AppSettings> load();
  Future<void> save(AppSettings settings);
}

class SharedPrefsSettingsStore implements SettingsStore {
  static const _prefix = 'settings.';

  @override
  Future<AppSettings> load() async {
    final prefs = await SharedPreferences.getInstance();
    return AppSettings.fromJson({
      'userName': prefs.getString('${_prefix}userName'),
      'autoProcess': prefs.getBool('${_prefix}autoProcess'),
      'audioQuality': prefs.getString('${_prefix}audioQuality'),
    });
  }

  @override
  Future<void> save(AppSettings settings) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('${_prefix}userName', settings.userName);
    await prefs.setBool('${_prefix}autoProcess', settings.autoProcess);
    await prefs.setString('${_prefix}audioQuality', settings.audioQuality.name);
  }
}

/// Keeps settings in memory only: for tests.
class InMemorySettingsStore implements SettingsStore {
  new([this.saved = const AppSettings()]);

  AppSettings saved;

  @override
  Future<AppSettings> load() async => saved;

  @override
  Future<void> save(AppSettings settings) async => saved = settings;
}

final settingsStoreProvider = Provider<SettingsStore>(
  (ref) => SharedPrefsSettingsStore(),
);

/// Current settings; the single write path for them.
class SettingsController extends Notifier<AppSettings> {
  SettingsStore get _store => ref.read(settingsStoreProvider);
  Future<void> _pending = Future.value();
  bool _changed = false;

  @override
  AppSettings build() {
    unawaited(_load());
    return const AppSettings();
  }

  Future<void> _load() async {
    final loaded = await _store.load();
    // A change made while loading wins over what was stored.
    if (ref.mounted && !_changed) state = loaded;
  }

  void setUserName(String name) => _set(state.copyWith(userName: name.trim()));

  void setAutoProcess({required bool enabled}) =>
      _set(state.copyWith(autoProcess: enabled));

  void setAudioQuality(AudioQuality quality) =>
      _set(state.copyWith(audioQuality: quality));

  /// Waits for queued writes; for tests.
  Future<void> flush() => _pending;

  void _set(AppSettings next) {
    _changed = true;
    state = next;
    _pending = _pending
        .then((_) => _store.save(next))
        .catchError(
          (Object e, StackTrace st) =>
              debugPrint('Saving settings failed: $e\n$st'),
        );
  }
}

final settingsProvider = NotifierProvider<SettingsController, AppSettings>(
  SettingsController.new,
);
