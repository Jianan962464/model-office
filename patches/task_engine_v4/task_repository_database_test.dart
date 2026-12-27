import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart' as sqflite;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:model_office/data/app_database.dart';
import 'package:model_office/data/task_repository.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    sqflite.databaseFactory = databaseFactoryFfi;
  });

  Future<String> createLegacyV1Database() async {
    final dir = await Directory.systemTemp.createTemp('model_office_migration_');
    final path = '\${dir.path}/legacy.db';
    final legacy = await sqflite.openDatabase(path, version: 1, onCreate: (db, _) async {
      await db.execute('CREATE TABLE members(id TEXT PRIMARY KEY)');
      await db.execute('''CREATE TABLE tasks(
        id TEXT PRIMARY KEY, title TEXT NOT NULL, prompt TEXT NOT NULL,
        status TEXT NOT NULL, created_at INTEGER NOT NULL, source_session_id TEXT
      )''');
      await db.insert('tasks', {'id':'legacy-task','title':'旧任务','prompt':'旧任务内容','status':'已完成','created_at':100});
    });
    await legacy.close();
    return path;
  }

  test('upgrades v1 to v4 while preserving legacy tasks', () async {
    final path = await createLegacyV1Database();
    final database = AppDatabase.forTesting(path);
    final db = await database.db;
    final oldTask = await db.query('tasks', where:'id=?', whereArgs:['legacy-task']);
    expect(oldTask, hasLength(1));
    expect(oldTask.single['schema_version'], 1);
    expect(oldTask.single['execution_mode'], 'parallel');
    final memberColumns = await db.rawQuery('PRAGMA table_info(members)');
    final memberColumnNames = memberColumns.map((row) => row['name']).toSet();
    expect(memberColumnNames, containsAll(['use_own_credentials','base_url_override','deleted_was_enabled']));
    final tables = await db.rawQuery("SELECT name FROM sqlite_master WHERE type='table'");
    final tableNames = tables.map((row) => row['name']).toSet();
    expect(tableNames, containsAll(['task_participants','role_snapshots','participant_runs','member_outputs','run_context_items','task_events','task_artifacts','task_summaries']));
    final foreignKeys = await db.rawQuery('PRAGMA foreign_keys');
    expect(foreignKeys.single.values.first, 1);
    await database.close();
    await Directory(path).parent.delete(recursive:true);
  });

  test('creates v4 task records and persists participant run lifecycle', () async {
    final dir = await Directory.systemTemp.createTemp('model_office_v4_');
    final database = AppDatabase.forTesting('\${dir.path}/fresh.db');
    final db = await database.db;
    await db.insert('members', {
      'id':'member-1','api_id':'api-1','name':'Research Model','model_id':'model-x',
      'temperature':0.2,'max_tokens':2048,'enabled':1,'deleted':0,'created_at':1,
    });
    final repository = TaskRepository(database);
    const draft = TaskParticipantDraft(
      memberId:'member-1', memberDisplayName:'Research Model',
      providerType:'openai-compatible', modelId:'model-x',
      roleName:'研究员', roleDuty:'独立研究并给出证据',
      contextScope:'仅使用本任务授权资料', outputFormat:'结论、证据、未知项',
      forbidden:'不得编造来源', collaborationRules:'保留独立判断',
      credentialRef:'api_key_api-1',
    );
    await repository.confirmTask(taskId:'task-v4',title:'验证任务',
      prompt:'验证 v4 数据写入',createdAt:200,participants:const [draft]);
    final task = (await db.query('tasks',where:'id=?',whereArgs:['task-v4'])).single;
    expect(task['schema_version'],4);
    expect(await repository.participants('task-v4'),hasLength(1));
    expect(await repository.runs('task-v4'),hasLength(1));
    expect((await repository.events('task-v4')).map((e)=>e['event_type']),
      ['task.confirmed','participant.queued']);
    final participantId = (await repository.participants('task-v4')).single['id'] as String;
    final runId = (await repository.runs('task-v4')).single['id'] as String;
    await repository.markRunStarted(taskId:'task-v4',participantId:participantId,runId:runId,startedAt:210);
    await repository.recordRunSuccess(taskId:'task-v4',participantId:participantId,
      runId:runId,content:'已验证输出',finishedAt:220,durationMs:10);
    expect(await repository.finishTask('task-v4',230),'已完成');
    expect((await db.query('member_outputs',where:'run_id=?',whereArgs:[runId])).single['content_text'],'已验证输出');
    expect((await repository.events('task-v4')).map((e)=>e['event_type']),
      ['task.confirmed','participant.queued','participant.started','participant.succeeded','task.completed']);
    await expectLater(repository.confirmTask(taskId:'should-rollback',title:'外键失败',
      prompt:'不存在的成员',createdAt:201,participants:const [
        TaskParticipantDraft(memberId:'missing-member',memberDisplayName:'Missing',
          providerType:'openai-compatible',modelId:'model-x',roleName:'研究员',
          roleDuty:'研究',contextScope:'授权资料',outputFormat:'证据',
          forbidden:'编造',collaborationRules:'独立'),
      ]),throwsA(isA<sqflite.DatabaseException>()));
    expect(await db.query('tasks',where:'id=?',whereArgs:['should-rollback']),isEmpty);
    await database.close();
    await dir.delete(recursive:true);
  });
}
