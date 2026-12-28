import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../features/tasks/task_execution_engine.dart';

class TaskExecutionRepository {
  static const _storageKey = 'model_office.task_executions.v1';
  Future<void> _writeQueue = Future<void>.value();

  Future<Map<String, dynamic>> _loadRaw() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_storageKey);
    if (raw == null || raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return {};
      return Map<String, dynamic>.from(decoded);
    } catch (_) {
      return {};
    }
  }

  Future<void> saveSnapshot(TaskExecutionSnapshot snapshot) {
    final operation = _writeQueue.then((_) async {
      final prefs = await SharedPreferences.getInstance();
      final records = await _loadRaw();
      records[snapshot.taskId] = snapshot.toJson();
      await prefs.setString(_storageKey, jsonEncode(records));
    });
    // Keep the queue alive after a failed write while returning the error to
    // the caller that initiated this particular save.
    _writeQueue = operation.catchError((Object _) {});
    return operation;
  }

  Future<TaskExecutionSnapshot?> loadSnapshot(String taskId) async {
    final records = await _loadRaw();
    final raw = records[taskId];
    if (raw is! Map) return null;
    try {
      return TaskExecutionSnapshot.fromJson(Map<String, dynamic>.from(raw));
    } catch (_) {
      return null;
    }
  }

  /// Every saved execution snapshot, newest first. Feeds the archive
  /// page and the workspace recent-activity list.
  Future<List<TaskExecutionSnapshot>> loadAllSnapshots() async {
    final records = await _loadRaw();
    final snapshots = <TaskExecutionSnapshot>[];
    for (final raw in records.values) {
      if (raw is! Map) continue;
      try {
        snapshots.add(
            TaskExecutionSnapshot.fromJson(Map<String, dynamic>.from(raw)));
      } catch (_) {
        // Skip a corrupt record instead of losing the whole archive.
      }
    }
    snapshots.sort((a, b) => b.updatedAtMillis.compareTo(a.updatedAtMillis));
    return snapshots;
  }

  Future<void> deleteSnapshot(String taskId) async {
    final prefs = await SharedPreferences.getInstance();
    final records = await _loadRaw();
    records.remove(taskId);
    await prefs.setString(_storageKey, jsonEncode(records));
  }
}
