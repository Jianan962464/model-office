import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class TaskDraftRecord {
  const TaskDraftRecord({
    required this.id,
    required this.title,
    required this.goal,
    required this.mode,
    required this.role,
  });

  final String id;
  final String title;
  final String goal;
  final String mode;
  final String role;

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'goal': goal,
    'mode': mode,
    'role': role,
  };

  factory TaskDraftRecord.fromJson(Map<String, dynamic> json) => TaskDraftRecord(
    id: json['id'] as String,
    title: json['title'] as String,
    goal: json['goal'] as String,
    mode: json['mode'] as String,
    role: json['role'] as String,
  );
}

class TaskDraftRepository {
  static const _storageKey = 'model_office.task_drafts.v1';

  Future<List<TaskDraftRecord>> loadDrafts() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_storageKey);
    if (raw == null || raw.isEmpty) return [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return [];
      return decoded
          .whereType<Map>()
          .map((item) => TaskDraftRecord.fromJson(Map<String, dynamic>.from(item)))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveDraft(TaskDraftRecord draft) async {
    final prefs = await SharedPreferences.getInstance();
    final drafts = await loadDrafts();
    final updated = [...drafts.where((item) => item.id != draft.id), draft];
    await prefs.setString(_storageKey, jsonEncode(updated.map((item) => item.toJson()).toList()));
  }

  Future<void> deleteDraft(String draftId) async {
    final prefs = await SharedPreferences.getInstance();
    final drafts = await loadDrafts();
    await prefs.setString(
      _storageKey,
      jsonEncode(drafts.where((item) => item.id != draftId).map((item) => item.toJson()).toList()),
    );
  }
}
