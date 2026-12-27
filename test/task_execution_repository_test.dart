import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:model_office/data/task_execution_repository.dart';
import 'package:model_office/data/task_draft_repository.dart';
import 'package:model_office/features/tasks/task_execution_engine.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('task execution status and original member outputs persist', () async {
    const role = TaskRoleDefinition(
      id: 'review',
      name: '风险审查',
      responsibilities: '识别风险',
      contextScope: 'task_only',
      outputFormat: '风险表',
      prohibitions: '不得编造',
      collaborationRules: '保留分歧',
    );
    const assignment = TaskRoleAssignment(
      memberId: 'member-1',
      memberName: '审查员',
      roleId: 'review',
      roleSnapshot: role,
    );
    final snapshot = TaskExecutionSnapshot(
      taskId: 'task-1',
      status: TaskRunStatus.partial,
      members: [
        const TaskMemberRunResult(
          assignment: assignment,
          status: TaskMemberRunStatus.completed,
          output: '原始成员结论',
        ),
        const TaskMemberRunResult(
          assignment: TaskRoleAssignment(
            memberId: 'member-2',
            memberName: '核查员',
            roleId: 'review',
            roleSnapshot: role,
          ),
          status: TaskMemberRunStatus.failed,
          error: '服务不可用',
        ),
      ],
    );

    final repository = TaskExecutionRepository();
    await repository.saveSnapshot(snapshot);
    final restored = await repository.loadSnapshot('task-1');

    expect(restored, isNotNull);
    expect(restored!.status, TaskRunStatus.partial);
    expect(restored.members, hasLength(2));
    expect(restored.members.first.output, '原始成员结论');
    expect(restored.members.last.error, '服务不可用');
    expect(restored.members.last.status, TaskMemberRunStatus.failed);
  });

  test('concurrent progress writes keep the latest snapshot', () async {
    const role = TaskRoleDefinition(
      id: 'review',
      name: '风险审查',
      responsibilities: '识别风险',
      contextScope: 'task_only',
      outputFormat: '风险表',
      prohibitions: '',
      collaborationRules: '',
    );
    const assignment = TaskRoleAssignment(
      memberId: 'member-1',
      memberName: '审查员',
      roleId: 'review',
      roleSnapshot: role,
    );
    TaskExecutionSnapshot snapshot(
            TaskRunStatus status, TaskMemberRunStatus memberStatus) =>
        TaskExecutionSnapshot(
          taskId: 'task-queue',
          status: status,
          members: [
            TaskMemberRunResult(
              assignment: assignment,
              status: memberStatus,
              output:
                  memberStatus == TaskMemberRunStatus.completed ? '最终结果' : null,
            ),
          ],
        );

    final repository = TaskExecutionRepository();
    await Future.wait([
      repository.saveSnapshot(
          snapshot(TaskRunStatus.running, TaskMemberRunStatus.running)),
      repository.saveSnapshot(
          snapshot(TaskRunStatus.completed, TaskMemberRunStatus.completed)),
    ]);

    final restored = await repository.loadSnapshot('task-queue');
    expect(restored?.status, TaskRunStatus.completed);
    expect(restored?.members.single.output, '最终结果');
  });
}
