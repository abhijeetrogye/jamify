/// Build-time configuration.
///
/// Values come from `--dart-define` (or `--dart-define-from-file`). Only the
/// publishable (anon) key may be used here. Never add the service-role key,
/// the YouTube key, or FCM credentials to the app (architecture.md section 12).
///
/// Example:
///   flutter run --dart-define-from-file=config/local.json
abstract final class Env {
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabasePublishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
  );

  /// Firebase client identifiers (public). Push stays off until all are set.
  static const firebaseApiKey = String.fromEnvironment('FIREBASE_API_KEY');
  static const firebaseAppId = String.fromEnvironment('FIREBASE_APP_ID');
  static const firebaseProjectId = String.fromEnvironment(
    'FIREBASE_PROJECT_ID',
  );
  static const firebaseSenderId = String.fromEnvironment('FIREBASE_SENDER_ID');

  /// OAuth "Web application" client id of the Google Cloud project (public). Google sign-in
  /// is hidden until it is set. The same id and its secret go into Supabase > Auth > Google.
  static const googleWebClientId = String.fromEnvironment(
    'GOOGLE_WEB_CLIENT_ID',
  );

  /// Agora App ID (public). The certificate is only on the `agora-token` function.
  static const agoraAppId = String.fromEnvironment('AGORA_APP_ID');

  static bool get isGoogleConfigured => googleWebClientId.isNotEmpty;

  static bool get isAgoraConfigured => agoraAppId.isNotEmpty;

  static bool get isSupabaseConfigured =>
      supabaseUrl.isNotEmpty && supabasePublishableKey.isNotEmpty;

  static bool get isFirebaseConfigured =>
      firebaseApiKey.isNotEmpty &&
      firebaseAppId.isNotEmpty &&
      firebaseProjectId.isNotEmpty &&
      firebaseSenderId.isNotEmpty;
}
