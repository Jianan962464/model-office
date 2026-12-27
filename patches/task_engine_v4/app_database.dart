import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

class AppDatabase {
  AppDatabase._({this.databasePath});
  AppDatabase.forTesting(String path) : this._(databasePath: path);
  static final AppDatabase instance = AppDatabase._();
  final String? databasePath;
  Database? _db;

  Future<Database> get db async {
    if (_db != null) return _db!;
    final path = databasePath ?? p.join(await getDatabasesPath(), 'model_office_v1.db');
    _db = await openDatabase(
      path,
      version: 4,
      onConfigure: (d) async => d.execute('PRAGMA foreign_keys = ON'),
      onUpgrade: (d, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await d.execute('ALTER TABLE members ADD COLUMN use_own_credentials INTEGER NOT NULL DEFAULT 0');
          await d.execute('ALTER TABLE members ADD COLUMN base_url_override TEXT');
        }
        if (oldVersion < 3) {
          await d.execute('ALTER TABLE members ADD COLUMN deleted_was_enabled INTEGER NOT NULL DEFAULT 1');
        }
        if (oldVersion < 4) {
          await d.execute("ALTER TABLE tasks ADD COLUMN schema_version INTEGER NOT NULL DEFAULT 1");
          await d.execute("ALTER TABLE tasks ADD COLUMN execution_mode TEXT NOT NULL DEFAULT 'parallel'");
          await d.execute('ALTER TABLE tasks ADD COLUMN updated_at INTEGER');
          await d.execute('ALTER TABLE tasks ADD COLUMN confirmed_at INTEGER');
          await d.execute('ALTER TABLE tasks ADD COLUMN finished_at INTEGER');
          await _createTaskDomainV4(d);
        }
      },
      onCreate: (d, _) async {
        await d.execute('''CREATE TABLE api_profiles(id TEXT PRIMARY KEY,name TEXT NOT NULL,base_url TEXT NOT NULL,provider TEXT NOT NULL,created_at INTEGER NOT NULL)''');
        await d.execute('''CREATE TABLE members(id TEXT PRIMARY KEY,api_id TEXT NOT NULL,name TEXT NOT NULL,model_id TEXT NOT NULL,temperature REAL NOT NULL,max_tokens INTEGER NOT NULL,enabled INTEGER NOT NULL,deleted INTEGER NOT NULL,created_at INTEGER NOT NULL,use_own_credentials INTEGER NOT NULL DEFAULT 0,base_url_override TEXT,deleted_was_enabled INTEGER NOT NULL DEFAULT 1)''');
        await d.execute('''CREATE TABLE chats(id TEXT PRIMARY KEY,title TEXT NOT NULL,kind TEXT NOT NULL,member_id TEXT,group_id TEXT,archived INTEGER NOT NULL,updated_at INTEGER NOT NULL)''');
        await d.execute('''CREATE TABLE messages(id TEXT PRIMARY KEY,session_id TEXT NOT NULL,role TEXT NOT NULL,content TEXT NOT NULL,created_at INTEGER NOT NULL,member_id TEXT,member_name TEXT,reply_to_id TEXT,thread_count INTEGER NOT NULL DEFAULT 0)''');
        await d.execute('''CREATE INDEX messages_session_idx ON messages(session_id,created_at)''');
        await d.execute('''CREATE TABLE groups_data(id TEXT PRIMARY KEY,title TEXT NOT NULL,host_member_id TEXT,work_rules TEXT NOT NULL,created_at INTEGER NOT NULL)''');
        await d.execute('''CREATE TABLE group_members(group_id TEXT NOT NULL,member_id TEXT NOT NULL,role TEXT NOT NULL,PRIMARY KEY(group_id,member_id))''');
        await d.execute('''CREATE TABLE tasks(id TEXT PRIMARY KEY,title TEXT NOT NULL,prompt TEXT NOT NULL,status TEXT NOT NULL,created_at INTEGER NOT NULL,source_session_id TEXT,schema_version INTEGER NOT NULL DEFAULT 4,execution_mode TEXT NOT NULL DEFAULT 'parallel',updated_at INTEGER,confirmed_at INTEGER,finished_at INTEGER)''');
        await d.execute('''CREATE TABLE task_results(id TEXT PRIMARY KEY,task_id TEXT NOT NULL,member_id TEXT NOT NULL,member_name TEXT NOT NULL,status TEXT NOT NULL,content TEXT NOT NULL)''');
        await d.execute('''CREATE TABLE reports(id TEXT PRIMARY KEY,title TEXT NOT NULL,content TEXT NOT NULL,created_at INTEGER NOT NULL)''');
        await _createTaskDomainV4(d);
      },
    );
    return _db!;
  }

  Future<void> close() async {
    await _db?.close();
    _db = null;
  }

  Future<T> transaction<T>(Future<T> Function(Transaction txn) action) async =>
      (await db).transaction(action);

  Future<List<Map<String,Object?>>> all(String table,{String? where,List<Object?>? args,String? order}) async =>
    (await db).query(table,where:where,whereArgs:args,orderBy:order);
  Future<int> put(String table,Map<String,Object?> values) async =>
    (await db).insert(table,values,conflictAlgorithm:ConflictAlgorithm.replace);
  Future<int> update(String table,Map<String,Object?> values,String where,List<Object?> args) async =>
    (await db).update(table,values,where:where,whereArgs:args);
  Future<int> remove(String table,String where,List<Object?> args) async =>
    (await db).delete(table,where:where,whereArgs:args);
  Future<List<Map<String,Object?>>> raw(String sql,[List<Object?> args=const[]]) async => (await db).rawQuery(sql,args);
}

Future<void> _createTaskDomainV4(DatabaseExecutor d) async {
  await d.execute('''CREATE TABLE IF NOT EXISTS task_participants(
    id TEXT PRIMARY KEY, task_id TEXT NOT NULL, member_id TEXT NOT NULL,
    member_display_snapshot TEXT NOT NULL, provider_type_snapshot TEXT NOT NULL,
    model_id_snapshot TEXT NOT NULL, member_config_version TEXT,
    credential_ref TEXT, model_parameters_json TEXT NOT NULL,
    role_snapshot_id TEXT NOT NULL, execution_order INTEGER NOT NULL,
    dependency_ids_json TEXT NOT NULL, is_required INTEGER NOT NULL DEFAULT 1,
    is_summarizer INTEGER NOT NULL DEFAULT 0, status TEXT NOT NULL,
    created_at INTEGER NOT NULL,
    FOREIGN KEY(task_id) REFERENCES tasks(id) ON DELETE RESTRICT,
    FOREIGN KEY(member_id) REFERENCES members(id) ON DELETE RESTRICT,
    UNIQUE(task_id, member_id)
  )''');
  await d.execute('''CREATE TABLE IF NOT EXISTS role_snapshots(
    id TEXT PRIMARY KEY, task_id TEXT NOT NULL, participant_id TEXT NOT NULL,
    source_role_id TEXT, source_role_version INTEGER NOT NULL,
    name TEXT NOT NULL, duty TEXT NOT NULL, context_scope TEXT NOT NULL,
    output_format TEXT NOT NULL, forbidden TEXT NOT NULL,
    collaboration_rules TEXT NOT NULL, snapshot_hash TEXT,
    created_at INTEGER NOT NULL,
    FOREIGN KEY(task_id) REFERENCES tasks(id) ON DELETE RESTRICT,
    FOREIGN KEY(participant_id) REFERENCES task_participants(id) ON DELETE RESTRICT
  )''');
  await d.execute('''CREATE TABLE IF NOT EXISTS participant_runs(
    id TEXT PRIMARY KEY, task_id TEXT NOT NULL, participant_id TEXT NOT NULL,
    attempt_no INTEGER NOT NULL, status TEXT NOT NULL,
    prompt_template_version TEXT, prompt_hash TEXT, input_snapshot_ref TEXT,
    provider_request_id TEXT, started_at INTEGER, finished_at INTEGER,
    duration_ms INTEGER, error_code TEXT, error_message_safe TEXT,
    retryable INTEGER NOT NULL DEFAULT 0, created_at INTEGER NOT NULL,
    FOREIGN KEY(task_id) REFERENCES tasks(id) ON DELETE RESTRICT,
    FOREIGN KEY(participant_id) REFERENCES task_participants(id) ON DELETE RESTRICT,
    UNIQUE(participant_id, attempt_no)
  )''');
  await d.execute('''CREATE TABLE IF NOT EXISTS member_outputs(
    id TEXT PRIMARY KEY, run_id TEXT NOT NULL UNIQUE, content_text TEXT NOT NULL,
    structured_json TEXT, output_status TEXT NOT NULL,
    content_hash TEXT, created_at INTEGER NOT NULL,
    FOREIGN KEY(run_id) REFERENCES participant_runs(id) ON DELETE RESTRICT
  )''');
  await d.execute('''CREATE TABLE IF NOT EXISTS run_context_items(
    id TEXT PRIMARY KEY, run_id TEXT NOT NULL, source_type TEXT NOT NULL,
    source_id TEXT NOT NULL, grant_reason TEXT NOT NULL,
    content_hash TEXT, included INTEGER NOT NULL,
    denied_reason TEXT, created_at INTEGER NOT NULL,
    FOREIGN KEY(run_id) REFERENCES participant_runs(id) ON DELETE RESTRICT
  )''');
  await d.execute('''CREATE TABLE IF NOT EXISTS task_events(
    id TEXT PRIMARY KEY, task_id TEXT NOT NULL, sequence INTEGER NOT NULL,
    event_type TEXT NOT NULL, actor_type TEXT NOT NULL, actor_id TEXT,
    payload_safe_json TEXT NOT NULL, occurred_at INTEGER NOT NULL,
    schema_version INTEGER NOT NULL DEFAULT 1,
    FOREIGN KEY(task_id) REFERENCES tasks(id) ON DELETE RESTRICT,
    UNIQUE(task_id, sequence)
  )''');
  await d.execute('''CREATE TABLE IF NOT EXISTS task_artifacts(
    id TEXT PRIMARY KEY, task_id TEXT NOT NULL, source_run_id TEXT,
    name TEXT NOT NULL, mime_type TEXT NOT NULL, local_uri TEXT NOT NULL,
    size_bytes INTEGER, content_hash TEXT, created_at INTEGER NOT NULL,
    archived_at INTEGER,
    FOREIGN KEY(task_id) REFERENCES tasks(id) ON DELETE RESTRICT,
    FOREIGN KEY(source_run_id) REFERENCES participant_runs(id) ON DELETE RESTRICT
  )''');
  await d.execute('''CREATE TABLE IF NOT EXISTS task_summaries(
    id TEXT PRIMARY KEY, task_id TEXT NOT NULL, summary_run_id TEXT,
    input_run_ids_json TEXT NOT NULL, summary_text TEXT NOT NULL,
    status TEXT NOT NULL, created_at INTEGER NOT NULL,
    FOREIGN KEY(task_id) REFERENCES tasks(id) ON DELETE RESTRICT,
    FOREIGN KEY(summary_run_id) REFERENCES participant_runs(id) ON DELETE RESTRICT
  )''');
  await d.execute('CREATE INDEX IF NOT EXISTS task_participants_task_idx ON task_participants(task_id, execution_order)');
  await d.execute('CREATE INDEX IF NOT EXISTS participant_runs_task_idx ON participant_runs(task_id, created_at)');
  await d.execute('CREATE INDEX IF NOT EXISTS task_events_sequence_idx ON task_events(task_id, sequence)');
  await d.execute('CREATE INDEX IF NOT EXISTS task_artifacts_task_idx ON task_artifacts(task_id, created_at)');
  await d.execute('CREATE INDEX IF NOT EXISTS run_context_items_run_idx ON run_context_items(run_id, included)');
  await d.execute('CREATE INDEX IF NOT EXISTS tasks_status_created_idx ON tasks(status, created_at)');
}
