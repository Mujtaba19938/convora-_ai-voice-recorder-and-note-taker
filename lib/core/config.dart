/// Backend settings, baked in at build time.
///
/// Defaults to the Convora project; point a build at another backend with
/// `--dart-define=SUPABASE_URL=...` and `--dart-define=SUPABASE_KEY=...`.
/// The key is the project's *publishable* key, which is designed to ship in
/// apps; the Groq and Anthropic keys live only on the server.
abstract final class AppConfig {
  /// Shown in Settings; keep in step with `version:` in pubspec.yaml.
  static const appVersion = '0.11.0';

  static const supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://nrbuizsbenxauyujacmb.supabase.co',
  );
  static const supabaseKey = String.fromEnvironment(
    'SUPABASE_KEY',
    defaultValue: 'sb_publishable_oyUGNe4Vhlnxsg5gSOF-Cg_TjH3xkvh',
  );

  /// Whether a backend has been configured for this build.
  /// Web OAuth client of Firebase project convora-1f685 (from
  /// google-services.json); Google sign-in needs it for an ID token. Public.
  static const googleServerClientId =
      '635761779842-hqehunr8u4a98v0s5ackklaumenisiaq'
      '.apps.googleusercontent.com';

  static bool get hasBackend =>
      supabaseUrl.isNotEmpty && supabaseKey.isNotEmpty;
}
