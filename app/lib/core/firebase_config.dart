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
}
