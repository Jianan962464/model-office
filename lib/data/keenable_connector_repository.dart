import '../core/api/keenable_client.dart';
import '../core/storage/secure_credential_store.dart';

/// Keenable search key in secure storage (backup export carries it
/// under the same plaintext warning as API keys).
class KeenableConnectorRepository {
  KeenableConnectorRepository({SecureCredentialStore? credentials})
      : _credentials = credentials ?? SecureCredentialStore();

  final SecureCredentialStore _credentials;

  Future<String?> readKey() => _credentials.readKeenableKey();
  Future<void> saveKey(String key) => _credentials.saveKeenableKey(key.trim());
  Future<void> deleteKey() => _credentials.deleteKeenableKey();

  /// Search with the stored key; throws [KeenableFailure] with a plain
  /// reason (missing key, quota, network) instead of fabricating.
  Future<List<KeenableSearchResult>> search(String query,
      {int maxResults = 5}) async {
    final key = (await readKey())?.trim() ?? '';
    if (key.isEmpty) {
      throw const KeenableFailure('未配置 Keenable Key：到设置→连接器→Keenable 搜索填入后再试。');
    }
    return KeenableClient(apiKey: key).search(query, maxResults: maxResults);
  }
}
