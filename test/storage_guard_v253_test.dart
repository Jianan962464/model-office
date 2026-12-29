import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:model_office/data/conversation_repository.dart';
import 'package:model_office/data/storage_guard.dart';
import 'package:model_office/data/task_draft_repository.dart';
import 'package:model_office/data/task_execution_repository.dart';
import 'package:model_office/features/tasks/task_execution_engine.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('corrupt conversations throw, keep raw backup, never overwrite',
      () async {
    SharedPreferences.setMockInitialValues(
        {'model_office.conversations.v1': '{broken json'});
    final repo = ConversationRepository();
    await expectLater(
        repo.loadConversations(), throwsA(isA<CorruptStorageException>()));
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('model_office.conversations.v1'), '{broken json');
    expect(prefs.getString('model_office.conversations.v1.corrupt_backup'),
        '{broken json');
    // A write path must refuse too, not write an empty list back.
    await expectLater(repo.createGroup(title: 'x', memberIds: ['a', 'b']),
        throwsA(isA<CorruptStorageException>()));
    expect(prefs.getString('model_office.conversations.v1'), '{broken json');
  });

  test('corrupt task drafts and executions throw with backup', () async {
    SharedPreferences.setMockInitialValues({
      'model_office.task_drafts.v1': 'not json',
      'model_office.task_executions.v1': '[1,2]',
    });
    await expectLater(TaskDraftRepository().loadDrafts(),
        throwsA(isA<CorruptStorageException>()));
    await expectLater(TaskExecutionRepository().loadAllSnapshots(),
        throwsA(isA<CorruptStorageException>()));
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('model_office.task_drafts.v1'), 'not json');
    expect(prefs.getString('model_office.task_executions.v1'), '[1,2]');
  });

  test('stale snapshot never overwrites newer; delete is queued', () async {
    SharedPreferences.setMockInitialValues({});
    final repo = TaskExecutionRepository();
    TaskExecutionSnapshot snap(int millis, String title) =>
        TaskExecutionSnapshot(
          taskId: 't1',
          status: TaskRunStatus.completed,
          members: const [],
          updatedAtMillis: millis,
        );
    await repo.saveSnapshot(snap(2000, 'new'));
    await repo.saveSnapshot(snap(1000, 'old'));
    expect((await repo.loadSnapshot('t1'))!.updatedAtMillis, 2000);
    // Parallel saves serialize; the newest timestamp wins regardless
    // of completion order.
    await Future.wait([
      repo.saveSnapshot(snap(3000, 'a')),
      repo.saveSnapshot(snap(2500, 'b'))
    ]);
    expect((await repo.loadSnapshot('t1'))!.updatedAtMillis, 3000);
    await Future.wait(
        [repo.deleteSnapshot('t1'), repo.saveSnapshot(snap(4000, 'c'))]);
    expect((await repo.loadSnapshot('t1'))!.updatedAtMillis, 4000);
  });

  test('ChatMessage.copyWith keeps search sources and context', () {
    const message = ChatMessage(
      id: 'm1',
      senderId: 'a',
      senderName: '甲',
      content: '已联网搜索',
      createdAtMillis: 1,
      searchSources: ['标题\nhttps://example.com'],
      searchContext: '片段',
    );
    final renamed = message.copyWith(senderName: '乙');
    expect(renamed.searchSources, message.searchSources);
    expect(renamed.searchContext, '片段');
  });

  test('task mode enum reads legacy Chinese, writes enum name', () {
    final legacy = TaskDraftRecord.fromJson({
      'id': 'd1',
      'title': 't',
      'goal': 'g',
      'mode': '顺序执行',
      'role': '研究分析',
    });
    expect(legacy.mode, TaskExecutionMode.sequential);
    expect(legacy.toJson()['mode'], 'sequential');
    final roundTrip = TaskDraftRecord.fromJson(
        jsonDecode(jsonEncode(legacy.toJson())) as Map<String, dynamic>);
    expect(roundTrip.mode, TaskExecutionMode.sequential);
    expect(TaskExecutionMode.fromStored('并行协作'), TaskExecutionMode.parallel);
    expect(TaskExecutionMode.fromStored(null), TaskExecutionMode.parallel);
  });
}
