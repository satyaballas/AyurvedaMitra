/// Settings baked into the app at build time, so the app never shows server details.
///
/// Build with:  flutter build apk --release --dart-define-from-file=app_config.json
/// (app_config.json is git-ignored; see app_config.example.json).
class AppConfig {
  static const apiUrl = String.fromEnvironment('API_URL', defaultValue: 'https://ayurveda-mitra.vercel.app');
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

  /// Without Supabase settings the app runs fully on the phone: no sign-in, no online history.
  static bool get hasSupabase => supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;
}
