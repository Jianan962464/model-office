import 'dart:convert';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';
import '../../lib/data/app_database.dart';

class TaskParticipantDraft {
  const TaskParticipantDraft({
    required this.memberId,
    required this.memberDisplayName,
    required this.providerType,
    required this.modelId,
    required this.roleName,
    required this.roleDuty,
    required this.contextScope,
    required this.outputFormat,
    required this.forbidden,
    required this.collaborationRules,
    this.memberConfigVersion = '1',
    this.credentialRef,
    this.modelParameters = const <String, Object?>{},
    this.sourceRoleId,
    this.sourceRoleVersion = 1,
    this.executionOrder = 0,
    this.required = true,
    this.summarizer = false,
  });

  final String memberId, memberDisplayName, providerType, modelId;
  final String roleName, roleDuty, contextScope, outputFormat, forbidden, collaborationRules;
  final String memberConfigVersion;
  final String? credentialRef, sourceRoleId;
  final Map<String, Object?> modelParameters;
  final int sourceRoleVersion, executionOrder;
  final bool required, summarizer;

  void validate() {
    if (memberId.trim().isEmpty || memberDisplayName.trim().isEmpty ||
        providerType.trim().isEmpty || modelId.trim().isEmpty) {
      throw ArgumentError('参与成员身份、供应商和模型 ID 不能为空');
    }
    if (roleName.trim().isEmpty || roleDuty.trim().isEmpty ||
        contextScope.trim().isEmpty || outputFormat.trim().isEmpty ||
        forbidden.trim().isEmpty || collaborationRules.trim().isEmpty) {
      throw ArgumentError('任务角色必须完整定义职责、上下文范围、产出格式、禁止事项和协作规则');
    }
    if (credentialRef != null && credentialRef!.trim().isEmpty) {
      throw ArgumentError('credentialRef 为空时应传 null；不得传入空字符串');
    }
  }
}

class TaskRepository {
  TaskRepository(this.database);
  final AppDatabase database;
  static const _uuid = Uuid();

  Future<void> confirmTask({
    required String taskId,
    required String title,
    required String prompt,
    required int createdAt,
    required List<TaskParticipantDraft> participants,
    String? sourceSessionId,
    String executionMode = 'parallel',
  }) async {
    if (taskId.trim().isEmpty || title.trim().isEmpty || prompt.trim().isEmpty) {
      throw ArgumentError('任务 ID、名称和目标不能为空');
    }
    if (participants.isEmpty) throw ArgumentError('至少选择一个任务参与成员');
    final memberIds = participants.map((p) => p.memberId).toSet();
    if (memberIds.length != participants.length) throw ArgumentError('同一成员在同一任务中只能分配一次');
    if (!const {'parallel', 'sequential', 'dependency_graph'}.contains(executionMode)) {
      throw ArgumentError('不支持的任务执行模式');
    }
    for (final participant in participants) {
      participant.validate();
    }

    await database.transaction((tx) async {
      await tx.insert('tasks', {
        'id': taskId,
        'title': title.trim(),
        'prompt': prompt.trim(),
        'status': '等待中',
        'created_at': createdAt,
        'source_session_id': sourceSessionId,
        'schema_version': 2,
        'execution_mode': executionMode,
        'updated_at': createdAt,
        'confirmed_at': createdAt,
      });

      var sequence = 1;
      await _event(tx, taskId, sequence++, 'task.confirmed', createdAt,
          {'participant_count': participants.length, 'execution_mode': executionMode});

      for (var index = 0; index < participants.length; index++) {
        final draft = participants[index];
        final participantId = _uuid.v4();
        final roleSnapshotId = _uuid.v4();
        final runId = _uuid.v4();
        await tx.insert('task_participants', {
          'id': participantId,
          'task_id': taskId,
          'member_id': draft.memberId,
          'member_display_snapshot': draft.memberDisplayName,
          'provider_type_snapshot': draft.providerType,
          'model_id_snapshot': draft.modelId,
          'member_config_version': draft.memberConfigVersion,
          'credential_ref': draft.credentialRef,
          'model_parameters_json': jsonEncode(draft.modelParameters),
          'role_snapshot_id': roleSnapshotId,
          'execution_order': draft.executionOrder == 0 ? index : draft.executionOrder,
          'dependency_ids_json': '[]',
          'is_required': draft.required ? 1 : 0,
          'is_summarizer': draft.summarizer ? 1 : 0,
          'status': 'queued',
          'created_at': createdAt,
        });
        await tx.insert('role_snapshots', {
          'id': roleSnapshotId,
          'task_id': taskId,
          'participant_id': participantId,
          'source_role_id': draft.sourceRoleId,
          'source_role_version': draft.sourceRoleVersion,
          'name': draft.roleName.trim(),
          'duty': draft.roleDuty.trim(),
          'context_scope': draft.contextScope.trim(),
          'output_format': draft.outputFormat.trim(),
          'forbidden': draft.forbidden.trim(),
          'collaboration_rules': draft.collaborationRules.trim(),
          'snapshot_hash': null,
          'created_at': createdAt,
        });
        await tx.insert('participant_runs', {
          'id': runId,
          'task_id': taskId,
          'participant_id': participantId,
          'attempt_no': 1,
          'status': 'queued',
          'prompt_template_version': null,
          'prompt_hash': null,
          'input_snapshot_ref': null,
          'provider_request_id': null,
          'started_at': null,
          'finished_at': null,
          'duration_ms': null,
          'error_code': null,
          'error_message_safe': null,
          'retryable': 0,
          'created_at': createdAt,
        });
        await _event(tx, taskId, sequence++, 'participant.queued', createdAt,
            {'participant_id': participantId, 'run_id': runId, 'role_snapshot_id': roleSnapshotId});
      }
    });
  }

  Future<void> _event(Transaction tx, String taskId, int sequence,
      String type, int occurredAt, Map<String, Object?> payload) async {
    await tx.insert('task_events', {
      'id': _uuid.v4(),
      'task_id': taskId,
      'sequence': sequence,
      'event_type': type,
      'actor_type': 'user',
      'actor_id': null,
      'payload_safe_json': jsonEncode(payload),
      'occurred_at': occurredAt,
      'schema_version': 1,
    });
  }

  Future<List<Map<String, Object?>>> participants(String taskId) =>
      database.all('task_participants', where: 'task_id=?', args: [taskId], order: 'execution_order ASC');

  Future<List<Map<String, Object?>>> runs(String taskId) =>
      database.all('participant_runs', where: 'task_id=?', args: [taskId], order: 'created_at ASC');

  Future<List<Map<String, Object?>>> events(String taskId) =>
      database.all('task_events', where: 'task_id=?', args: [taskId], order: 'sequence ASC');
}
