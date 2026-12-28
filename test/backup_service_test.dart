import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:model_office/core/storage/secure_credential_store.dart';
import 'package:model_office/data/backup_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory docs;
  late BackupService service;

  setUp(() async {
    docs = await Directory.systemTemp.createTemp('hanlin_backup_test');
    service = BackupService(documentsDir: () async => docs);
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  tearDown(() async {
    if (await docs.exists()) await docs.delete(recursive: true);
  });

  test('export then import round-trips data, keys and attachment files',
      () async {
    final image = File('${docs.path}/photo.jpg')
      ..writeAsBytesSync([1, 2, 3, 4]);
    SharedPreferences.setMockInitialValues({
      'model_office.api_profiles.v1': jsonEncode([
        {
          'id': 'p1',
          'name': 'DL',
          'vendor': 'dl.new',
          'baseUrl': 'https://api.dl.new/v1',
          'availableModels': ['m1'],
          'defaultModel': 'm1',
        }
      ]),
      'model_office.model_members.v1': jsonEncode([
        {
          'id': 'mem1',
          'name': '001',
          'modelId': 'm1',
          'apiProfileId': 'p1',
          'apiProfileName': 'DL',
          'hasApiKeyOverride': false,
        }
      ]),
      'model_office.conversations.v1': jsonEncode([
        {
          'id': 'single_mem1',
          'type': 'single',
          'title': '001',
          'memberIds': ['mem1'],
          'messages': [
            {
              'id': 'msg1',
              'senderId': 'user',
              'senderName': '我',
              'content': '看图',
              'createdAtMillis': 1000,
              'isError': false,
              'isHostSummary': false,
              'attachments': [
                {
                  'name': 'photo.jpg',
                  'mime': 'image/jpeg',
                  'isImage': true,
                  'path': image.path,
                }
              ],
            }
          ],
          'createdAtMillis': 1000,
          'updatedAtMillis': 1000,
        }
      ]),
    });
    FlutterSecureStorage.setMockInitialValues(
        {'model_office.api_profile.p1': 'secret-key'});

    final exported = await service.buildBackup();
    expect(exported.summary.profiles, 1);
    expect(exported.summary.members, 1);
    expect(exported.summary.messages, 1);
    expect(exported.credentialCount, 1);
    expect(exported.attachmentCount, 1);
    expect(exported.missingAttachments, 0);

    // Wipe everything, then restore from the backup file alone.
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    await image.delete();

    final preview = service.parseBackup(exported.json);
    expect(preview.isLegacyHanlin, isFalse);
    final report = await service.applyBackup(preview);
    expect(report.counts.members, 1);

    final prefs = await SharedPreferences.getInstance();
    final conversations =
        jsonDecode(prefs.getString('model_office.conversations.v1')!) as List;
    final restoredPath = (((conversations.single as Map)['messages'] as List)
        .single as Map)['attachments'][0]['path'] as String;
    expect(restoredPath, isNot(image.path));
    expect(await File(restoredPath).readAsBytes(), [1, 2, 3, 4]);
    expect(await SecureCredentialStore().readApiKey('p1'), 'secret-key');

    // The automatic pre-import backup was written.
    final backups = Directory('${docs.path}/backups');
    expect(await backups.exists(), isTrue);
    expect((await backups.list().toList()).length, 1);
    expect(report.autoBackupName, startsWith('hanlin-auto-backup-'));
  });

  test('legacy Hanlin backup converts providers, members, chats and tasks',
      () async {
    final legacy = jsonEncode({
      'app': 'hanlin',
      'format': 1,
      'exportedAt': '2026-12-28T22:00:00.000',
      'data': {
        'mmchat_config_v1': {
          'theme': 'dark',
          'hostSummaryEnabled': true,
          'host': {
            'id': 'host',
            'name': '奈雪',
            'providerId': 'amd',
            'model': 'Qwen3.8-27B',
            'independentKey': '',
            'customBaseUrl': '',
          },
          'providers': {
            'amd': {
              'id': 'amd',
              'name': 'AMD Token Factory',
              'baseUrl': 'https://developer.amd.com.cn/radeon/api/v1',
              'apiKey': 'amd-key',
              'modelPresets': ['Qwen3.8-27B'],
              'isCustom': false,
            },
            'gone': {
              'id': 'gone',
              'name': '已删除',
              'baseUrl': 'https://example.com/v1',
              'apiKey': 'gone-key',
              'modelPresets': <String>[],
              'isCustom': false,
            },
          },
          'deletedProviders': ['gone'],
          'members': [
            {
              'id': 'm1',
              'name': '001',
              'providerId': 'amd',
              'model': 'DeepSeek-V4.1-Flash',
              'enabled': true,
              'independentKey': 'own-key',
              'customBaseUrl': '',
            },
            {
              'id': 'm2',
              'name': '002',
              'providerId': 'custom',
              'model': 'some-model',
              'enabled': false,
              'independentKey': 'custom-key',
              'customBaseUrl': 'https://custom.example/v1',
            },
            {
              'id': 'm3',
              'name': '孤儿',
              'providerId': 'gone',
              'model': 'x',
              'enabled': true,
              'independentKey': '',
              'customBaseUrl': '',
            },
          ],
        },
        'mmchat_dm_msgs_v1': {
          'm1': [
            {
              'id': 'd1',
              'role': 'user',
              'senderId': 'user',
              'senderName': '我',
              'content': '你好',
              'state': 'done',
              'error': '',
              'ts': 1000,
              'attachments': <Object?>[],
            },
            {
              'id': 'd2',
              'role': 'assistant',
              'senderId': 'm1',
              'senderName': '001',
              'content': '你好呀',
              'state': 'done',
              'error': '',
              'ts': 2000,
              'attachments': <Object?>[],
              'quote': {'msgId': 'd1', 'senderName': '我', 'excerpt': '你好'},
            },
          ],
        },
        'mmchat_groups_v1': [
          {
            'id': 'g1',
            'name': '讨论组',
            'memberIds': <String>[],
            'createdAt': 500,
            'msgs': [
              {
                'id': 'gmsg1',
                'role': 'assistant',
                'senderId': 'm2',
                'senderName': '002',
                'content': '',
                'state': 'error',
                'error': '调用失败',
                'ts': 3000,
                'attachments': [
                  {
                    'name': '图.png',
                    'mime': 'image/png',
                    'isImage': true,
                    'dataBase64': base64Encode([9, 8, 7]),
                    'textContent': '',
                  }
                ],
              },
            ],
          }
        ],
        'mmchat_tasks_v1': [
          {
            'id': 't1',
            'title': '派活一',
            'content': '做件事',
            'createdAt': 4000,
            'running': false,
            'results': [
              {
                'memberId': 'm1',
                'memberName': '001',
                'role': '证据风控',
                'state': 'done',
                'content': '结论',
                'error': '',
                'startedAt': 4000,
                'finishedAt': 5000,
              }
            ],
            'hostSummary': null,
            'attachments': <Object?>[],
          }
        ],
        'mmchat_custom_roles_v1': [
          {'id': 'r1', 'name': '我的角色', 'definition': '一段定义'}
        ],
        'mmchat_fetched_models_v1': {
          'amd': ['Qwen3.8-27B', 'GLM-5.3-Flash']
        },
      },
    });

    final preview = service.parseBackup(legacy);
    expect(preview.isLegacyHanlin, isTrue);
    // amd + m2 custom profile; deleted provider dropped.
    expect(preview.counts.profiles, 2);
    // m1, m2 and host; orphan m3 skipped.
    expect(preview.counts.members, 3);
    expect(preview.counts.conversations, 2);
    expect(preview.counts.messages, 3);
    expect(preview.counts.taskDrafts, 1);
    expect(preview.counts.customRoles, 1);
    expect(preview.notes.join(), contains('孤儿'));
    expect(preview.notes.join(), contains('禁用'));

    final report = await service.applyBackup(preview);
    expect(report.isLegacyHanlin, isTrue);

    final prefs = await SharedPreferences.getInstance();
    final members =
        jsonDecode(prefs.getString('model_office.model_members.v1')!) as List;
    final m1 = members.firstWhere((m) => (m as Map)['id'] == 'm1') as Map;
    expect(m1['hasApiKeyOverride'], isTrue);
    final store = SecureCredentialStore();
    expect(await store.readApiKey('amd'), 'amd-key');
    expect(await store.readMemberApiKey('m1'), 'own-key');
    expect(await store.readApiKey('custom_m2'), 'custom-key');
    expect(await store.readApiKey('gone'), isNull);

    final conversations =
        jsonDecode(prefs.getString('model_office.conversations.v1')!) as List;
    final group =
        conversations.firstWhere((c) => (c as Map)['id'] == 'g1') as Map;
    // Empty roster in legacy means all enabled members (+ host).
    expect(group['memberIds'], containsAll(['m1', 'host']));
    final groupMessage = (group['messages'] as List).single as Map;
    expect(groupMessage['isError'], isTrue);
    expect(groupMessage['content'], '调用失败');
    final restoredImage = (groupMessage['attachments'] as List).single as Map;
    expect(
        await File(restoredImage['path'] as String).readAsBytes(), [9, 8, 7]);

    final executions =
        jsonDecode(prefs.getString('model_office.task_executions.v1')!) as Map;
    final snapshot = executions['t1'] as Map;
    expect(snapshot['status'], 'completed');
    final run = (snapshot['members'] as List).single as Map;
    expect(run['output'], '结论');
    expect(
        ((run['assignment'] as Map)['roleSnapshot'] as Map)['responsibilities'],
        contains('证据与风险审查'));

    final roles =
        jsonDecode(prefs.getString(BackupService.customRolesKey)!) as List;
    expect((roles.single as Map)['name'], '我的角色');
  });

  test('parse rejects foreign and newer backups', () {
    expect(
        () => service.parseBackup('not json'), throwsA(isA<FormatException>()));
    expect(() => service.parseBackup(jsonEncode({'app': 'other', 'data': {}})),
        throwsA(isA<FormatException>()));
    expect(
        () => service.parseBackup(
            jsonEncode({'app': 'hanlin', 'format': 99, 'data': {}})),
        throwsA(isA<FormatException>()));
  });
}
