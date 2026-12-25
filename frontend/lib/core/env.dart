/// Build-time configuration. Pass values with:
///   flutter run --dart-define-from-file=env.json
/// Only public values belong here. Firebase client config comes from
/// android/app/google-services.json. NEVER put service-account or LLM keys in the app.
class Env {
  static const apiBaseUrl = String.fromEnvironment('API_BASE_URL', defaultValue: 'http://127.0.0.1:8000');
  static const firestoreDatabaseId = String.fromEnvironment('FIRESTORE_DATABASE_ID', defaultValue: 'default');
}