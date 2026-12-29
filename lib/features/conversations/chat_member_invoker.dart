import '../../core/api/openai_compatible_client.dart';
import '../../data/api_profile_repository.dart';
import '../../data/model_member_repository.dart';

class ChatInvocationFailure implements Exception {
  const ChatInvocationFailure(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Sends one chat turn to a member's model, resolving the member's API
/// profile, credential (member override first) and Base URL the same way
/// task execution does.
class ChatMemberInvoker {
  ChatMemberInvoker({
    ApiProfileRepository? profiles,
    OpenAICompatibleClient? client,
  })  : _profiles = profiles ?? ApiProfileRepository(),
        // Chat replies can legitimately take longer than the 25s default
        // used for connection tests.
        _client = client ??
            OpenAICompatibleClient(timeout: const Duration(seconds: 120));

  final ApiProfileRepository _profiles;
  final OpenAICompatibleClient _client;

  Future<String> call({
    required ModelMemberConfig member,
    required List<Map<String, Object?>> messages,
    void Function(String delta)? onDelta,
    void Function(String reason)? onFallback,
  }) async {
    final profileList = await _profiles.loadProfiles();
    ApiProfileConfig? profile;
    for (final item in profileList) {
      if (item.id == member.apiProfileId) {
        profile = item;
        break;
      }
    }
    if (profile == null) {
      throw const ChatInvocationFailure('成员关联的 API 配置不存在，请在成员管理中检查。');
    }

    final apiKey = member.hasApiKeyOverride
        ? await _profiles.readMemberApiKey(member.id)
        : await _profiles.readApiKey(profile.id);
    if (apiKey == null || apiKey.trim().isEmpty) {
      throw const ChatInvocationFailure('API Key 缺失，请检查成员独立凭证或共享 API 配置。');
    }

    final baseUrl = member.baseUrlOverride?.trim().isNotEmpty == true
        ? member.baseUrlOverride!.trim()
        : profile.baseUrl;

    try {
      if (onDelta != null) {
        try {
          return await _client.chatCompletionStream(
            baseUrl: baseUrl,
            apiKey: apiKey,
            modelId: member.modelId,
            messages: messages,
            onDelta: onDelta,
          );
        } on ApiRequestFailure catch (error) {
          onFallback?.call(error.message);
        }
      }
      return await _client.chatCompletion(
        baseUrl: baseUrl,
        apiKey: apiKey,
        modelId: member.modelId,
        messages: messages,
      );
    } on ApiRequestFailure catch (error) {
      throw ChatInvocationFailure(error.message);
    }
  }
}
