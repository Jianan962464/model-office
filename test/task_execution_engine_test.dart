import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:model_office/data/conversation_repository.dart'
    show ChatAttachment;
import 'package:model_office/data/task_draft_repository.dart';
import 'package:model_office/features/tasks/task_context_resolver.dart';
import 'package:model_office/features/tasks/task_execution_engine.dart';

void main() {
  TaskRoleDefinition role({
    String scope = 'task_and_shared_sources',
    String name = '研究分析',
  }) =>
      TaskRoleDefinition(
        id: 'role_1',
        name: name,
        responsibilities: '分析证据并形成结论',
        contextScope: scope,
        outputFormat: '结论、证据、未知项',
        prohibitions: '不得编造数据',
        collaborationRules: '标记待核查假设',
      );

  TaskDraftRecord task({
    TaskExecutionMode mode = TaskExecutionMode.sequential,
    List<TaskRoleAssignment>? assignments,
  }) =>
      TaskDraftRecord(
        id: 'task_1',
        title: '市场研究',
        goal: '分析市场规模与竞争格局',
        mode: mode,
        role: '研究分析',
        assignments: assignments ??
            [
              TaskRoleAssignment(
                memberId: 'member_1',
                memberName: '研究员',
                roleId: 'role_1',
                roleSnapshot: role(),
              ),
            ],
      );

  final context = [
    const TaskContextItem(id: 'goal', kind: 'task_goal', content: '分析市场'),
    const TaskContextItem(
        id: 'source', kind: 'shared_source', content: '公开年报材料'),
    const TaskContextItem(
        id: 'claim', kind: 'peer_claim', content: '成员未经核查的主张'),
    const TaskContextItem(
        id: 'verified', kind: 'verified_output', content: '已核查数据'),
  ];

  test('execution injects the frozen role and only permitted context',
      () async {
    final engine = TaskExecutionEngine();
    String? capturedPrompt;
    final result = await engine.execute(
      task: task(),
      availableContext: context,
      cancellationToken: TaskExecutionCancellationToken(),
      invokeMember: (
          {required assignment,
          required prompt,
          attachments = const [],
          required cancellationToken,
          onDelta,
          onFallback}) async {
        capturedPrompt = prompt;
        return '研究结论';
      },
    );

    expect(result.status, TaskRunStatus.completed);
    expect(result.members.single.status, TaskMemberRunStatus.completed);
    expect(result.members.single.output, '研究结论');
    expect(capturedPrompt, contains('分析证据并形成结论'));
    expect(capturedPrompt, contains('公开年报材料'));
    expect(capturedPrompt, isNot(contains('成员未经核查的主张')));
    expect(capturedPrompt, isNot(contains('已核查数据')));
    expect(capturedPrompt, contains('不得编造数据'));
  });

  test('sequential execution waits for each member before starting the next',
      () async {
    final order = <String>[];
    final assignments = [
      TaskRoleAssignment(
          memberId: 'm1',
          memberName: '一号',
          roleId: 'role_1',
          roleSnapshot: role()),
      TaskRoleAssignment(
          memberId: 'm2',
          memberName: '二号',
          roleId: 'role_1',
          roleSnapshot: role(name: '事实核查')),
    ];
    final result = await TaskExecutionEngine().execute(
      task: task(assignments: assignments),
      availableContext: context,
      cancellationToken: TaskExecutionCancellationToken(),
      invokeMember: (
          {required assignment,
          required prompt,
          attachments = const [],
          required cancellationToken,
          onDelta,
          onFallback}) async {
        order.add('start-${assignment.memberId}');
        order.add('end-${assignment.memberId}');
        return assignment.memberName;
      },
    );

    expect(order, ['start-m1', 'end-m1', 'start-m2', 'end-m2']);
    expect(result.completedCount, 2);
    expect(result.status, TaskRunStatus.completed);
  });

  test('one failed member never makes the entire task look completed',
      () async {
    final assignments = [
      TaskRoleAssignment(
          memberId: 'm1',
          memberName: '成功成员',
          roleId: 'role_1',
          roleSnapshot: role()),
      TaskRoleAssignment(
          memberId: 'm2',
          memberName: '失败成员',
          roleId: 'role_1',
          roleSnapshot: role()),
    ];
    final result = await TaskExecutionEngine().execute(
      task: task(mode: TaskExecutionMode.parallel, assignments: assignments),
      availableContext: context,
      cancellationToken: TaskExecutionCancellationToken(),
      invokeMember: (
          {required assignment,
          required prompt,
          attachments = const [],
          required cancellationToken,
          onDelta,
          onFallback}) async {
        if (assignment.memberId == 'm2') {
          throw Exception('provider unavailable');
        }
        return '完成';
      },
    );

    expect(
        result.members
            .where((item) => item.status == TaskMemberRunStatus.completed),
        hasLength(1));
    expect(
        result.members
            .where((item) => item.status == TaskMemberRunStatus.failed),
        hasLength(1));
    expect(result.status, TaskRunStatus.partial);
    expect(result.status, isNot(TaskRunStatus.completed));
  });

  test('empty assignments produce a failed task, not a false success',
      () async {
    final result = await TaskExecutionEngine().execute(
      task: task(assignments: []),
      availableContext: context,
      cancellationToken: TaskExecutionCancellationToken(),
      invokeMember: (
              {required assignment,
              required prompt,
              attachments = const [],
              required cancellationToken,
              onDelta,
              onFallback}) async =>
          'unexpected',
    );

    expect(result.status, TaskRunStatus.failed);
    expect(result.members, isEmpty);
  });

  test('execution awaits durable progress listener before invoking a member',
      () async {
    final gate = Completer<void>();
    var invoked = false;
    final execution = TaskExecutionEngine().execute(
      task: task(),
      availableContext: context,
      cancellationToken: TaskExecutionCancellationToken(),
      invokeMember: (
          {required assignment,
          required prompt,
          attachments = const [],
          required cancellationToken,
          onDelta,
          onFallback}) async {
        invoked = true;
        return '完成';
      },
      onUpdate: (snapshot) async {
        if (snapshot.members.single.status == TaskMemberRunStatus.pending) {
          await gate.future;
        }
      },
    );

    await Future<void>.delayed(Duration.zero);
    expect(invoked, isFalse);
    gate.complete();
    final result = await execution;
    expect(invoked, isTrue);
    expect(result.status, TaskRunStatus.completed);
  });

  test('retry re-runs only failed members and keeps completed output',
      () async {
    final assignments = [
      TaskRoleAssignment(
          memberId: 'm1',
          memberName: '成功成员',
          roleId: 'role_1',
          roleSnapshot: role()),
      TaskRoleAssignment(
          memberId: 'm2',
          memberName: '失败成员',
          roleId: 'role_1',
          roleSnapshot: role()),
    ];
    final engine = TaskExecutionEngine();
    final first = await engine.execute(
      task: task(mode: TaskExecutionMode.parallel, assignments: assignments),
      availableContext: context,
      cancellationToken: TaskExecutionCancellationToken(),
      invokeMember: (
          {required assignment,
          required prompt,
          attachments = const [],
          required cancellationToken,
          onDelta,
          onFallback}) async {
        if (assignment.memberId == 'm2') throw Exception('down');
        return '原始产出';
      },
    );
    expect(first.status, TaskRunStatus.partial);

    final invoked = <String>[];
    final retried = await engine.retryMembers(
      task: task(mode: TaskExecutionMode.parallel, assignments: assignments),
      previous: first,
      availableContext: context,
      cancellationToken: TaskExecutionCancellationToken(),
      invokeMember: (
          {required assignment,
          required prompt,
          attachments = const [],
          required cancellationToken,
          onDelta,
          onFallback}) async {
        invoked.add(assignment.memberId);
        return '重试产出';
      },
    );
    expect(invoked, ['m2']);
    expect(retried.status, TaskRunStatus.completed);
    expect(retried.members[0].output, '原始产出');
    expect(retried.members[1].output, '重试产出');
    expect(retried.members[1].error, isNull);
    expect(retried.updatedAtMillis, greaterThan(0));
  });

  test('retry by member id runs only that member and can fail again', () async {
    final assignments = [
      TaskRoleAssignment(
          memberId: 'm1',
          memberName: '甲',
          roleId: 'role_1',
          roleSnapshot: role()),
      TaskRoleAssignment(
          memberId: 'm2',
          memberName: '乙',
          roleId: 'role_1',
          roleSnapshot: role()),
    ];
    final engine = TaskExecutionEngine();
    final first = await engine.execute(
      task: task(mode: TaskExecutionMode.parallel, assignments: assignments),
      availableContext: context,
      cancellationToken: TaskExecutionCancellationToken(),
      invokeMember: (
          {required assignment,
          required prompt,
          attachments = const [],
          required cancellationToken,
          onDelta,
          onFallback}) async {
        throw Exception('down-${assignment.memberId}');
      },
    );
    expect(first.failedCount, 2);

    final invoked = <String>[];
    final retried = await engine.retryMembers(
      task: task(mode: TaskExecutionMode.parallel, assignments: assignments),
      previous: first,
      memberId: 'm2',
      availableContext: context,
      cancellationToken: TaskExecutionCancellationToken(),
      invokeMember: (
          {required assignment,
          required prompt,
          attachments = const [],
          required cancellationToken,
          onDelta,
          onFallback}) async {
        invoked.add(assignment.memberId);
        throw Exception('still down');
      },
    );
    expect(invoked, ['m2']);
    expect(retried.members[0].error, contains('down-m1'));
    expect(retried.members[1].error, contains('still down'));
    expect(retried.status, TaskRunStatus.failed);
  });

  test('task attachments reach members on dispatch and retry', () async {
    const attachment = ChatAttachment(
        name: 'data.csv', mime: 'text/csv', isImage: false, textContent: 'a,b');
    final withAttachments = TaskDraftRecord(
      id: task().id,
      title: task().title,
      goal: task().goal,
      mode: task().mode,
      role: task().role,
      assignments: task().assignments,
      attachments: const [attachment],
    );
    // Persistence round-trip keeps attachments.
    final restored = TaskDraftRecord.fromJson(withAttachments.toJson());
    expect(restored.attachments.single.name, 'data.csv');

    final seen = <int>[];
    String? capturedPrompt;
    var failFirst = true;
    Future<String> invoker(
        {required assignment,
        required prompt,
        attachments = const [],
        required cancellationToken,
        onDelta,
        onFallback}) async {
      seen.add(attachments.length);
      capturedPrompt = prompt;
      if (failFirst) throw Exception('down');
      return 'ok';
    }

    final first = await TaskExecutionEngine().execute(
      task: withAttachments,
      availableContext: context,
      cancellationToken: TaskExecutionCancellationToken(),
      invokeMember: invoker,
    );
    expect(first.status, TaskRunStatus.failed);
    expect(capturedPrompt, contains('文件附件：data.csv'));
    failFirst = false;
    final retried = await TaskExecutionEngine().retryMembers(
      task: withAttachments,
      previous: first,
      availableContext: context,
      invokeMember: invoker,
      cancellationToken: TaskExecutionCancellationToken(),
    );
    expect(retried.status, TaskRunStatus.completed);
    expect(seen, [1, 1]);
  });
}
