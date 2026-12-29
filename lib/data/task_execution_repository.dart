import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../features/tasks/task_execution_engine.dart';
import 'storage_guard.dart';

class TaskExecutionRepository {
  static const _storageKey = 'model_office.task_executions.v1';
  static Future<void> _writeQueue = Future<void>.value();

  static Zone? _queueZone;

  Future<T> _serialized<T>(Future<T> Function() operation) {
    // A queue chained in a dead zone (widget-test fake async) would
    // never drain; start fresh when the zone changes.
    if (!identical(_queueZone, Zone.current)) {
      _queueZone = Zone.current;
      _writeQueue = Future<void>.value();
    }
    final result = _writeQueue.then((_) => operation());
    _writeQueue = result.then((_) {}, onError: (Object _) {});
    return result;
  }

  /// Corrupt payloads throw (raw preserved by the guard) instead of
  /// reading as empty and letting the next save overwrite history.
  Future<Map<String, dynamic>> _loadRaw() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_storageKey);
    if (raw == null || raw.isEmpty) return {};
    return decodeGuarded(prefs, _storageKey, raw, (raw) {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) {
        throw const FormatException('task executions payload is not a map');
      }
      return Map<String, dynamic>.from(decoded);
    });
  }

  Future<void> saveSnapshot(TaskExecutionSnapshot snapshot) =>
      _serialized(() async {
        final prefs = await SharedPreferences.getInstance();
        final records = await _loadRaw();
        final existing = records[snapshot.taskId];
        if (existing is Map) {
          final existingMillis = existing['updatedAtMillis'] as int? ?? 0;
          // A stale parallel publish must never overwrite a newer one.
          if (existingMillis > snapshot.updatedAtMillis) return;
        }
        records[snapshot.taskId] = snapshot.toJson();
        await persistGuarded(prefs, _storageKey, jsonEncode(records));
      });

  Future<TaskExecutionSnapshot?> loadSnapshot(String taskId) async {
    final records = await _loadRaw();
    final raw = records[taskId];
    if (raw is! Map) return null;
    return TaskExecutionSnapshot.fromJson(Map<String, dynamic>.from(raw));
  }

  /// Every saved execution snapshot, newest first. Feeds the archive
  /// page and the workspace recent-activity list. A single corrupt
  /// record throws rather than silently vanishing from the archive.
  Future<List<TaskExecutionSnapshot>> loadAllSnapshots() async {
    final records = await _loadRaw();
    final snapshots = records.values
        .map((raw) => TaskExecutionSnapshot.fromJson(
            Map<String, dynamic>.from(raw as Map)))
        .toList();
    snapshots.sort((a, b) => b.updatedAtMillis.compareTo(a.updatedAtMillis));
    return snapshots;
  }

  Future<void> deleteSnapshot(String taskId) => _serialized(() async {
        final prefs = await SharedPreferences.getInstance();
        final records = await _loadRaw();
        records.remove(taskId);
        await persistGuarded(prefs, _storageKey, jsonEncode(records));
      });
}
