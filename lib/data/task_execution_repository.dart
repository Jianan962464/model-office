import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../features/tasks/task_execution_engine.dart';

class TaskExecutionRepository {
  static const _storageKey = 'model_office.task_executions.v1';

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

  Future<void> saveSnapshot(TaskExecutionSnapshot snapshot) async {
    final prefs = await SharedPreferences.getInstance();
    final records = await _loadRaw();
    records[snapshot.taskId] = snapshot.toJson();
    await prefs.setString(_storageKey, jsonEncode(records));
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

  Future<void> deleteSnapshot(String taskId) async {
    final prefs = await SharedPreferences.getInstance();
    final records = await _loadRaw();
    records.remove(taskId);
    await prefs.setString(_storageKey, jsonEncode(records));
  }
}
