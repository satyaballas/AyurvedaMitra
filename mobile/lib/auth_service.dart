import 'package:supabase_flutter/supabase_flutter.dart';

import 'config.dart';

/// Email + one-time-code sign-in through Supabase. Everything is a no-op when Supabase is not configured.
class AuthService {
  static Future<void> init() async {
    if (AppConfig.hasSupabase) {
      await Supabase.initialize(url: AppConfig.supabaseUrl, anonKey: AppConfig.supabaseAnonKey);
    }
  }

  static SupabaseClient? get client => AppConfig.hasSupabase ? Supabase.instance.client : null;

  static Session? get session => client?.auth.currentSession;
  static bool get signedIn => session != null;
  static String? get email => session?.user.email;
  static String? get userId => session?.user.id;

  /// Current access token for calling our backend (Supabase refreshes it automatically).
  static String? get accessToken => session?.accessToken;

  /// Where the link in the sign-in email sends the phone; must be listed in Supabase → Auth → URL Configuration.
  static const redirectUrl = 'com.ayurvedamitra.ayurvedamitra://login-callback';

  /// Emails a sign-in link (and a code, if the email template includes one).
  static Future<void> sendCode(String email) =>
      client!.auth.signInWithOtp(email: email.trim(), shouldCreateUser: true, emailRedirectTo: redirectUrl);

  /// Fires when the session changes, e.g. after the email link opens the app.
  static Stream<AuthState>? get changes => client?.auth.onAuthStateChange;

  static Future<void> verifyCode(String email, String code) =>
      client!.auth.verifyOTP(email: email.trim(), token: code.trim(), type: OtpType.email);

  static Future<void> signOut() async => client?.auth.signOut();
}
