/// The NetCare PRO Firebase project (free Spark plan).
///
/// A Firebase web API key only names the project; it is not a secret. Access
/// to data is decided by the Firestore security rules in firebase/.
abstract final class FirebaseConfig {
  static const projectId = 'rar-netcare-pro';
  static const apiKey = 'AIzaSyA0cZvaNdEyPxrSIXpUnc9CAGxjkqOEIQg';

  /// The OAuth web client that Google sign-in issues ID tokens for.
  static const webClientId =
      '966168947299-tej9fa3vp0q4ok31v3ut4u1hfvj19f67.apps.googleusercontent.com';

  /// The "Desktop app" OAuth client for Google sign-in on Windows and Linux,
  /// given at build time with --dart-define. Without it the button is hidden.
  static const desktopClientId = String.fromEnvironment(
    'NETCARE_GOOGLE_DESKTOP_CLIENT_ID',
  );
  static const desktopClientSecret = String.fromEnvironment(
    'NETCARE_GOOGLE_DESKTOP_CLIENT_SECRET',
  );
}
