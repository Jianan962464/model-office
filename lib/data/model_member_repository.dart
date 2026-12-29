import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class ModelMemberConfig {
  const ModelMemberConfig({
    required this.id,
    required this.name,
    required this.modelId,
    required this.apiProfileId,
    required this.apiProfileName,
    this.baseUrlOverride,
    this.hasApiKeyOverride = false,
    this.roleDefinition = '',
    this.enabled = true,
  });

  final String id;
  final String name;
  final String modelId;
  final String apiProfileId;
  final String apiProfileName;
  final String? baseUrlOverride;
  final bool hasApiKeyOverride;

  /// Default role definition (one-paragraph persona/duties), sent as
  /// system prompt in single chat; group/task assignments override it.
  final String roleDefinition;
  final bool enabled;

  /// Single-chat identity: custom name when set, otherwise the model
  /// itself. Group role names live on the conversation, not here.
  ModelMemberConfig copyWith({bool? enabled, String? name}) =>
      ModelMemberConfig(
        id: id,
        name: name ?? this.name,
        modelId: modelId,
        apiProfileId: apiProfileId,
        apiProfileName: apiProfileName,
        baseUrlOverride: baseUrlOverride,
        hasApiKeyOverride: hasApiKeyOverride,
        roleDefinition: roleDefinition,
        enabled: enabled ?? this.enabled,
      );

  String get displayName => name.trim().isEmpty ? modelId : name.trim();

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'modelId': modelId,
        'apiProfileId': apiProfileId,
        'apiProfileName': apiProfileName,
        'baseUrlOverride': baseUrlOverride,
        'hasApiKeyOverride': hasApiKeyOverride,
        if (roleDefinition.trim().isNotEmpty) 'roleDefinition': roleDefinition,
        'enabled': enabled,
      };

  factory ModelMemberConfig.fromJson(Map<String, dynamic> json) =>
      ModelMemberConfig(
        id: json['id'] as String,
        name: json['name'] as String? ?? '',
        modelId: json['modelId'] as String,
        apiProfileId: json['apiProfileId'] as String,
        apiProfileName: json['apiProfileName'] as String,
        baseUrlOverride: json['baseUrlOverride'] as String?,
        hasApiKeyOverride: json['hasApiKeyOverride'] as bool? ?? false,
        roleDefinition: json['roleDefinition'] as String? ?? '',
        enabled: json['enabled'] as bool? ?? true,
      );
}

class ModelMemberRepository {
  static const _storageKey = 'model_office.model_members.v1';

  Future<List<ModelMemberConfig>> loadMembers() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_storageKey);
    if (raw == null || raw.isEmpty) return [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return [];
      return decoded
          .whereType<Map>()
          .map((item) =>
              ModelMemberConfig.fromJson(Map<String, dynamic>.from(item)))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveMember(ModelMemberConfig member) async {
    final prefs = await SharedPreferences.getInstance();
    final members = await loadMembers();
    final updated = [...members.where((item) => item.id != member.id), member];
    await prefs.setString(
        _storageKey, jsonEncode(updated.map((item) => item.toJson()).toList()));
  }

  Future<void> deleteMember(String memberId) async {
    final prefs = await SharedPreferences.getInstance();
    final members = await loadMembers();
    await prefs.setString(
      _storageKey,
      jsonEncode(members
          .where((item) => item.id != memberId)
          .map((item) => item.toJson())
          .toList()),
    );
  }
}
