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

/// What the user mostly records; tunes summary vocabulary.
enum UseCase {
  meetings('Meetings', 'Team calls & syncs'),
  lectures('Lectures', 'Classes & talks'),
  interviews('Interviews', 'Research & hiring'),
  voiceNotes('Voice Notes', 'Ideas on the go'),
  podcasts('Podcasts', 'Content & shows'),
  salesCalls('Sales Calls', 'Demos & deals');

  new(this.label, this.detail);

  final String label;
  final String detail;
}

/// How summaries are written.
enum SummaryStyle {
  balanced('Balanced', 'Overview, key points and action items.'),
  brief('Brief', 'A few lines. Just the gist.'),
  detailed('Detailed', 'Fuller overview, more key points.'),
  actionFocused('Action-focused', 'Decisions, owners and next steps first.');

  new(this.label, this.detail);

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
    this.onboardingDone = false,
    this.useCases = const {},
    this.summaryStyle = SummaryStyle.balanced,
    this.darkMode = false,
  });

  factory fromJson(Map<String, Object?> json) => AppSettings(
    userName: (json['userName'] as String?) ?? '',
    autoProcess: (json['autoProcess'] as bool?) ?? true,
    audioQuality:
        AudioQuality.values.asNameMap()[json['audioQuality']] ??
        AudioQuality.standard,
    onboardingDone: (json['onboardingDone'] as bool?) ?? false,
    useCases: {
      for (final name in (json['useCases'] as List<Object?>?) ?? const [])
        ?UseCase.values.asNameMap()[name],
    },
    summaryStyle:
        SummaryStyle.values.asNameMap()[json['summaryStyle']] ??
        SummaryStyle.balanced,
    darkMode: (json['darkMode'] as bool?) ?? false,
  );

  /// Shown in the Home greeting; empty until the user sets it.
  final String userName;

  /// Whether a saved recording is transcribed and summarized straight away.
  final bool autoProcess;

  final AudioQuality audioQuality;

  /// Whether the welcome and onboarding steps have been completed or skipped.
  final bool onboardingDone;

  final Set<UseCase> useCases;

  final SummaryStyle summaryStyle;

  final bool darkMode;

  AppSettings copyWith({
    String? userName,
    bool? autoProcess,
    AudioQuality? audioQuality,
    bool? onboardingDone,
    Set<UseCase>? useCases,
    SummaryStyle? summaryStyle,
    bool? darkMode,
  }) => AppSettings(
    userName: userName ?? this.userName,
    autoProcess: autoProcess ?? this.autoProcess,
    audioQuality: audioQuality ?? this.audioQuality,
    onboardingDone: onboardingDone ?? this.onboardingDone,
    useCases: useCases ?? this.useCases,
    summaryStyle: summaryStyle ?? this.summaryStyle,
    darkMode: darkMode ?? this.darkMode,
  );

  Map<String, Object?> toJson() => {
    'userName': userName,
    'autoProcess': autoProcess,
    'audioQuality': audioQuality.name,
    'onboardingDone': onboardingDone,
    'useCases': [for (final u in useCases) u.name],
    'summaryStyle': summaryStyle.name,
    'darkMode': darkMode,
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
      'onboardingDone': prefs.getBool('${_prefix}onboardingDone'),
      'useCases': prefs.getStringList('${_prefix}useCases'),
      'summaryStyle': prefs.getString('${_prefix}summaryStyle'),
      'darkMode': prefs.getBool('${_prefix}darkMode'),
    });
  }

  @override
  Future<void> save(AppSettings settings) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('${_prefix}userName', settings.userName);
    await prefs.setBool('${_prefix}autoProcess', settings.autoProcess);
    await prefs.setString('${_prefix}audioQuality', settings.audioQuality.name);
    await prefs.setBool('${_prefix}onboardingDone', settings.onboardingDone);
    await prefs.setStringList('${_prefix}useCases', [
      for (final u in settings.useCases) u.name,
    ]);
    await prefs.setString('${_prefix}summaryStyle', settings.summaryStyle.name);
    await prefs.setBool('${_prefix}darkMode', settings.darkMode);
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

/// Settings read before the first frame, so routing starts in the right
/// place. When null, settings load in the background.
final initialSettingsProvider = Provider<AppSettings?>((ref) => null);

/// Current settings; the single write path for them.
class SettingsController extends Notifier<AppSettings> {
  SettingsStore get _store => ref.read(settingsStoreProvider);
  Future<void> _pending = Future.value();
  bool _changed = false;

  @override
  AppSettings build() {
    final initial = ref.read(initialSettingsProvider);
    if (initial != null) return initial;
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

  void setDarkMode({required bool enabled}) =>
      _set(state.copyWith(darkMode: enabled));

  void setSummaryStyle(SummaryStyle style) =>
      _set(state.copyWith(summaryStyle: style));

  void setUseCases(Set<UseCase> useCases) =>
      _set(state.copyWith(useCases: Set.unmodifiable(useCases)));

  /// Marks the welcome and onboarding steps as done.
  void completeOnboarding() => _set(state.copyWith(onboardingDone: true));

  /// Back to a first-launch state, after the account is deleted. The theme
  /// stays as the user chose it.
  void reset() => _set(AppSettings(darkMode: state.darkMode));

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
