import 'package:convora/core/audio/playback_service.dart';
import 'package:convora/core/crash_reports.dart';
import 'package:convora/features/ai/ai_service.dart';
import 'package:convora/features/ai/chat_controller.dart';
import 'package:convora/features/ai/connection.dart';
import 'package:convora/features/auth/auth_service.dart';
import 'package:convora/features/background/background_work.dart';
import 'package:convora/features/billing/billing_service.dart';
import 'package:convora/features/billing/plans.dart';
import 'package:convora/features/legal/legal_links.dart';
import 'package:convora/features/library/attachments.dart';
import 'package:convora/features/library/audio_import.dart';
import 'package:convora/features/library/cloud_sync.dart';
import 'package:convora/features/library/export.dart';
import 'package:convora/features/library/recordings_repository.dart';
import 'package:convora/features/library/video_import.dart';
import 'package:convora/features/library/widget_recordings.dart';
import 'package:convora/features/lock/app_lock.dart';
import 'package:convora/features/offline/phone_speech.dart';
import 'package:convora/features/offline/speech_model.dart';
import 'package:convora/features/recording/phone_audio.dart';
import 'package:convora/features/recording/recorder_service.dart';
import 'package:convora/features/reminders/manual_todos.dart';
import 'package:convora/features/reminders/reminders.dart';
import 'package:convora/features/settings/settings_repository.dart';
import 'package:convora/features/updates/updates.dart';
import 'package:convora/features/usage/usage_data.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

export 'package:convora/core/audio/playback_service.dart'
    show FakePlaybackService;
export 'package:convora/features/ai/ai_service.dart' show FakeAiService;
export 'package:convora/features/ai/chat_controller.dart'
    show InMemoryChatStore;
export 'package:convora/features/auth/auth_service.dart'
    show AppUser, FakeAuthService;
export 'package:convora/features/background/background_work.dart'
    show FakeBackgroundPermissions, FakeBackgroundService;
export 'package:convora/features/legal/legal_links.dart' show FakeLinkOpener;
export 'package:convora/features/library/audio_import.dart'
    show FakeAudioFilePicker, FakeAudioProbe, FakeShareInbox, SharedFile;
export 'package:convora/features/library/cloud_sync.dart' show FakeCloudSync;
export 'package:convora/features/library/recordings_repository.dart'
    show InMemoryRecordingsStore;
export 'package:convora/features/recording/phone_audio.dart'
    show FakeCallDetector, FakePhoneAudioRecorder;
export 'package:convora/features/recording/recorder_service.dart'
    show FakeRecorderService, MicDevice, MicPermission;
export 'package:convora/features/reminders/manual_todos.dart'
    show InMemoryManualTodosStore;
export 'package:convora/features/settings/settings_repository.dart'
    show AppSettings, InMemorySettingsStore;
export 'package:convora/features/updates/updates.dart'
    show AppRelease, FakeApkInstaller, FakeUpdateSource;

/// Settable clock.
class FakeClock {
  new(this.now);

  DateTime now;

  void advance(Duration d) => now = now.add(d);

  DateTime call() => now;
}

/// The signed-in user most tests start with.
const testUser = AppUser(id: 'uid-1', email: 'sara@example.com', name: 'Sara');

/// Test doubles for every plugin-backed provider.
///
/// By default the user has finished onboarding and is signed in; pass
/// `onboarded` / `signedIn` false to start earlier in the flow.
class Fakes {
  new({
    MicPermission permission = MicPermission.granted,
    bool onboarded = true,
    bool signedIn = true,
    bool accounts = true,
    AppUser user = testUser,
  }) : recorder = FakeRecorderService(permission: permission),
       settings = InMemorySettingsStore(AppSettings(onboardingDone: onboarded)),
       auth = FakeAuthService(
         user: signedIn ? user : null,
         isAvailable: accounts,
       );

  final FakeRecorderService recorder;
  final clock = FakeClock(DateTime(2026, 12, 8, 21, 40));
  final store = InMemoryRecordingsStore();
  final playback = FakePlaybackService();
  final ai = FakeAiService();
  final connection = FakeConnection();

  /// Not there unless a test turns it on.
  final speech = FakePhoneSpeech()..isSupported = false;
  final speechModel = FakeSpeechModelStore();
  final InMemorySettingsStore settings;
  final chat = InMemoryChatStore();
  final cloud = FakeCloudSync();
  final inbox = FakeShareInbox();
  final probe = FakeAudioProbe();
  final video = FakeVideoReader();
  final audioFiles = FakeAudioFilePicker();
  final widgetInbox = FakeWidgetRecordingsInbox();

  /// Not offered unless a test turns it on.
  final phoneAudio = FakePhoneAudioRecorder(supported: false);
  final calls = FakeCallDetector();

  /// The in-app updater is off unless a test turns it on, as in the Play
  /// build; this build is number 34.
  bool selfUpdate = false;
  int build = 34;
  final updates = FakeUpdateSource();
  final installer = FakeApkInstaller();
  final background = FakeBackgroundService();
  final backgroundPermissions = FakeBackgroundPermissions();

  /// False for an iPhone, where Android's background permissions don't
  /// exist.
  bool android = true;
  final reminders = FakeReminderScheduler();
  final todos = InMemoryManualTodosStore();
  final share = FakeShareService();
  final deviceAuth = FakeDeviceAuth();
  final links = FakeLinkOpener();
  final crashes = FakeCrashReporter();
  final usage = FakeUsageData();
  final files = MemoryAttachmentFiles();
  final picker = FakeAttachmentPicker();

  /// On Ultra, so every feature is open unless a test picks a plan.
  final billing = FakeBillingService()
    ..plan = PlanInfo(plan: Plan.ultra, limits: PlanLimits.of(Plan.ultra));
  final FakeAuthService auth;

  /// Whether the one-time note about consent to record was already seen;
  /// true so recording tests start straight away.
  bool consentSeen = true;

  List<Override> get overrides => [
    recorderServiceProvider.overrideWithValue(recorder),
    clockProvider.overrideWithValue(clock.call),
    recordingsStoreProvider.overrideWithValue(store),
    playbackServiceProvider.overrideWithValue(playback),
    aiServiceProvider.overrideWithValue(ai),
    connectionProvider.overrideWithValue(connection),
    phoneSpeechProvider.overrideWithValue(speech),
    speechModelStoreProvider.overrideWithValue(speechModel),
    attachmentFilesProvider.overrideWithValue(files),
    attachmentPickerProvider.overrideWithValue(picker),
    settingsStoreProvider.overrideWithValue(settings),
    initialSettingsProvider.overrideWithValue(
      consentSeen && !settings.saved.consentShown
          ? settings.saved.copyWith(consentShown: true)
          : settings.saved,
    ),
    authServiceProvider.overrideWithValue(auth),
    chatStoreProvider.overrideWithValue(chat),
    cloudSyncProvider.overrideWithValue(cloud),
    shareInboxProvider.overrideWithValue(inbox),
    audioProbeProvider.overrideWithValue(probe),
    videoReaderProvider.overrideWithValue(video),
    audioFilePickerProvider.overrideWithValue(audioFiles),
    widgetRecordingsInboxProvider.overrideWithValue(widgetInbox),
    phoneAudioRecorderProvider.overrideWithValue(phoneAudio),
    callDetectorProvider.overrideWithValue(calls),
    selfUpdateProvider.overrideWithValue(selfUpdate),
    currentBuildProvider.overrideWithValue(build),
    updateSourceProvider.overrideWithValue(updates),
    apkInstallerProvider.overrideWithValue(installer),
    backgroundServiceProvider.overrideWithValue(background),
    backgroundPermissionsProvider.overrideWithValue(
      android ? backgroundPermissions : const NoBackgroundPermissions(),
    ),
    reminderSchedulerProvider.overrideWithValue(reminders),
    manualTodosStoreProvider.overrideWithValue(todos),
    shareServiceProvider.overrideWithValue(share),
    deviceAuthProvider.overrideWithValue(deviceAuth),
    linkOpenerProvider.overrideWithValue(links),
    billingServiceProvider.overrideWithValue(billing),
    crashReporterProvider.overrideWithValue(crashes),
    usageDataProvider.overrideWithValue(usage),
  ];
}
