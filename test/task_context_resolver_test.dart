import 'package:flutter_test/flutter_test.dart';
import 'package:model_office/features/tasks/task_context_resolver.dart';

void main() {
  const items = [
    TaskContextItem(id: 'goal', kind: 'task_goal', content: '任务目标'),
    TaskContextItem(id: 'source', kind: 'shared_source', content: '共享资料'),
    TaskContextItem(id: 'claim', kind: 'peer_claim', content: '成员原始主张'),
    TaskContextItem(id: 'verified', kind: 'verified_output', content: '核查结果'),
    TaskContextItem(id: 'role', kind: 'role_output', content: '角色产出'),
  ];

  test('task-only role cannot see shared sources or member outputs', () {
    final visible =
        TaskContextResolver.resolve(scope: 'task_only', available: items);
    expect(visible.map((item) => item.id), ['goal']);
  });

  test('verified-output scope excludes unverified peer claims', () {
    final visible = TaskContextResolver.resolve(
        scope: 'task_and_verified_outputs', available: items);
    expect(visible.map((item) => item.id), ['goal', 'source', 'verified']);
  });

  test('unknown scope fails closed to task goal only', () {
    final visible =
        TaskContextResolver.resolve(scope: 'unknown_scope', available: items);
    expect(visible.map((item) => item.id), ['goal']);
  });
}
