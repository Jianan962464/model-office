import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class SecureCredentialStore {
  SecureCredentialStore({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  String _key(String profileId) => 'model_office.api_profile.$profileId';

  Future<void> saveApiKey(String profileId, String apiKey) async {
    await _storage.write(key: _key(profileId), value: apiKey);
  }

  Future<String?> readApiKey(String profileId) {
    return _storage.read(key: _key(profileId));
  }

  Future<void> deleteApiKey(String profileId) {
    return _storage.delete(key: _key(profileId));
  }
}
