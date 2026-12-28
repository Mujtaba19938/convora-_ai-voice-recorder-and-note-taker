/// Backend settings, baked in at build time.
///
/// Defaults to the Convora project; point a build at another backend with
/// `--dart-define=SUPABASE_URL=...` and `--dart-define=SUPABASE_KEY=...`.
/// The key is the project's *publishable* key, which is designed to ship in
/// apps; the Groq and Anthropic keys live only on the server.
abstract final class AppConfig {
  /// Shown in Settings; keep in step with `version:` in pubspec.yaml.
  static const appVersion = '1.11.0';

  /// CI's build number (the GitHub run number); 0 for local builds.
  static const buildNumber = int.fromEnvironment('BUILD_NUMBER');

  /// Whether this build updates itself from GitHub Releases. Only the
  /// sideloaded APK does: Google Play doesn't allow it in the Play build.
  static const selfUpdate = bool.fromEnvironment('SELF_UPDATE');

  /// The latest release, where CI publishes convora.apk. The repo is public,
  /// so no token is needed.
  static final Uri latestReleaseUrl = Uri.parse(
    'https://api.github.com/repos/Mujtaba19938/'
    'convora-_ai-voice-recorder-and-note-taker/releases/latest',
  );

  /// The speech model for offline mode: Whisper Large v3 Turbo trained on
  /// for Urdu, packed as Q4_0. It's a file of its own release, which must
  /// not become the latest one (see tool/speech_model.md).
  static final Uri speechModelUrl = Uri.parse(
    'https://github.com/Mujtaba19938/'
    'convora-_ai-voice-recorder-and-note-taker/releases/download/'
    'speech-model-1/urdu-whisper-turbo-q4_0.bin',
  );
  static const speechModelSize = 473992235;
  static const speechModelSha256 =
      '41c3e0947e92439b7ac6d845d02aab45d5999f8906740af3f68f549516ed906d';

  static const supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://nrbuizsbenxauyujacmb.supabase.co',
  );
  static const supabaseKey = String.fromEnvironment(
    'SUPABASE_KEY',
    defaultValue: 'sb_publishable_oyUGNe4Vhlnxsg5gSOF-Cg_TjH3xkvh',
  );

  /// Web OAuth client of Firebase project convora-1f685 (from
  /// google-services.json); Google sign-in needs it for an ID token. Public.
  static const googleServerClientId =
      '635761779842-hqehunr8u4a98v0s5ackklaumenisiaq'
      '.apps.googleusercontent.com';

  /// RevenueCat's public Android SDK key (it starts `goog_`). Public by
  /// design, like the Supabase key; empty until the Play Store
  /// subscriptions are set up, and plans can't be bought until then.
  static const revenueCatKey = String.fromEnvironment('REVENUECAT_KEY');

  /// PostHog's project key, which can only send events. Public by design,
  /// like the Supabase key; without it the app never asks about usage data.
  static const postHogKey = String.fromEnvironment(
    'POSTHOG_KEY',
    defaultValue: 'phc_qAx8EJqthHNRmQZzfXa2XsjSHJPmAnfsG3UyB2Jw7kZZ',
  );

  /// Whether a backend has been configured for this build.
  static bool get hasBackend =>
      supabaseUrl.isNotEmpty && supabaseKey.isNotEmpty;

  /// Where the Privacy Policy, Terms of Use and account-deletion pages are
  /// published (GitHub Pages, from the `legal/` folder).
  static const legalBaseUrl =
      'https://mujtaba19938.github.io/convora-_ai-voice-recorder-and-note-taker';

  static final Uri privacyUrl = Uri.parse('$legalBaseUrl/privacy.html');
  static final Uri termsUrl = Uri.parse('$legalBaseUrl/terms.html');
  static final Uri deleteAccountUrl = Uri.parse(
    '$legalBaseUrl/delete-account.html',
  );
}
