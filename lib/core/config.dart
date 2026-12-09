/// Backend settings, baked in at build time.
///
/// Set with `--dart-define=SUPABASE_URL=...` and
/// `--dart-define=SUPABASE_KEY=...`.
/// The key is the project's *publishable* key, which is designed to ship in
/// apps; the Groq and Anthropic keys live only on the server.
abstract final class AppConfig {
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabaseKey = String.fromEnvironment('SUPABASE_KEY');

  /// Whether a backend has been configured for this build.
  static bool get hasBackend =>
      supabaseUrl.isNotEmpty && supabaseKey.isNotEmpty;
}
