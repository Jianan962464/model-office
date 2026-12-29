import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:model_office/data/task_draft_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('task drafts persist and restore', () async {
    const draft = TaskDraftRecord(
      id: 'draft-1',
      title: '竞品研究',
      goal: '分析竞争格局与差异化机会。',
      mode: TaskExecutionMode.parallel,
      role: '研究分析',
    );
    await TaskDraftRepository().saveDraft(draft);

    final restored = await TaskDraftRepository().loadDrafts();
    expect(restored, hasLength(1));
    expect(restored.single.title, '竞品研究');
    expect(restored.single.mode, TaskExecutionMode.parallel);
  });

  test('task draft deletion removes the selected draft', () async {
    final repository = TaskDraftRepository();
    const one = TaskDraftRecord(
        id: 'one',
        title: '一',
        goal: '目标一',
        mode: TaskExecutionMode.parallel,
        role: '研究分析');
    const two = TaskDraftRecord(
        id: 'two',
        title: '二',
        goal: '目标二',
        mode: TaskExecutionMode.sequential,
        role: '事实核查');
    await repository.saveDraft(one);
    await repository.saveDraft(two);
    await repository.deleteDraft('one');

    final restored = await repository.loadDrafts();
    expect(restored.map((item) => item.id).toList(), ['two']);
  });

  test(
      'task role definitions and member assignments preserve versioned snapshots',
      () async {
    const role = TaskRoleDefinition(
      id: 'risk-review',
      name: '风险审查',
      responsibilities: '独立识别失败路径。',
      contextScope: 'task_and_verified_outputs',
      outputFormat: '风险清单',
      prohibitions: '不得替代最终决策。',
      collaborationRules: '指出与其他角色的冲突。',
      version: 3,
    );
    const assignment = TaskRoleAssignment(
      memberId: 'member-1',
      memberName: '审查员',
      roleId: 'risk-review',
      roleSnapshot: role,
    );
    const draft = TaskDraftRecord(
      id: 'task-role-snapshot',
      title: '风险评估',
      goal: '审查方案。',
      mode: TaskExecutionMode.parallel,
      role: '风险审查',
      roles: [role],
      assignments: [assignment],
    );
    await TaskDraftRepository().saveDraft(draft);

    final restored = (await TaskDraftRepository().loadDrafts()).single;
    expect(restored.roles.single.version, 3);
    expect(restored.assignments.single.memberId, 'member-1');
    expect(restored.assignments.single.roleSnapshot.prohibitions, '不得替代最终决策。');
    expect(restored.assignments.single.roleSnapshot.contextScope,
        'task_and_verified_outputs');
  });
}
