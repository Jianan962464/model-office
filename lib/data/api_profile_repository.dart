import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../core/storage/secure_credential_store.dart';

class ApiProfileConfig {
  const ApiProfileConfig({
    required this.id,
    required this.name,
    required this.vendor,
    required this.baseUrl,
    this.availableModels = const [],
    this.defaultModel,
  });

  final String id;
  final String name;
  final String vendor;
  final String baseUrl;
  final List<String> availableModels;
  final String? defaultModel;

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'vendor': vendor,
        'baseUrl': baseUrl,
        'availableModels': availableModels,
        'defaultModel': defaultModel,
      };

  factory ApiProfileConfig.fromJson(Map<String, dynamic> json) =>
      ApiProfileConfig(
        id: json['id'] as String,
        name: json['name'] as String,
        vendor: json['vendor'] as String,
        baseUrl: json['baseUrl'] as String,
        availableModels:
            (json['availableModels'] as List?)?.whereType<String>().toList() ??
                const [],
        defaultModel: json['defaultModel'] as String?,
      );
}

class ApiProfileRepository {
  ApiProfileRepository({SecureCredentialStore? credentials})
      : _credentials = credentials ?? SecureCredentialStore();

  static const _storageKey = 'model_office.api_profiles.v1';
  final SecureCredentialStore _credentials;

  Future<List<ApiProfileConfig>> loadProfiles() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_storageKey);
    if (raw == null || raw.isEmpty) return [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return [];
      return decoded
          .whereType<Map>()
          .map((item) =>
              ApiProfileConfig.fromJson(Map<String, dynamic>.from(item)))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveProfile(ApiProfileConfig profile, String apiKey) async {
    final prefs = await SharedPreferences.getInstance();
    final profiles = await loadProfiles();
    final updated = [
      ...profiles.where((item) => item.id != profile.id),
      profile
    ];
    if (apiKey.trim().isEmpty) {
      await _credentials.deleteApiKey(profile.id);
    } else {
      await _credentials.saveApiKey(profile.id, apiKey);
    }
    await prefs.setString(
        _storageKey, jsonEncode(updated.map((item) => item.toJson()).toList()));
  }

  Future<void> deleteProfile(String profileId) async {
    final prefs = await SharedPreferences.getInstance();
    final profiles = await loadProfiles();
    await prefs.setString(
      _storageKey,
      jsonEncode(profiles
          .where((item) => item.id != profileId)
          .map((item) => item.toJson())
          .toList()),
    );
    await _credentials.deleteApiKey(profileId);
  }

  Future<String?> readApiKey(String profileId) =>
      _credentials.readApiKey(profileId);

  Future<void> saveMemberApiKey(String memberId, String apiKey) =>
      _credentials.saveMemberApiKey(memberId, apiKey);
  Future<String?> readMemberApiKey(String memberId) =>
      _credentials.readMemberApiKey(memberId);
  Future<void> deleteMemberApiKey(String memberId) =>
      _credentials.deleteMemberApiKey(memberId);
}
