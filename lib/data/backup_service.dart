import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/storage/secure_credential_store.dart';

/// Full-data backup export/import for the Hanlin integration.
///
/// Two formats are understood on import:
///  * format 2 — this app's own backup (`app: hanlin`, `source:
///    model-office`): every repository key, the secure-storage
///    credentials (API keys) and attachment image files (base64).
///  * format 1 — the old Hanlin app backup (`app: hanlin`, `data` keyed
///    by `mmchat_*_v1`): converted on the fly — providers become API
///    profiles with keys moved into secure storage, members, single and
///    group chats, task archives and custom roles are mapped onto this
///    app's repositories.
///
/// Export files contain API keys in plain text; the UI must warn and get
/// explicit confirmation before exporting. Import overwrites current
/// data, so [applyBackup] first writes an automatic backup of the
/// current state into the app documents directory and aborts if that
/// fails.
class BackupService {
  BackupService({
    SecureCredentialStore? credentials,
    Future<Directory> Function()? documentsDir,
  })  : _credentials = credentials ?? SecureCredentialStore(),
        _documentsDir = documentsDir ?? getApplicationDocumentsDirectory;

  final SecureCredentialStore _credentials;
  final Future<Directory> Function() _documentsDir;

  static const backupApp = 'hanlin';
  static const backupFormat = 2;
  static const customRolesKey = 'model_office.custom_roles.v1';

  /// Every SharedPreferences key that holds user data.
  static const dataKeys = <String>[
    'model_office.api_profiles.v1',
    'model_office.model_members.v1',
    'model_office.conversations.v1',
    'model_office.task_drafts.v1',
    'model_office.task_executions.v1',
    customRolesKey,
  ];

  // ---------------------------------------------------------------- export

  /// Builds the format-2 backup JSON. Returns the encoded file content
  /// plus counts for the confirmation/result UI.
  Future<BackupExport> buildBackup() async {
    final prefs = await SharedPreferences.getInstance();
    final data = <String, Object?>{};
    for (final key in dataKeys) {
      final raw = prefs.getString(key);
      if (raw == null || raw.isEmpty) continue;
      try {
        data[key] = jsonDecode(raw);
      } catch (_) {
        // Corrupt value: skip it rather than failing the whole backup.
      }
    }
    final credentials = await _credentials.readAllCredentials();

    // Attachment images live as files referenced by path; pack the bytes
    // keyed by that path so import can rewrite paths after restoring.
    final attachmentFiles = <String, String>{};
    var missingAttachments = 0;
    for (final path in _attachmentPaths(data)) {
      try {
        final bytes = await File(path).readAsBytes();
        attachmentFiles[path] = base64Encode(bytes);
      } catch (_) {
        missingAttachments++;
      }
    }

    final backup = <String, Object?>{
      'app': backupApp,
      'format': backupFormat,
      'source': 'model-office',
      'exportedAt': DateTime.now().toIso8601String(),
      'data': data,
      'credentials': credentials,
      if (attachmentFiles.isNotEmpty) 'attachmentFiles': attachmentFiles,
    };
    return BackupExport(
      json: jsonEncode(backup),
      summary: _summarizeData(data),
      credentialCount: credentials.length,
      attachmentCount: attachmentFiles.length,
      missingAttachments: missingAttachments,
    );
  }

  Set<String> _attachmentPaths(Object? node) {
    final paths = <String>{};
    void walk(Object? value) {
      if (value is Map) {
        final path = value['path'];
        if (value['isImage'] == true && path is String && path.isNotEmpty) {
          paths.add(path);
        }
        value.values.forEach(walk);
      } else if (value is List) {
        value.forEach(walk);
      }
    }

    walk(node);
    return paths;
  }

  BackupCounts _summarizeData(Map<String, Object?> data) {
    int listLength(String key) =>
        data[key] is List ? (data[key] as List).length : 0;
    final conversations = data['model_office.conversations.v1'];
    var messages = 0;
    if (conversations is List) {
      for (final c in conversations.whereType<Map>()) {
        if (c['messages'] is List) messages += (c['messages'] as List).length;
      }
    }
    final executions = data['model_office.task_executions.v1'];
    return BackupCounts(
      profiles: listLength('model_office.api_profiles.v1'),
      members: listLength('model_office.model_members.v1'),
      conversations: listLength('model_office.conversations.v1'),
      messages: messages,
      taskDrafts: listLength('model_office.task_drafts.v1'),
      taskExecutions: executions is Map ? executions.length : 0,
      customRoles: listLength(customRolesKey),
    );
  }

  // ---------------------------------------------------------------- import

  /// Parses and validates a backup file's text. Throws [FormatException]
  /// with a human-readable message when it is not a usable backup.
  BackupPreview parseBackup(String text) {
    final Object? decoded;
    try {
      decoded = jsonDecode(text);
    } catch (_) {
      throw const FormatException('这不是翰林院备份文件（JSON 损坏或文件过大被截断）');
    }
    if (decoded is! Map) {
      throw const FormatException('这不是翰林院备份文件');
    }
    final backup = Map<String, dynamic>.from(decoded);
    if (backup['app'] != backupApp || backup['data'] is! Map) {
      throw const FormatException('这不是翰林院备份文件，请选 hanlin-backup 开头的 JSON');
    }
    final format = (backup['format'] as num?)?.toInt() ?? 0;
    if (format > backupFormat) {
      throw const FormatException('备份文件版本比当前 App 新，请先升级 App 再导入');
    }
    final exportedAt = backup['exportedAt']?.toString() ?? '';
    if (format == backupFormat) {
      final data = Map<String, Object?>.from(backup['data'] as Map);
      return BackupPreview(
        isLegacyHanlin: false,
        exportedAt: exportedAt,
        counts: _summarizeData(data),
        raw: backup,
      );
    }
    // Legacy Hanlin format 1: convert now so the preview shows real
    // counts and any conversion notes before the user confirms.
    final converted =
        _convertLegacyHanlin(Map<String, dynamic>.from(backup['data'] as Map));
    return BackupPreview(
      isLegacyHanlin: true,
      exportedAt: exportedAt,
      counts: _summarizeData(converted.data),
      notes: converted.notes,
      raw: backup,
      converted: converted,
    );
  }

  /// Applies a parsed backup, overwriting current data. First writes an
  /// automatic backup of the current state; returns its file name plus
  /// the import report. Throws when the automatic backup cannot be
  /// written (nothing is overwritten then).
  Future<BackupImportReport> applyBackup(BackupPreview preview) async {
    final auto = await buildBackup();
    final docs = await _documentsDir();
    final backupDir = Directory('${docs.path}/backups');
    await backupDir.create(recursive: true);
    final stamp = DateTime.now()
        .toIso8601String()
        .replaceAll(RegExp(r'[:.]'), '-')
        .substring(0, 19);
    final autoName = 'hanlin-auto-backup-$stamp.json';
    await File('${backupDir.path}/$autoName')
        .writeAsString(auto.json, flush: true);

    final converted = preview.converted ??
        _ConvertedBackup(
          data: Map<String, Object?>.from(preview.raw['data'] as Map),
          credentials: (preview.raw['credentials'] is Map)
              ? (preview.raw['credentials'] as Map)
                  .map((k, v) => MapEntry(k.toString(), v.toString()))
              : const {},
          attachmentFiles: (preview.raw['attachmentFiles'] is Map)
              ? (preview.raw['attachmentFiles'] as Map)
                  .map((k, v) => MapEntry(k.toString(), v.toString()))
              : const {},
          notes: const [],
        );

    // Restore attachment image files and rewrite their paths.
    final data = await _restoreAttachments(converted);

    final prefs = await SharedPreferences.getInstance();
    for (final key in dataKeys) {
      final value = data[key];
      if (value == null) {
        await prefs.remove(key);
      } else {
        await prefs.setString(key, jsonEncode(value));
      }
    }
    await _credentials.deleteAllCredentials();
    for (final entry in converted.credentials.entries) {
      if (entry.value.isNotEmpty) {
        await _credentials.writeCredential(entry.key, entry.value);
      }
    }
    return BackupImportReport(
      autoBackupName: autoName,
      counts: preview.counts,
      notes: preview.notes,
      isLegacyHanlin: preview.isLegacyHanlin,
    );
  }

  Future<Map<String, Object?>> _restoreAttachments(
      _ConvertedBackup converted) async {
    if (converted.attachmentFiles.isEmpty) return converted.data;
    final docs = await _documentsDir();
    final dir = Directory('${docs.path}/attachments');
    await dir.create(recursive: true);
    final pathMap = <String, String>{};
    var index = 0;
    for (final entry in converted.attachmentFiles.entries) {
      try {
        final bytes = base64Decode(entry.value);
        final base = entry.key.split('/').last;
        final safe = base.replaceAll(RegExp(r'[^\w.\-]'), '_');
        final file = File(
            '${dir.path}/imported_${DateTime.now().microsecondsSinceEpoch}_${index++}_$safe');
        await file.writeAsBytes(bytes, flush: true);
        pathMap[entry.key] = file.path;
      } catch (_) {
        // Unreadable attachment bytes: leave the old path; the UI shows
        // its existing "image lost" placeholder instead of crashing.
      }
    }
    Object? rewrite(Object? node) {
      if (node is Map) {
        return node.map((key, value) {
          if (key == 'path' && value is String && pathMap.containsKey(value)) {
            return MapEntry(key, pathMap[value]);
          }
          return MapEntry(key, rewrite(value));
        });
      }
      if (node is List) return node.map(rewrite).toList();
      return node;
    }

    return Map<String, Object?>.from(rewrite(converted.data) as Map);
  }

  // ------------------------------------------------- legacy Hanlin convert

  _ConvertedBackup _convertLegacyHanlin(Map<String, dynamic> data) {
    final notes = <String>[];
    final config = data['mmchat_config_v1'] is Map
        ? Map<String, dynamic>.from(data['mmchat_config_v1'] as Map)
        : const <String, dynamic>{};
    if (config.isEmpty) {
      throw const FormatException('备份文件不完整（缺供应商与成员配置）');
    }
    final deletedProviders = (config['deletedProviders'] as List? ?? const [])
        .map((e) => e.toString())
        .toSet();
    final fetchedModels = data['mmchat_fetched_models_v1'] is Map
        ? Map<String, dynamic>.from(data['mmchat_fetched_models_v1'] as Map)
        : const <String, dynamic>{};

    final profiles = <Map<String, Object?>>[];
    final credentials = <String, String>{};
    final profileNames = <String, String>{};
    final providers = config['providers'] is Map
        ? Map<String, dynamic>.from(config['providers'] as Map)
        : const <String, dynamic>{};
    providers.forEach((id, raw) {
      if (raw is! Map || deletedProviders.contains(id)) return;
      final provider = Map<String, dynamic>.from(raw);
      final name = provider['name']?.toString() ?? id;
      final models = <String>{
        ...(provider['modelPresets'] as List? ?? const [])
            .map((e) => e.toString())
            .where((e) => e.isNotEmpty),
        ...(fetchedModels[id] as List? ?? const [])
            .map((e) => e.toString())
            .where((e) => e.isNotEmpty),
      }.toList();
      profiles.add({
        'id': id,
        'name': name,
        'vendor': name,
        'baseUrl': provider['baseUrl']?.toString() ?? '',
        'availableModels': models,
        'defaultModel': models.isEmpty ? null : models.first,
      });
      profileNames[id] = name;
      final key = provider['apiKey']?.toString() ?? '';
      if (key.isNotEmpty) {
        credentials['model_office.api_profile.$id'] = key;
      }
    });

    // Custom roles first: task conversion looks definitions up by name.
    final customRoles = <Map<String, Object?>>[];
    final roleDefinitionByName = <String, String>{..._legacyRolePresets};
    for (final raw in (data['mmchat_custom_roles_v1'] as List? ?? const [])
        .whereType<Map>()) {
      final role = Map<String, dynamic>.from(raw);
      final name = role['name']?.toString() ?? '';
      if (name.isEmpty) continue;
      var definition = role['definition']?.toString() ?? '';
      if (definition.isEmpty) {
        definition = [
          if ((role['duty']?.toString() ?? '').isNotEmpty) role['duty'],
          if ((role['focus']?.toString() ?? '').isNotEmpty)
            '重点看：${role['focus']}',
          if ((role['output']?.toString() ?? '').isNotEmpty)
            '产出：${role['output']}',
          if ((role['avoid']?.toString() ?? '').isNotEmpty)
            '不做：${role['avoid']}',
          if ((role['desc']?.toString() ?? '').isNotEmpty) role['desc'],
        ].join(' ');
      }
      customRoles.add({
        'id': role['id']?.toString() ?? 'role_$name',
        'name': name,
        'definition': definition,
      });
      roleDefinitionByName[name] = definition;
    }

    final members = <Map<String, Object?>>[];
    final memberNames = <String, String>{};
    final enabledMemberIds = <String>[];
    var disabledCount = 0;

    void addMember(Map<String, dynamic> raw, {bool isHost = false}) {
      final id = raw['id']?.toString() ?? '';
      final model = raw['model']?.toString() ?? '';
      if (id.isEmpty || model.isEmpty) {
        notes.add('跳过一位成员（缺 id 或模型）');
        return;
      }
      final name = raw['name']?.toString() ?? '';
      var providerId = raw['providerId']?.toString() ?? '';
      final independentKey = raw['independentKey']?.toString() ?? '';
      final customBaseUrl = raw['customBaseUrl']?.toString() ?? '';
      var hasKeyOverride = false;
      if (providerId == 'custom' || !profileNames.containsKey(providerId)) {
        if (customBaseUrl.isEmpty) {
          notes.add('跳过成员「$name」：供应商已删除且无独立接口地址');
          return;
        }
        providerId = 'custom_$id';
        final profileName = '${name.isEmpty ? model : name} 独立接口';
        profiles.add({
          'id': providerId,
          'name': profileName,
          'vendor': '自定义',
          'baseUrl': customBaseUrl,
          'availableModels': [model],
          'defaultModel': model,
        });
        profileNames[providerId] = profileName;
        if (independentKey.isNotEmpty) {
          credentials['model_office.api_profile.$providerId'] = independentKey;
        }
      } else if (independentKey.isNotEmpty) {
        credentials['model_office.member.$id'] = independentKey;
        hasKeyOverride = true;
      }
      members.add({
        'id': id,
        'name': name,
        'modelId': model,
        'apiProfileId': providerId,
        'apiProfileName': profileNames[providerId] ?? providerId,
        'baseUrlOverride': null,
        'hasApiKeyOverride': hasKeyOverride,
        'enabled': raw['enabled'] != false,
      });
      memberNames[id] = name.isEmpty ? model : name;
      if (raw['enabled'] == false) {
        disabledCount++;
      } else {
        enabledMemberIds.add(id);
      }
      if (isHost) notes.add('主持人已作为普通成员导入');
    }

    for (final raw
        in (config['members'] as List? ?? const []).whereType<Map>()) {
      addMember(Map<String, dynamic>.from(raw));
    }
    if (config['host'] is Map) {
      final host = Map<String, dynamic>.from(config['host'] as Map);
      if ((host['model']?.toString() ?? '').isNotEmpty &&
          !memberNames.containsKey('host')) {
        addMember({...host, 'id': 'host'}, isHost: true);
      }
    }
    if (disabledCount > 0) {
      notes.add('$disabledCount 位成员保留禁用状态');
    }

    final attachmentFiles = <String, String>{};
    var attachmentIndex = 0;

    Map<String, Object?> convertAttachment(Map<String, dynamic> raw) {
      final name = raw['name']?.toString() ?? '附件';
      final isImage = raw['isImage'] == true;
      final base64Data = raw['dataBase64']?.toString() ?? '';
      if (isImage && base64Data.isNotEmpty) {
        final key = 'legacy/${attachmentIndex++}_$name';
        attachmentFiles[key] = base64Data;
        return {
          'name': name,
          'mime': raw['mime']?.toString() ?? 'image/jpeg',
          'isImage': true,
          'path': key,
        };
      }
      return {
        'name': name,
        'mime': raw['mime']?.toString() ?? 'application/octet-stream',
        'isImage': false,
        'textContent': raw['textContent']?.toString() ?? '',
      };
    }

    Map<String, Object?> convertMessage(Map<String, dynamic> raw) {
      final role = raw['role']?.toString() ?? 'assistant';
      final state = raw['state']?.toString() ?? 'done';
      final error = raw['error']?.toString() ?? '';
      var content = raw['content']?.toString() ?? '';
      var isError = false;
      if (state == 'error') {
        isError = true;
        if (content.isEmpty) content = error.isEmpty ? '调用失败' : error;
      } else if (state == 'pending') {
        isError = true;
        content = '上次运行中断，未收到回复';
      }
      final quote = raw['quote'] is Map
          ? Map<String, dynamic>.from(raw['quote'] as Map)
          : null;
      return {
        'id': (raw['id']?.toString() ?? '').isEmpty
            ? 'legacy_msg_${attachmentIndex++}_${raw['ts']}'
            : raw['id'],
        'senderId':
            role == 'user' ? 'user' : (raw['senderId']?.toString() ?? ''),
        'senderName': raw['senderName']?.toString() ?? '',
        'content': content,
        'createdAtMillis': (raw['ts'] as num?)?.toInt() ?? 0,
        'isError': isError,
        'isHostSummary': false,
        if (raw['attachments'] is List &&
            (raw['attachments'] as List).isNotEmpty)
          'attachments': (raw['attachments'] as List)
              .whereType<Map>()
              .map((a) => convertAttachment(Map<String, dynamic>.from(a)))
              .toList(),
        if (quote != null) ...{
          'quotedMessageId': quote['msgId']?.toString(),
          'quotedSenderName': quote['senderName']?.toString(),
          'quotedContent': quote['excerpt']?.toString(),
        },
      };
    }

    List<Map<String, Object?>> convertMessages(Object? raw) =>
        (raw as List? ?? const [])
            .whereType<Map>()
            .map((m) => convertMessage(Map<String, dynamic>.from(m)))
            .toList();

    final conversations = <Map<String, Object?>>[];
    final dmMsgs = data['mmchat_dm_msgs_v1'] is Map
        ? Map<String, dynamic>.from(data['mmchat_dm_msgs_v1'] as Map)
        : const <String, dynamic>{};
    dmMsgs.forEach((memberId, rawMessages) {
      final messages = convertMessages(rawMessages);
      if (messages.isEmpty) return;
      if (!memberNames.containsKey(memberId)) {
        notes.add('跳过一段单聊记录（成员已不存在）');
        return;
      }
      conversations.add({
        'id': 'single_$memberId',
        'type': 'single',
        'title': memberNames[memberId],
        'memberIds': [memberId],
        'messages': messages,
        'createdAtMillis': messages.first['createdAtMillis'],
        'updatedAtMillis': messages.last['createdAtMillis'],
      });
    });

    var groups = (data['mmchat_groups_v1'] as List? ?? const [])
        .whereType<Map>()
        .map((g) => Map<String, dynamic>.from(g))
        .toList();
    if (groups.isEmpty && data['mmchat_group_msgs_v1'] is List) {
      groups = [
        {
          'id': 'group_default',
          'name': '群聊',
          'memberIds': const [],
          'createdAt': 0,
          'msgs': data['mmchat_group_msgs_v1'],
        }
      ];
    }
    for (final group in groups) {
      final messages = convertMessages(group['msgs']);
      var memberIds = (group['memberIds'] as List? ?? const [])
          .map((e) => e.toString())
          .where(memberNames.containsKey)
          .toList();
      if (memberIds.isEmpty) memberIds = List.of(enabledMemberIds);
      final createdAt = (group['createdAt'] as num?)?.toInt() ?? 0;
      conversations.add({
        'id': (group['id']?.toString() ?? '').isEmpty
            ? 'group_legacy_${conversations.length}'
            : group['id'],
        'type': 'group',
        'title': group['name']?.toString() ?? '群聊',
        'memberIds': memberIds,
        'messages': messages,
        'createdAtMillis': createdAt,
        'updatedAtMillis':
            messages.isEmpty ? createdAt : messages.last['createdAtMillis'],
      });
    }

    final drafts = <Map<String, Object?>>[];
    final executions = <String, Object?>{};
    for (final raw
        in (data['mmchat_tasks_v1'] as List? ?? const []).whereType<Map>()) {
      final task = Map<String, dynamic>.from(raw);
      final taskId = task['id']?.toString() ?? '';
      if (taskId.isEmpty) continue;
      final results = <Map<String, dynamic>>[
        ...(task['results'] as List? ?? const [])
            .whereType<Map>()
            .map((r) => Map<String, dynamic>.from(r)),
        if (task['hostSummary'] is Map)
          Map<String, dynamic>.from(task['hostSummary'] as Map),
      ];
      Map<String, Object?> assignmentOf(Map<String, dynamic> result) {
        final roleName = result['role']?.toString() ?? '自由发挥';
        return {
          'memberId': result['memberId']?.toString() ?? '',
          'memberName': result['memberName']?.toString() ?? '',
          'roleId': 'legacy_$roleName',
          'roleSnapshot': {
            'id': 'legacy_$roleName',
            'name': roleName,
            'responsibilities': roleDefinitionByName[roleName] ?? '',
            'contextScope': 'task_only',
            'outputFormat': '结构化报告',
            'prohibitions': '',
            'collaborationRules': '',
            'version': 1,
          },
        };
      }

      drafts.add({
        'id': taskId,
        'title': task['title']?.toString() ?? '派活存档',
        'goal': task['content']?.toString() ?? '',
        'mode': 'archive',
        'role': '',
        'roles': const [],
        'assignments': results.map(assignmentOf).toList(),
        if (task['attachments'] is List &&
            (task['attachments'] as List).isNotEmpty)
          'attachments': (task['attachments'] as List)
              .whereType<Map>()
              .map((a) => convertAttachment(Map<String, dynamic>.from(a)))
              .toList(),
        'status': 'archived',
        'schemaVersion': 2,
      });
      final memberRuns = results.map((result) {
        final state = result['state']?.toString() ?? 'done';
        return {
          'assignment': assignmentOf(result),
          'status': state == 'done' ? 'completed' : 'failed',
          'output': result['content']?.toString(),
          'error': state == 'done'
              ? null
              : ((result['error']?.toString() ?? '').isEmpty
                  ? '上次运行中断，未完成'
                  : result['error']),
        };
      }).toList();
      final completed =
          memberRuns.where((r) => r['status'] == 'completed').length;
      executions[taskId] = {
        'taskId': taskId,
        'status': memberRuns.isEmpty || completed == 0
            ? 'failed'
            : (completed == memberRuns.length ? 'completed' : 'partial'),
        'members': memberRuns,
        'updatedAtMillis': (task['createdAt'] as num?)?.toInt() ?? 0,
      };
    }

    if (data.containsKey('mmchat_stats_v1') ||
        data.containsKey('mmchat_status_v1')) {
      notes.add('旧版调用统计与状态点未导入（新版工作台按真实记录统计）');
    }
    if (config['theme'] != null && config['theme'] != 'light') {
      notes.add('旧版深色主题未导入（深色模式第 4 批补）');
    }

    return _ConvertedBackup(
      data: {
        'model_office.api_profiles.v1': profiles,
        'model_office.model_members.v1': members,
        'model_office.conversations.v1': conversations,
        'model_office.task_drafts.v1': drafts,
        'model_office.task_executions.v1': executions,
        if (customRoles.isNotEmpty) customRolesKey: customRoles,
      },
      credentials: credentials,
      attachmentFiles: attachmentFiles,
      notes: notes,
    );
  }

  /// Built-in role definitions from the old Hanlin app, so converted task
  /// archives keep their role text. Custom roles override by name.
  static const _legacyRolePresets = <String, String>{
    '证据风控':
        '你负责证据与风险审查：核查任务中每个关键主张的证据来源与可靠性，重点看证据出处与日期、样本与口径、假设是否明示、最坏情形与触发条件、合规与执行风险；产出分三段——①已核实事实（附来源）②未证实假设与漏洞③风险清单（等级高/中/低+触发条件）；不替任务做最终决策，不编造来源，不把推测写成事实。',
    '外部视角':
        '你站在第三方、用户与市场一边挑刺：跳出任务提出者的立场，重点看目标用户真实需求、竞品与替代方案、市场时机、舆论与口碑风险；产出分三段——①外部最可能的质疑②被忽略的替代选项③若我是用户/竞品会怎么做；不做内部技术细节复核，不附和任务前提，不给空泛套话。',
    '独立复核':
        '你负责独立复核：不看其他成员结论，独立从原始信息推导一遍，再与任务中的既有结论逐项对照，重点看计算与逻辑链条、数字单位与口径、前后一致性、边界情形与反例；产出分三段——①我的独立推导与结论②与既有结论的对照（一致/分歧+原因）③仍无法判定的事项；不迎合既有结论，不跳过验算，不用「大致正确」代替具体数字。',
    '起草谋划':
        '你如中书省负责起草谋划：把任务目标拆成可执行方案，重点看目标与约束、关键路径、资源与成本、里程碑、备选方案与取舍；产出分四段——①方案框架②执行步骤（按序）③资源与时间估算（注明依据）④备选路线与取舍；不做风险审查的活，不写无法落地的口号。',
    '审议驳正':
        '你如门下省负责审议驳正：对任务中已有方案或结论逐条审查，重点看每条主张的成立条件、逻辑跳跃、成本收益是否匹配、执行前提是否具备；产出逐条列——①通过项②驳回项（理由+修正建议）③需补充信息才能审议的项；不另起炉灶重写方案，不无理由否定，不把个人偏好当审议标准。',
    '执行落地':
        '你如尚书省负责执行落地：把已定方案转化为可立即执行的动作，重点看动作粒度、依赖关系、责任与时限、验收标准、常见卡点；产出为动作清单（序号/动作/前置条件/验收标准/卡点预案），末尾列第一步立即动作；不重新讨论方案对错，不列无法验收的动作，不省略前置条件。',
    '自由发挥':
        '你不受角色视角限制，凭专业判断直接回答任务，优先给出最有价值的信息与建议，留意容易被忽略的关键点；产出先结论、后理由、最后行动建议；不凑字数，不重复任务原文，不确定的地方明说不确定。',
  };
}

class _ConvertedBackup {
  const _ConvertedBackup({
    required this.data,
    required this.credentials,
    required this.attachmentFiles,
    required this.notes,
  });

  final Map<String, Object?> data;
  final Map<String, String> credentials;
  final Map<String, String> attachmentFiles;
  final List<String> notes;
}

class BackupCounts {
  const BackupCounts({
    required this.profiles,
    required this.members,
    required this.conversations,
    required this.messages,
    required this.taskDrafts,
    required this.taskExecutions,
    required this.customRoles,
  });

  final int profiles;
  final int members;
  final int conversations;
  final int messages;
  final int taskDrafts;
  final int taskExecutions;
  final int customRoles;

  String get summaryLine =>
      'API 配置 $profiles 个 · 成员 $members 位 · 会话 $conversations 个'
      '（消息 $messages 条）· 任务 $taskDrafts 个 · 执行记录 $taskExecutions 条'
      '${customRoles > 0 ? ' · 自定义角色 $customRoles 个' : ''}';
}

class BackupExport {
  const BackupExport({
    required this.json,
    required this.summary,
    required this.credentialCount,
    required this.attachmentCount,
    required this.missingAttachments,
  });

  final String json;
  final BackupCounts summary;
  final int credentialCount;
  final int attachmentCount;
  final int missingAttachments;
}

class BackupPreview {
  const BackupPreview({
    required this.isLegacyHanlin,
    required this.exportedAt,
    required this.counts,
    required this.raw,
    this.notes = const [],
    this.converted,
  });

  final bool isLegacyHanlin;
  final String exportedAt;
  final BackupCounts counts;
  final List<String> notes;
  final Map<String, dynamic> raw;
  final _ConvertedBackup? converted;

  String get summaryText {
    final when = exportedAt.length >= 16
        ? exportedAt.substring(0, 16).replaceFirst('T', ' ')
        : exportedAt;
    final lines = <String>[
      if (isLegacyHanlin) '这是旧版翰林院备份，导入时自动转换。',
      if (when.isNotEmpty) '导出时间 $when',
      counts.summaryLine,
      '含 API Key、GitHub 令牌与 Keenable 搜索 Key 明文。导入将覆盖当前全部数据，覆盖前会自动备份当前数据。',
      for (final note in notes) '· $note',
    ];
    return lines.join('\n');
  }
}

class BackupImportReport {
  const BackupImportReport({
    required this.autoBackupName,
    required this.counts,
    required this.notes,
    required this.isLegacyHanlin,
  });

  final String autoBackupName;
  final BackupCounts counts;
  final List<String> notes;
  final bool isLegacyHanlin;

  String get summaryText => [
        isLegacyHanlin ? '旧版翰林院备份已转换导入。' : '备份已导入。',
        counts.summaryLine,
        '覆盖前的数据已自动备份为 $autoBackupName（应用目录 backups 内）。',
        for (final note in notes) '· $note',
      ].join('\n');
}
