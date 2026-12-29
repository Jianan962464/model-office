import '../../core/api/openai_compatible_client.dart';
import '../../data/api_profile_repository.dart';
import '../../data/model_member_repository.dart';
import '../../data/conversation_repository.dart' show ChatAttachment;
import '../../data/task_draft_repository.dart';
import '../conversations/attachment_picker.dart' show attachmentContentParts;
import 'task_execution_engine.dart';

class TaskMemberInvocationFailure implements Exception {
  const TaskMemberInvocationFailure(this.message);
  final String message;

  @override
  String toString() => message;
}

class TaskMemberApiInvoker {
  TaskMemberApiInvoker({
    required this.profiles,
    required this.members,
    required this.client,
  });

  final ApiProfileRepository profiles;
  final ModelMemberRepository members;
  final OpenAICompatibleClient client;

  Future<String> call({
    required TaskRoleAssignment assignment,
    required String prompt,
    List<ChatAttachment> attachments = const [],
    required TaskExecutionCancellationToken cancellationToken,
    void Function(String delta)? onDelta,
    void Function(String reason)? onFallback,
  }) async {
    if (cancellationToken.isCancelled) {
      throw const TaskMemberInvocationFailure('任务已取消。');
    }

    final memberList = await members.loadMembers();
    ModelMemberConfig? member;
    for (final item in memberList) {
      if (item.id == assignment.memberId) {
        member = item;
        break;
      }
    }
    if (member == null) {
      throw const TaskMemberInvocationFailure('任务成员已不存在，请重新配置成员分配。');
    }

    final profileList = await profiles.loadProfiles();
    ApiProfileConfig? profile;
    for (final item in profileList) {
      if (item.id == member.apiProfileId) {
        profile = item;
        break;
      }
    }
    if (profile == null) {
      throw const TaskMemberInvocationFailure('成员关联的 API 配置不存在。');
    }

    final apiKey = member.hasApiKeyOverride
        ? await profiles.readMemberApiKey(member.id)
        : await profiles.readApiKey(profile.id);
    if (apiKey == null || apiKey.trim().isEmpty) {
      throw const TaskMemberInvocationFailure(
          'API Key 缺失，请检查成员独立凭证或共享 API 配置。');
    }

    final baseUrl = member.baseUrlOverride?.trim().isNotEmpty == true
        ? member.baseUrlOverride!.trim()
        : profile.baseUrl;
    if (cancellationToken.isCancelled) {
      throw const TaskMemberInvocationFailure('任务已取消。');
    }

    final messages = <Map<String, Object?>>[
      {'role': 'user', 'content': attachmentContentParts(prompt, attachments)},
    ];
    try {
      if (onDelta != null) {
        try {
          return await client.chatCompletionStream(
            baseUrl: baseUrl,
            apiKey: apiKey,
            modelId: member.modelId,
            messages: messages,
            onDelta: onDelta,
          );
        } on ApiRequestFailure catch (error) {
          if (cancellationToken.isCancelled) rethrow;
          onFallback?.call(error.message);
        }
      }
      return await client.chatCompletion(
        baseUrl: baseUrl,
        apiKey: apiKey,
        modelId: member.modelId,
        messages: messages,
      );
    } on ApiRequestFailure catch (error) {
      throw TaskMemberInvocationFailure(error.message);
    }
  }
}
