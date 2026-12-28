import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// What a recording captures.
enum RecordSource {
  /// The microphone: your voice and the room.
  mic,

  /// What the phone plays, mixed with the microphone (Android 10+).
  phoneAndMic,

  /// Only what the phone plays, like a screen recording (Android 10+).
  phone;

  /// Whether this records the phone's own sound.
  bool get isPhone => this != mic;
}

/// Recording quality. Both are mono AAC; [high] doubles the file size.
/// Labels live in `lib/l10n/l10n.dart`.
enum AudioQuality {
  standard(64000, 16000),
  high(128000, 44100);

  new(this.bitRate, this.sampleRate);

  final int bitRate;
  final int sampleRate;
}

/// What the user mostly records; tunes summary vocabulary.
enum UseCase {
  meetings,
  lectures,
  interviews,
  voiceNotes,
  podcasts,
  salesCalls,
}

/// How summaries are written.
enum SummaryStyle { balanced, brief, detailed, actionFocused }

/// The language the app's screens are shown in.
enum AppLanguage {
  system(null, ''),
  english('en', 'English'),
  urdu('ur', 'اردو'),
  arabic('ar', 'العربية');

  new(this.code, this.nativeName);

  /// Locale code, or null to follow the phone.
  final String? code;

  /// The language's name in itself; empty for [system].
  final String nativeName;
}

/// The language spoken in recordings, passed to transcription.
///
/// [auto] lets the transcriber detect it for each recording.
enum SpokenLanguage {
  auto(null, ''),
  english('en', 'English'),
  urdu('ur', 'اردو'),
  arabic('ar', 'العربية'),
  hindi('hi', 'हिन्दी'),
  bengali('bn', 'বাংলা'),
  persian('fa', 'فارسی'),
  punjabi('pa', 'ਪੰਜਾਬੀ'),
  turkish('tr', 'Türkçe'),
  indonesian('id', 'Bahasa Indonesia'),
  malay('ms', 'Bahasa Melayu'),
  spanish('es', 'Español'),
  french('fr', 'Français'),
  german('de', 'Deutsch'),
  portuguese('pt', 'Português'),
  chinese('zh', '中文');

  new(this.code, this.nativeName);

  /// ISO 639-1 code the transcriber takes, or null to detect.
  final String? code;

  /// The language's name in itself; empty for [auto].
  final String nativeName;
}

/// How transcripts are written once speech is turned into text.
enum TranscriptScript {
  /// Whatever the transcriber produced.
  asSpoken(null),

  /// Urdu in Latin letters, English words kept in English.
  romanUrdu('roman_urdu'),

  /// Urdu in Urdu script.
  urdu('urdu'),

  /// Translated into English.
  english('english');

  new(this.target);

  /// The backend's rewrite target, or null for no rewrite.
  final String? target;
}

/// The user's preferences.
/// The speeds the player offers, in the order its button steps through.
const playbackSpeeds = [1.0, 1.25, 1.5, 2.0, 0.75];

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
    this.appLanguage = AppLanguage.system,
    this.spokenLanguage = SpokenLanguage.auto,
    this.transcriptScript = TranscriptScript.asSpoken,
    this.backgroundAsked = false,
    this.autoReminders = true,
    this.reminderLeadMinutes = 30,
    this.remindersAsked = false,
    this.exactAlarmAsked = false,
    this.morningSummary = false,
    this.morningSummaryMinutes = 8 * 60,
    this.consentShown = false,
    this.trialEndsAt,
    this.lastUpdateCheck,
    this.appLock = false,
    this.folders = const [],
    this.lastSaveFolder,
    this.playbackSpeed = 1,
    this.recordSource = RecordSource.mic,
    this.reduceRoomNoise = true,
    this.recordSourceChosen = false,
    this.offlineMode = false,
    this.crashReports = true,
    this.shareUsage,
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
    appLanguage:
        AppLanguage.values.asNameMap()[json['appLanguage']] ??
        AppLanguage.system,
    spokenLanguage:
        SpokenLanguage.values.asNameMap()[json['spokenLanguage']] ??
        SpokenLanguage.auto,
    transcriptScript:
        TranscriptScript.values.asNameMap()[json['transcriptScript']] ??
        TranscriptScript.asSpoken,
    backgroundAsked: (json['backgroundAsked'] as bool?) ?? false,
    autoReminders: (json['autoReminders'] as bool?) ?? true,
    reminderLeadMinutes: switch (json['reminderLeadMinutes']) {
      final int m when reminderLeadChoices.contains(m) => m,
      _ => 30,
    },
    remindersAsked: (json['remindersAsked'] as bool?) ?? false,
    exactAlarmAsked: (json['exactAlarmAsked'] as bool?) ?? false,
    morningSummary: (json['morningSummary'] as bool?) ?? false,
    morningSummaryMinutes: switch (json['morningSummaryMinutes']) {
      final int m when m >= 0 && m < 24 * 60 => m,
      _ => 8 * 60,
    },
    consentShown: (json['consentShown'] as bool?) ?? false,
    trialEndsAt: switch (json['trialEndsAt']) {
      final int ms => DateTime.fromMillisecondsSinceEpoch(ms),
      _ => null,
    },
    lastUpdateCheck: switch (json['lastUpdateCheck']) {
      final int ms => DateTime.fromMillisecondsSinceEpoch(ms),
      _ => null,
    },
    appLock: (json['appLock'] as bool?) ?? false,
    folders: [
      for (final f in (json['folders'] as List<Object?>?) ?? const [])
        if (f is String && f.trim().isNotEmpty) f.trim(),
    ],
    lastSaveFolder: switch (json['lastSaveFolder']) {
      final String f when f.trim().isNotEmpty => f.trim(),
      _ => null,
    },
    playbackSpeed: switch (json['playbackSpeed']) {
      final num v when playbackSpeeds.contains(v.toDouble()) => v.toDouble(),
      _ => 1,
    },
    recordSource:
        RecordSource.values.asNameMap()[json['recordSource']] ??
        // 1.4.0 kept a plain switch, which meant phone audio with the mic.
        ((json['phoneAudio'] as bool?) ?? false
            ? RecordSource.phoneAndMic
            : RecordSource.mic),
    reduceRoomNoise: (json['reduceRoomNoise'] as bool?) ?? true,
    recordSourceChosen: (json['recordSourceChosen'] as bool?) ?? false,
    offlineMode: (json['offlineMode'] as bool?) ?? false,
    crashReports: (json['crashReports'] as bool?) ?? true,
    shareUsage: json['shareUsage'] as bool?,
  );

  /// The lead times offered for reminders before a timed to-do, in minutes.
  static const reminderLeadChoices = [15, 30, 60];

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

  final AppLanguage appLanguage;

  final SpokenLanguage spokenLanguage;

  final TranscriptScript transcriptScript;

  /// Whether the user was asked to allow recording with the phone locked.
  final bool backgroundAsked;

  /// Whether dated to-dos remind the user without a time being picked.
  final bool autoReminders;

  /// How long before a timed to-do its automatic reminder comes, in minutes.
  final int reminderLeadMinutes;

  /// Whether the user was asked to allow reminder notifications.
  final bool remindersAsked;

  /// Whether the user was asked to let reminders come on the minute.
  final bool exactAlarmAsked;

  /// Whether a notification each morning lists the day's to-dos.
  final bool morningSummary;

  /// When it comes, in minutes after midnight.
  final int morningSummaryMinutes;

  /// Whether the note about getting consent to record others was shown.
  final bool consentShown;

  /// When a free trial bought on this phone ends, for the reminder before
  /// it turns into a paid plan.
  final DateTime? trialEndsAt;

  /// When the app last looked for an update by itself (sideloaded APK).
  final DateTime? lastUpdateCheck;

  /// Whether opening the app asks for the phone's fingerprint, face or
  /// screen lock.
  final bool appLock;

  /// Folders the user made, kept even while no recording is in them.
  final List<String> folders;

  /// The folder last picked on the save sheet, offered again next time.
  final String? lastSaveFolder;

  /// How fast recordings play back; one of [playbackSpeeds].
  final double playbackSpeed;

  /// What the recorder captures; the phone options need Android 10+.
  final RecordSource recordSource;

  /// Whether Phone + mic keeps the mic silent between words, so steady
  /// room noise stays out.
  final bool reduceRoomNoise;

  /// Whether the "Record from" sheet has been shown, so it opens by itself
  /// only the first time.
  final bool recordSourceChosen;

  /// Whether recordings made without internet are transcribed on this phone.
  final bool offlineMode;

  /// Whether the app may report its crashes to the developers.
  final bool crashReports;

  /// Whether to share usage data; null until the person has answered.
  final bool? shareUsage;

  Duration get reminderLead => Duration(minutes: reminderLeadMinutes);

  AppSettings copyWith({
    String? userName,
    bool? autoProcess,
    AudioQuality? audioQuality,
    bool? onboardingDone,
    Set<UseCase>? useCases,
    SummaryStyle? summaryStyle,
    bool? darkMode,
    AppLanguage? appLanguage,
    SpokenLanguage? spokenLanguage,
    TranscriptScript? transcriptScript,
    bool? backgroundAsked,
    bool? autoReminders,
    int? reminderLeadMinutes,
    bool? remindersAsked,
    bool? exactAlarmAsked,
    bool? morningSummary,
    int? morningSummaryMinutes,
    bool? consentShown,
    DateTime? trialEndsAt,
    DateTime? lastUpdateCheck,
    bool? appLock,
    List<String>? folders,
    String? lastSaveFolder,
    bool clearLastSaveFolder = false,
    double? playbackSpeed,
    RecordSource? recordSource,
    bool? reduceRoomNoise,
    bool? recordSourceChosen,
    bool? offlineMode,
    bool? crashReports,
    bool? shareUsage,
  }) => AppSettings(
    userName: userName ?? this.userName,
    autoProcess: autoProcess ?? this.autoProcess,
    audioQuality: audioQuality ?? this.audioQuality,
    onboardingDone: onboardingDone ?? this.onboardingDone,
    useCases: useCases ?? this.useCases,
    summaryStyle: summaryStyle ?? this.summaryStyle,
    darkMode: darkMode ?? this.darkMode,
    appLanguage: appLanguage ?? this.appLanguage,
    spokenLanguage: spokenLanguage ?? this.spokenLanguage,
    transcriptScript: transcriptScript ?? this.transcriptScript,
    backgroundAsked: backgroundAsked ?? this.backgroundAsked,
    autoReminders: autoReminders ?? this.autoReminders,
    reminderLeadMinutes: reminderLeadMinutes ?? this.reminderLeadMinutes,
    remindersAsked: remindersAsked ?? this.remindersAsked,
    exactAlarmAsked: exactAlarmAsked ?? this.exactAlarmAsked,
    morningSummary: morningSummary ?? this.morningSummary,
    morningSummaryMinutes: morningSummaryMinutes ?? this.morningSummaryMinutes,
    consentShown: consentShown ?? this.consentShown,
    trialEndsAt: trialEndsAt ?? this.trialEndsAt,
    lastUpdateCheck: lastUpdateCheck ?? this.lastUpdateCheck,
    appLock: appLock ?? this.appLock,
    folders: folders ?? this.folders,
    lastSaveFolder: clearLastSaveFolder
        ? null
        : lastSaveFolder ?? this.lastSaveFolder,
    playbackSpeed: playbackSpeed ?? this.playbackSpeed,
    recordSource: recordSource ?? this.recordSource,
    reduceRoomNoise: reduceRoomNoise ?? this.reduceRoomNoise,
    recordSourceChosen: recordSourceChosen ?? this.recordSourceChosen,
    offlineMode: offlineMode ?? this.offlineMode,
    crashReports: crashReports ?? this.crashReports,
    shareUsage: shareUsage ?? this.shareUsage,
  );

  Map<String, Object?> toJson() => {
    'userName': userName,
    'autoProcess': autoProcess,
    'audioQuality': audioQuality.name,
    'onboardingDone': onboardingDone,
    'useCases': [for (final u in useCases) u.name],
    'summaryStyle': summaryStyle.name,
    'darkMode': darkMode,
    'appLanguage': appLanguage.name,
    'spokenLanguage': spokenLanguage.name,
    'transcriptScript': transcriptScript.name,
    'backgroundAsked': backgroundAsked,
    'autoReminders': autoReminders,
    'reminderLeadMinutes': reminderLeadMinutes,
    'remindersAsked': remindersAsked,
    'exactAlarmAsked': exactAlarmAsked,
    'morningSummary': morningSummary,
    'morningSummaryMinutes': morningSummaryMinutes,
    'consentShown': consentShown,
    'trialEndsAt': ?trialEndsAt?.millisecondsSinceEpoch,
    'lastUpdateCheck': ?lastUpdateCheck?.millisecondsSinceEpoch,
    'appLock': appLock,
    'folders': folders,
    'lastSaveFolder': ?lastSaveFolder,
    'playbackSpeed': playbackSpeed,
    'recordSource': recordSource.name,
    'reduceRoomNoise': reduceRoomNoise,
    'recordSourceChosen': recordSourceChosen,
    'offlineMode': offlineMode,
    'crashReports': crashReports,
    'shareUsage': shareUsage,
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
      'appLanguage': prefs.getString('${_prefix}appLanguage'),
      'spokenLanguage': prefs.getString('${_prefix}spokenLanguage'),
      'transcriptScript': prefs.getString('${_prefix}transcriptScript'),
      'backgroundAsked': prefs.getBool('${_prefix}backgroundAsked'),
      'autoReminders': prefs.getBool('${_prefix}autoReminders'),
      'reminderLeadMinutes': prefs.getInt('${_prefix}reminderLeadMinutes'),
      'remindersAsked': prefs.getBool('${_prefix}remindersAsked'),
      'exactAlarmAsked': prefs.getBool('${_prefix}exactAlarmAsked'),
      'morningSummary': prefs.getBool('${_prefix}morningSummary'),
      'morningSummaryMinutes': prefs.getInt('${_prefix}morningSummaryMinutes'),
      'consentShown': prefs.getBool('${_prefix}consentShown'),
      'trialEndsAt': prefs.getInt('${_prefix}trialEndsAt'),
      'lastUpdateCheck': prefs.getInt('${_prefix}lastUpdateCheck'),
      'appLock': prefs.getBool('${_prefix}appLock'),
      'folders': prefs.getStringList('${_prefix}folders'),
      'lastSaveFolder': prefs.getString('${_prefix}lastSaveFolder'),
      'playbackSpeed': prefs.getDouble('${_prefix}playbackSpeed'),
      'recordSource': prefs.getString('${_prefix}recordSource'),
      'phoneAudio': prefs.getBool('${_prefix}phoneAudio'),
      'reduceRoomNoise': prefs.getBool('${_prefix}reduceRoomNoise'),
      'recordSourceChosen': prefs.getBool('${_prefix}recordSourceChosen'),
      'offlineMode': prefs.getBool('${_prefix}offlineMode'),
      'crashReports': prefs.getBool('${_prefix}crashReports'),
      'shareUsage': prefs.getBool('${_prefix}shareUsage'),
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
    await prefs.setString('${_prefix}appLanguage', settings.appLanguage.name);
    await prefs.setString(
      '${_prefix}spokenLanguage',
      settings.spokenLanguage.name,
    );
    await prefs.setString(
      '${_prefix}transcriptScript',
      settings.transcriptScript.name,
    );
    await prefs.setBool('${_prefix}backgroundAsked', settings.backgroundAsked);
    await prefs.setBool('${_prefix}autoReminders', settings.autoReminders);
    await prefs.setInt(
      '${_prefix}reminderLeadMinutes',
      settings.reminderLeadMinutes,
    );
    await prefs.setBool('${_prefix}remindersAsked', settings.remindersAsked);
    await prefs.setBool('${_prefix}exactAlarmAsked', settings.exactAlarmAsked);
    await prefs.setBool('${_prefix}morningSummary', settings.morningSummary);
    await prefs.setInt(
      '${_prefix}morningSummaryMinutes',
      settings.morningSummaryMinutes,
    );
    await prefs.setBool('${_prefix}consentShown', settings.consentShown);
    if (settings.trialEndsAt case final t?) {
      await prefs.setInt('${_prefix}trialEndsAt', t.millisecondsSinceEpoch);
    } else {
      await prefs.remove('${_prefix}trialEndsAt');
    }
    if (settings.lastUpdateCheck case final t?) {
      await prefs.setInt('${_prefix}lastUpdateCheck', t.millisecondsSinceEpoch);
    }
    await prefs.setBool('${_prefix}appLock', settings.appLock);
    await prefs.setStringList('${_prefix}folders', settings.folders);
    if (settings.lastSaveFolder case final f?) {
      await prefs.setString('${_prefix}lastSaveFolder', f);
    } else {
      await prefs.remove('${_prefix}lastSaveFolder');
    }
    await prefs.setDouble('${_prefix}playbackSpeed', settings.playbackSpeed);
    await prefs.setString('${_prefix}recordSource', settings.recordSource.name);
    await prefs.setBool('${_prefix}reduceRoomNoise', settings.reduceRoomNoise);
    await prefs.setBool(
      '${_prefix}recordSourceChosen',
      settings.recordSourceChosen,
    );
    await prefs.setBool('${_prefix}offlineMode', settings.offlineMode);
    await prefs.setBool('${_prefix}crashReports', settings.crashReports);
    if (settings.shareUsage case final share?) {
      await prefs.setBool('${_prefix}shareUsage', share);
    }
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

  void setRecordSource(RecordSource source) =>
      _set(state.copyWith(recordSource: source));

  void setReduceRoomNoise({required bool enabled}) =>
      _set(state.copyWith(reduceRoomNoise: enabled));

  void markRecordSourceChosen() =>
      _set(state.copyWith(recordSourceChosen: true));

  void setOfflineMode({required bool enabled}) =>
      _set(state.copyWith(offlineMode: enabled));

  void setCrashReports({required bool enabled}) =>
      _set(state.copyWith(crashReports: enabled));

  void setShareUsage({required bool enabled}) =>
      _set(state.copyWith(shareUsage: enabled));

  void setDarkMode({required bool enabled}) =>
      _set(state.copyWith(darkMode: enabled));

  void setAppLanguage(AppLanguage language) =>
      _set(state.copyWith(appLanguage: language));

  void setSpokenLanguage(SpokenLanguage language) =>
      _set(state.copyWith(spokenLanguage: language));

  void setTranscriptScript(TranscriptScript script) =>
      _set(state.copyWith(transcriptScript: script));

  void markBackgroundAsked() => _set(state.copyWith(backgroundAsked: true));

  void setAutoReminders({required bool enabled}) =>
      _set(state.copyWith(autoReminders: enabled));

  void setAppLock({required bool enabled}) =>
      _set(state.copyWith(appLock: enabled));

  void setPlaybackSpeed(double speed) {
    if (!playbackSpeeds.contains(speed)) return;
    _set(state.copyWith(playbackSpeed: speed));
  }

  /// Keeps [name] as a folder even while it's empty.
  void addFolder(String name) {
    final n = name.trim();
    if (n.isEmpty || state.folders.contains(n)) return;
    _set(state.copyWith(folders: [...state.folders, n]));
  }

  /// Follows a folder rename in the kept folders and the save default.
  void renameFolderEntry(String from, String to) {
    final n = to.trim();
    if (n.isEmpty) return;
    final had = state.folders.contains(from);
    _set(
      state.copyWith(
        folders: [
          for (final f in state.folders)
            if (f != from && f != n) f,
          if (had) n,
        ],
        lastSaveFolder: state.lastSaveFolder == from ? n : null,
      ),
    );
  }

  /// Forgets a removed folder.
  void removeFolderEntry(String name) => _set(
    state.copyWith(
      folders: [
        for (final f in state.folders)
          if (f != name) f,
      ],
      clearLastSaveFolder: state.lastSaveFolder == name,
    ),
  );

  void setLastSaveFolder(String? folder) => _set(
    folder == null
        ? state.copyWith(clearLastSaveFolder: true)
        : state.copyWith(lastSaveFolder: folder),
  );

  void setReminderLead(int minutes) =>
      _set(state.copyWith(reminderLeadMinutes: minutes));

  void setMorningSummary({required bool enabled}) =>
      _set(state.copyWith(morningSummary: enabled));

  void setMorningSummaryMinutes(int minutes) =>
      _set(state.copyWith(morningSummaryMinutes: minutes));

  void markExactAlarmAsked() {
    if (!state.exactAlarmAsked) _set(state.copyWith(exactAlarmAsked: true));
  }

  void markConsentShown() {
    if (!state.consentShown) _set(state.copyWith(consentShown: true));
  }

  void setTrialEndsAt(DateTime at) => _set(state.copyWith(trialEndsAt: at));

  void setLastUpdateCheck(DateTime at) =>
      _set(state.copyWith(lastUpdateCheck: at));

  void markRemindersAsked() {
    if (!state.remindersAsked) _set(state.copyWith(remindersAsked: true));
  }

  void setSummaryStyle(SummaryStyle style) =>
      _set(state.copyWith(summaryStyle: style));

  void setUseCases(Set<UseCase> useCases) =>
      _set(state.copyWith(useCases: Set.unmodifiable(useCases)));

  /// Marks the welcome and onboarding steps as done.
  void completeOnboarding() => _set(state.copyWith(onboardingDone: true));

  /// Back to a first-launch state, after the account is deleted. The theme,
  /// app language and crash reports stay as the user chose them.
  void reset() => _set(
    AppSettings(
      darkMode: state.darkMode,
      appLanguage: state.appLanguage,
      crashReports: state.crashReports,
      shareUsage: state.shareUsage,
    ),
  );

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
