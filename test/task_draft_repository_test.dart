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
      mode: '并行协作',
      role: '研究分析',
    );
    await TaskDraftRepository().saveDraft(draft);

    final restored = await TaskDraftRepository().loadDrafts();
    expect(restored, hasLength(1));
    expect(restored.single.title, '竞品研究');
    expect(restored.single.mode, '并行协作');
  });

  test('task draft deletion removes the selected draft', () async {
    final repository = TaskDraftRepository();
    const one = TaskDraftRecord(id: 'one', title: '一', goal: '目标一', mode: '并行协作', role: '研究分析');
    const two = TaskDraftRecord(id: 'two', title: '二', goal: '目标二', mode: '顺序执行', role: '事实核查');
    await repository.saveDraft(one);
    await repository.saveDraft(two);
    await repository.deleteDraft('one');

    final restored = await repository.loadDrafts();
    expect(restored.map((item) => item.id).toList(), ['two']);
  });
}
