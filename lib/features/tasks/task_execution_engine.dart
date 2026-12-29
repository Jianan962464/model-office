import 'dart:async';

import '../../data/conversation_repository.dart' show ChatAttachment;
import '../../data/task_draft_repository.dart';
import 'task_context_resolver.dart';

enum TaskMemberRunStatus { pending, running, completed, failed, cancelled }

enum TaskRunStatus { running, completed, partial, failed, cancelled }

class TaskExecutionCancellationToken {
  bool _cancelled = false;

  bool get isCancelled => _cancelled;

  void cancel() => _cancelled = true;
}

class TaskMemberRunResult {
  const TaskMemberRunResult({
    required this.assignment,
    required this.status,
    this.output,
    this.error,
  });

  final TaskRoleAssignment assignment;
  final TaskMemberRunStatus status;
  final String? output;
  final String? error;

  Map<String, Object?> toJson() => {
        'assignment': assignment.toJson(),
        'status': status.name,
        'output': output,
        'error': error,
      };

  factory TaskMemberRunResult.fromJson(Map<String, dynamic> json) =>
      TaskMemberRunResult(
        assignment: TaskRoleAssignment.fromJson(
          Map<String, dynamic>.from(json['assignment'] as Map),
        ),
        status: TaskMemberRunStatus.values.firstWhere(
          (value) => value.name == json['status'],
          orElse: () => TaskMemberRunStatus.failed,
        ),
        output: json['output'] as String?,
        error: json['error'] as String?,
      );

  TaskMemberRunResult copyWith({
    TaskMemberRunStatus? status,
    String? output,
    String? error,
  }) =>
      TaskMemberRunResult(
        assignment: assignment,
        status: status ?? this.status,
        output: output ?? this.output,
        error: error ?? this.error,
      );
}

class TaskExecutionSnapshot {
  const TaskExecutionSnapshot({
    required this.taskId,
    required this.status,
    required this.members,
    this.updatedAtMillis = 0,
  });

  final String taskId;
  final TaskRunStatus status;
  final List<TaskMemberRunResult> members;

  /// Last state transition time; 0 for snapshots saved before v2.2.0.
  final int updatedAtMillis;

  int get completedCount => members
      .where((item) => item.status == TaskMemberRunStatus.completed)
      .length;
  int get failedCount =>
      members.where((item) => item.status == TaskMemberRunStatus.failed).length;

  Map<String, Object?> toJson() => {
        'taskId': taskId,
        'status': status.name,
        'members': members.map((item) => item.toJson()).toList(),
        'updatedAtMillis': updatedAtMillis,
      };

  factory TaskExecutionSnapshot.fromJson(Map<String, dynamic> json) =>
      TaskExecutionSnapshot(
        taskId: json['taskId'] as String,
        status: TaskRunStatus.values.firstWhere(
          (value) => value.name == json['status'],
          orElse: () => TaskRunStatus.failed,
        ),
        members: (json['members'] as List<dynamic>? ?? const [])
            .whereType<Map>()
            .map((item) => TaskMemberRunResult.fromJson(
                  Map<String, dynamic>.from(item),
                ))
            .toList(growable: false),
        updatedAtMillis: json['updatedAtMillis'] as int? ?? 0,
      );
}

typedef TaskMemberInvoker = Future<String> Function({
  required TaskRoleAssignment assignment,
  required String prompt,
  List<ChatAttachment> attachments,
  required TaskExecutionCancellationToken cancellationToken,
  void Function(String delta)? onDelta,
  void Function(String reason)? onFallback,
});

typedef TaskExecutionListener = FutureOr<void> Function(
    TaskExecutionSnapshot snapshot);

class TaskExecutionEngine {
  Future<TaskExecutionSnapshot> execute({
    required TaskDraftRecord task,
    required List<TaskContextItem> availableContext,
    required TaskMemberInvoker invokeMember,
    required TaskExecutionCancellationToken cancellationToken,
    TaskExecutionListener? onUpdate,
  }) async {
    final assignments = task.assignments;
    final results = assignments
        .map((assignment) => TaskMemberRunResult(
              assignment: assignment,
              status: TaskMemberRunStatus.pending,
            ))
        .toList(growable: true);
    if (assignments.isEmpty) {
      return TaskExecutionSnapshot(
        taskId: task.id,
        status: TaskRunStatus.failed,
        members: const [],
        updatedAtMillis: DateTime.now().millisecondsSinceEpoch,
      );
    }
    return _run(
      task: task,
      results: results,
      indices: List.generate(assignments.length, (i) => i),
      availableContext: availableContext,
      invokeMember: invokeMember,
      cancellationToken: cancellationToken,
      onUpdate: onUpdate,
    );
  }

  /// Re-runs only the failed members of a previous snapshot (or the one
  /// member named by [memberId] when given). Completed members keep their
  /// original output untouched; retried members start from a clean
  /// pending state so a stale error never survives a success.
  Future<TaskExecutionSnapshot> retryMembers({
    required TaskDraftRecord task,
    required TaskExecutionSnapshot previous,
    String? memberId,
    required List<TaskContextItem> availableContext,
    required TaskMemberInvoker invokeMember,
    required TaskExecutionCancellationToken cancellationToken,
    TaskExecutionListener? onUpdate,
  }) async {
    final results = List<TaskMemberRunResult>.of(previous.members);
    final indices = <int>[];
    for (var i = 0; i < results.length; i++) {
      final member = results[i];
      final wanted = memberId != null
          ? member.assignment.memberId == memberId
          : member.status == TaskMemberRunStatus.failed;
      if (wanted && member.status != TaskMemberRunStatus.completed) {
        results[i] = TaskMemberRunResult(
            assignment: member.assignment, status: TaskMemberRunStatus.pending);
        indices.add(i);
      }
    }
    if (indices.isEmpty) return previous;
    return _run(
      task: task,
      results: results,
      indices: indices,
      availableContext: availableContext,
      invokeMember: invokeMember,
      cancellationToken: cancellationToken,
      onUpdate: onUpdate,
    );
  }

  Future<TaskExecutionSnapshot> _run({
    required TaskDraftRecord task,
    required List<TaskMemberRunResult> results,
    required List<int> indices,
    required List<TaskContextItem> availableContext,
    required TaskMemberInvoker invokeMember,
    required TaskExecutionCancellationToken cancellationToken,
    TaskExecutionListener? onUpdate,
  }) async {
    final assignments = results.map((r) => r.assignment).toList();

    TaskExecutionSnapshot snapshot() => TaskExecutionSnapshot(
          taskId: task.id,
          status: _overallStatus(results, cancellationToken.isCancelled),
          members: List.unmodifiable(results),
          updatedAtMillis: DateTime.now().millisecondsSinceEpoch,
        );

    Future<void> publish() async {
      await onUpdate?.call(snapshot());
    }

    Future<void> runAt(int index) async {
      final assignment = assignments[index];
      if (cancellationToken.isCancelled) {
        results[index] =
            results[index].copyWith(status: TaskMemberRunStatus.cancelled);
        await publish();
        return;
      }

      results[index] =
          results[index].copyWith(status: TaskMemberRunStatus.running);
      await publish();

      try {
        final role = assignment.roleSnapshot;
        final context = TaskContextResolver.resolve(
          scope: role.contextScope,
          available: availableContext,
        );
        final prompt = _composePrompt(
            task: task, assignment: assignment, context: context);
        final streamed = StringBuffer();
        final output = await invokeMember(
          assignment: assignment,
          prompt: prompt,
          attachments: task.attachments,
          cancellationToken: cancellationToken,
          onDelta: (delta) {
            streamed.write(delta);
            results[index] =
                results[index].copyWith(output: streamed.toString());
            publish();
          },
          onFallback: (reason) {
            results[index] =
                results[index].copyWith(output: '（流式不可用：$reason 已切换非流式等待…）');
            publish();
          },
        );
        if (cancellationToken.isCancelled) {
          results[index] =
              results[index].copyWith(status: TaskMemberRunStatus.cancelled);
        } else if (output.trim().isEmpty) {
          results[index] = results[index].copyWith(
            status: TaskMemberRunStatus.failed,
            error: '模型返回了空内容。',
          );
        } else {
          results[index] = results[index].copyWith(
            status: TaskMemberRunStatus.completed,
            output: output.trim(),
          );
        }
      } catch (error) {
        results[index] = results[index].copyWith(
          status: cancellationToken.isCancelled
              ? TaskMemberRunStatus.cancelled
              : TaskMemberRunStatus.failed,
          error: cancellationToken.isCancelled ? null : _safeError(error),
        );
      }
      await publish();
    }

    await publish();

    if (task.mode == TaskExecutionMode.sequential) {
      for (final index in indices) {
        await runAt(index);
      }
    } else {
      await Future.wait(indices.map(runAt));
    }

    return snapshot();
  }

  TaskRunStatus _overallStatus(
    List<TaskMemberRunResult> results,
    bool cancelled,
  ) {
    if (cancelled) return TaskRunStatus.cancelled;
    if (results.isEmpty) return TaskRunStatus.failed;
    final completed = results
        .where((item) => item.status == TaskMemberRunStatus.completed)
        .length;
    final failed = results
        .where((item) => item.status == TaskMemberRunStatus.failed)
        .length;
    if (completed == results.length) return TaskRunStatus.completed;
    if (completed > 0) return TaskRunStatus.partial;
    if (failed > 0) return TaskRunStatus.failed;
    return TaskRunStatus.running;
  }

  String _composePrompt({
    required TaskDraftRecord task,
    required TaskRoleAssignment assignment,
    required List<TaskContextItem> context,
  }) {
    final role = assignment.roleSnapshot;
    final contextText = context.map((item) {
      final label = switch (item.kind) {
        'task_goal' => '任务目标',
        'shared_source' => '共享资料',
        'peer_claim' => '成员主张',
        'verified_output' => '已核查产出',
        'role_output' => '角色产出',
        _ => '上下文',
      };
      return '【$label】\n${item.content}';
    }).join('\n\n');

    return '''
你正在执行一个多模型协作任务。你只承担本任务分配给你的职责，不得替代其他成员或最终决策者。

【任务名称】
${task.title}

【任务目标与要求】
${task.goal}
${task.attachments.isEmpty ? '' : '\n【任务附件】\n${task.attachments.map((a) => a.isImage ? '图片附件：${a.name}（随消息以图片形式附上）' : '文件附件：${a.name}（内容随消息附上）').join('\n')}\n'}

【本次任务角色】
${role.name}

【角色职责】
${role.responsibilities}

【上下文权限】
${TaskContextResolver.scopes[role.contextScope] ?? '仅任务目标'}

【产出格式】
${role.outputFormat}

【禁止事项】
${role.prohibitions.isEmpty ? '无额外禁止事项' : role.prohibitions}

【协作规则】
${role.collaborationRules.isEmpty ? '如发现信息不足或与其他结论冲突，应明确指出。' : role.collaborationRules}

【允许使用的上下文】
${contextText.isEmpty ? '除任务目标外，没有其他可用上下文。' : contextText}

严格遵守上述职责和上下文范围。区分事实、推断与未知项，不得编造来源或数据。
'''
        .trim();
  }

  String _safeError(Object error) {
    final message = error.toString().trim();
    if (message.isEmpty) return '成员执行失败，未提供错误详情。';
    return message.length > 500 ? '${message.substring(0, 500)}…' : message;
  }
}
