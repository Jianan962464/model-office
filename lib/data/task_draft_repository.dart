import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'conversation_repository.dart' show ChatAttachment;
import 'storage_guard.dart';

/// How assigned members run. Stored as the enum name; legacy drafts
/// stored the Chinese label, which [fromStored] still accepts.
enum TaskExecutionMode {
  parallel('并行协作'),
  sequential('顺序执行');

  const TaskExecutionMode(this.label);
  final String label;

  static TaskExecutionMode fromStored(Object? value) => switch (value) {
        'sequential' || '顺序执行' => TaskExecutionMode.sequential,
        _ => TaskExecutionMode.parallel,
      };
}

class TaskRoleDefinition {
  const TaskRoleDefinition({
    required this.id,
    required this.name,
    required this.responsibilities,
    required this.contextScope,
    required this.outputFormat,
    required this.prohibitions,
    required this.collaborationRules,
    this.version = 1,
  });

  final String id;
  final String name;
  final String responsibilities;
  final String contextScope;
  final String outputFormat;
  final String prohibitions;
  final String collaborationRules;
  final int version;

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'responsibilities': responsibilities,
        'contextScope': contextScope,
        'outputFormat': outputFormat,
        'prohibitions': prohibitions,
        'collaborationRules': collaborationRules,
        'version': version,
      };

  factory TaskRoleDefinition.fromJson(Map<String, dynamic> json) =>
      TaskRoleDefinition(
        id: json['id'] as String,
        name: json['name'] as String,
        responsibilities: json['responsibilities'] as String? ?? '',
        contextScope: json['contextScope'] as String? ?? 'task_only',
        outputFormat: json['outputFormat'] as String? ?? '结构化报告',
        prohibitions: json['prohibitions'] as String? ?? '',
        collaborationRules: json['collaborationRules'] as String? ?? '',
        version: json['version'] as int? ?? 1,
      );
}

class TaskRoleAssignment {
  const TaskRoleAssignment({
    required this.memberId,
    required this.memberName,
    required this.roleId,
    required this.roleSnapshot,
  });

  final String memberId;
  final String memberName;
  final String roleId;
  final TaskRoleDefinition roleSnapshot;

  Map<String, Object?> toJson() => {
        'memberId': memberId,
        'memberName': memberName,
        'roleId': roleId,
        'roleSnapshot': roleSnapshot.toJson(),
      };

  factory TaskRoleAssignment.fromJson(Map<String, dynamic> json) =>
      TaskRoleAssignment(
        memberId: json['memberId'] as String,
        memberName: json['memberName'] as String,
        roleId: json['roleId'] as String,
        roleSnapshot: TaskRoleDefinition.fromJson(
            Map<String, dynamic>.from(json['roleSnapshot'] as Map)),
      );
}

class TaskDraftRecord {
  const TaskDraftRecord({
    required this.id,
    required this.title,
    required this.goal,
    required this.mode,
    required this.role,
    this.roles = const [],
    this.assignments = const [],
    this.attachments = const [],
    this.webSearchEnabled = false,
    this.status = 'draft',
    this.schemaVersion = 2,
  });

  final String id;
  final String title;
  final String goal;
  final TaskExecutionMode mode;
  final String role;
  final List<TaskRoleDefinition> roles;
  final List<TaskRoleAssignment> assignments;

  /// Task attachments (images by file path, text inline), sent to every
  /// member on dispatch and kept for retries.
  final List<ChatAttachment> attachments;

  /// Opt-in: search the web (Keenable) before dispatch; results with
  /// source links go to every assigned member.
  final bool webSearchEnabled;
  final String status;
  final int schemaVersion;

  Map<String, Object?> toJson() => {
        'id': id,
        'title': title,
        'goal': goal,
        'mode': mode.name,
        'role': role,
        'roles': roles.map((item) => item.toJson()).toList(),
        'assignments': assignments.map((item) => item.toJson()).toList(),
        if (attachments.isNotEmpty)
          'attachments': attachments.map((item) => item.toJson()).toList(),
        'webSearchEnabled': webSearchEnabled,
        'status': status,
        'schemaVersion': schemaVersion,
      };

  factory TaskDraftRecord.fromJson(Map<String, dynamic> json) =>
      TaskDraftRecord(
        id: json['id'] as String,
        title: json['title'] as String,
        goal: json['goal'] as String,
        mode: TaskExecutionMode.fromStored(json['mode']),
        role: json['role'] as String,
        roles: (json['roles'] as List<dynamic>? ?? const [])
            .whereType<Map>()
            .map((item) =>
                TaskRoleDefinition.fromJson(Map<String, dynamic>.from(item)))
            .toList(),
        assignments: (json['assignments'] as List<dynamic>? ?? const [])
            .whereType<Map>()
            .map((item) =>
                TaskRoleAssignment.fromJson(Map<String, dynamic>.from(item)))
            .toList(),
        attachments: (json['attachments'] as List<dynamic>? ?? const [])
            .whereType<Map>()
            .map((item) =>
                ChatAttachment.fromJson(Map<String, dynamic>.from(item)))
            .toList(),
        webSearchEnabled: json['webSearchEnabled'] as bool? ?? false,
        status: json['status'] as String? ?? 'draft',
        schemaVersion: json['schemaVersion'] as int? ?? 1,
      );
}

class TaskRolePresets {
  static const all = <TaskRoleDefinition>[
    TaskRoleDefinition(
      id: 'research_analyst',
      name: '研究分析',
      responsibilities: '拆解问题、搜集并分析证据，形成有依据的研究结论。',
      contextScope: 'task_and_shared_sources',
      outputFormat: '研究报告：结论、证据、推理、未知项、引用来源。',
      prohibitions: '不得编造数据或来源；不得把推测表述为事实。',
      collaborationRules: '向事实核查角色提交关键事实与来源；标记需要复核的假设。',
    ),
    TaskRoleDefinition(
      id: 'fact_checker',
      name: '事实核查',
      responsibilities: '独立验证关键数据、引用、时间和逻辑链。',
      contextScope: 'task_and_peer_claims',
      outputFormat: '核查清单：待核查主张、证据、核查结果、置信度。',
      prohibitions: '不得只复述原结论；不得用无来源的常识替代证据。',
      collaborationRules: '对冲突证据单独列示，并指出需要补充的材料。',
    ),
    TaskRoleDefinition(
      id: 'solution_designer',
      name: '方案设计',
      responsibilities: '基于已验证信息提出可执行方案和实施步骤。',
      contextScope: 'task_and_verified_outputs',
      outputFormat: '方案：目标、步骤、资源、依赖、验收标准。',
      prohibitions: '不得忽略已知约束；不得虚构已获批准的资源。',
      collaborationRules: '明确标出方案依赖的事实和待确认假设。',
    ),
    TaskRoleDefinition(
      id: 'risk_reviewer',
      name: '风险审查',
      responsibilities: '识别方案的失败路径、边界条件和控制措施。',
      contextScope: 'task_and_all_role_outputs',
      outputFormat: '风险表：风险、触发条件、影响、控制措施、剩余风险。',
      prohibitions: '不得只给笼统风险提示；不得擅自替代最终决策。',
      collaborationRules: '指出与其他角色结论的冲突，不得静默覆盖原结论。',
    ),
  ];
}

class TaskDraftRepository {
  static const _storageKey = 'model_office.task_drafts.v1';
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

  Future<List<TaskDraftRecord>> loadDrafts() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_storageKey);
    if (raw == null || raw.isEmpty) return [];
    return decodeGuarded(prefs, _storageKey, raw, (raw) {
      final decoded = jsonDecode(raw);
      if (decoded is! List) {
        throw const FormatException('task drafts payload is not a list');
      }
      return decoded
          .map((item) =>
              TaskDraftRecord.fromJson(Map<String, dynamic>.from(item as Map)))
          .toList();
    });
  }

  Future<void> saveDraft(TaskDraftRecord draft) => _serialized(() async {
        final prefs = await SharedPreferences.getInstance();
        final drafts = await loadDrafts();
        final updated = [...drafts.where((item) => item.id != draft.id), draft];
        await persistGuarded(prefs, _storageKey,
            jsonEncode(updated.map((item) => item.toJson()).toList()));
      });

  Future<void> deleteDraft(String draftId) => _serialized(() async {
        final prefs = await SharedPreferences.getInstance();
        final drafts = await loadDrafts();
        await persistGuarded(
          prefs,
          _storageKey,
          jsonEncode(drafts
              .where((item) => item.id != draftId)
              .map((item) => item.toJson())
              .toList()),
        );
      });
}
