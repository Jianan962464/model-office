import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class SecureCredentialStore {
  SecureCredentialStore({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  String _profileKey(String profileId) => 'model_office.api_profile.$profileId';
  String _memberKey(String memberId) => 'model_office.member.$memberId';

  Future<void> saveApiKey(String profileId, String apiKey) async {
    await _storage.write(key: _profileKey(profileId), value: apiKey);
  }

  Future<String?> readApiKey(String profileId) {
    return _storage.read(key: _profileKey(profileId));
  }

  Future<void> deleteApiKey(String profileId) {
    return _storage.delete(key: _profileKey(profileId));
  }

  Future<void> saveMemberApiKey(String memberId, String apiKey) {
    return _storage.write(key: _memberKey(memberId), value: apiKey);
  }

  Future<String?> readMemberApiKey(String memberId) {
    return _storage.read(key: _memberKey(memberId));
  }

  Future<void> deleteMemberApiKey(String memberId) {
    return _storage.delete(key: _memberKey(memberId));
  }

  static const _githubTokenKey = 'model_office.github_token';

  /// Read-only GitHub connector token, same secure store as API keys
  /// (backup export carries it under the same plaintext warning).
  Future<void> saveGitHubToken(String token) =>
      _storage.write(key: _githubTokenKey, value: token);

  Future<String?> readGitHubToken() => _storage.read(key: _githubTokenKey);

  Future<void> deleteGitHubToken() => _storage.delete(key: _githubTokenKey);

  static const _keenableKeyKey = 'model_office.keenable_key';

  /// Keenable search connector key, same secure store as API keys
  /// (backup export carries it under the same plaintext warning).
  Future<void> saveKeenableKey(String key) =>
      _storage.write(key: _keenableKeyKey, value: key);

  Future<String?> readKeenableKey() => _storage.read(key: _keenableKeyKey);

  Future<void> deleteKeenableKey() => _storage.delete(key: _keenableKeyKey);

  /// Backup export: every stored credential by its raw storage key.
  Future<Map<String, String>> readAllCredentials() => _storage.readAll();

  /// Backup import: write one credential by its raw storage key.
  Future<void> writeCredential(String key, String value) =>
      _storage.write(key: key, value: value);

  /// Backup import: clear all credentials before restoring the backup's.
  Future<void> deleteAllCredentials() => _storage.deleteAll();
}
