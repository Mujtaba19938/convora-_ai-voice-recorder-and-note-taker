/// Backend settings, baked in at build time.
///
/// Defaults to the Convora project; point a build at another backend with
/// `--dart-define=SUPABASE_URL=...` and `--dart-define=SUPABASE_KEY=...`.
/// The key is the project's *publishable* key, which is designed to ship in
/// apps; the Groq and Anthropic keys live only on the server.
abstract final class AppConfig {
  /// Shown in Settings; keep in step with `version:` in pubspec.yaml.
  static const appVersion = '0.5.0';

  static const supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://nrbuizsbenxauyujacmb.supabase.co',
  );
  static const supabaseKey = String.fromEnvironment(
    'SUPABASE_KEY',
    defaultValue: 'sb_publishable_oyUGNe4Vhlnxsg5gSOF-Cg_TjH3xkvh',
  );

  /// Whether a backend has been configured for this build.
  static bool get hasBackend =>
      supabaseUrl.isNotEmpty && supabaseKey.isNotEmpty;
}
