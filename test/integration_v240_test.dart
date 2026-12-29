import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:model_office/core/api/openai_compatible_client.dart';
import 'package:model_office/core/theme/app_theme.dart';
import 'package:model_office/data/conversation_repository.dart';
import 'package:model_office/data/model_member_repository.dart';
import 'package:model_office/data/role_preset_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('streaming SSE parses deltas and returns full text', () async {
    final client = OpenAICompatibleClient(
        client: MockClient.streaming((request, body) async {
      final payload = jsonDecode(await body.bytesToString());
      expect(payload['stream'], isTrue);
      final sse = [
        'data: {"choices":[{"delta":{"content":"你"}}]}',
        'data: {"choices":[{"delta":{"reasoning_content":"思考"}}]}',
        'data: {"choices":[{"delta":{"content":"好"}}]}',
        'data: [DONE]',
        '',
      ].join('\n');
      return http.StreamedResponse(Stream.value(utf8.encode(sse)), 200,
          headers: {'content-type': 'text/event-stream'});
    }));
    final deltas = <String>[];
    final text = await client.chatCompletionStream(
      baseUrl: 'https://api.example.com/v1',
      apiKey: 'key',
      modelId: 'm',
      messages: const [
        {'role': 'user', 'content': 'hi'}
      ],
      onDelta: deltas.add,
    );
    expect(deltas, ['你', '思考', '好']);
    expect(text, '你思考好');
    client.close();
  });

  test('empty stream throws so caller can fall back honestly', () async {
    final client = OpenAICompatibleClient(
        client: MockClient.streaming((request, body) async {
      return http.StreamedResponse(
          Stream.value(utf8.encode('data: [DONE]\n')), 200);
    }));
    await expectLater(
      client.chatCompletionStream(
        baseUrl: 'https://api.example.com/v1',
        apiKey: 'key',
        modelId: 'm',
        messages: const [
          {'role': 'user', 'content': 'hi'}
        ],
        onDelta: (_) {},
      ),
      throwsA(isA<ApiRequestFailure>()),
    );
    client.close();
  });

  test('clearMessages keeps conversation and roster; host settings persist',
      () async {
    final repo = ConversationRepository();
    final group = await repo.createGroup(title: '群', memberIds: ['m1', 'm2']);
    await repo.appendMessage(
        group.id,
        ChatMessage(
            id: 'x',
            senderId: 'm1',
            senderName: 'm1',
            content: 'hi',
            createdAtMillis: 1));
    await repo.updateHostSettings(group.id,
        hostMemberId: 'm2', hostSummaryEnabled: true);
    final cleared = await repo.clearMessages(group.id);
    expect(cleared!.messages, isEmpty);
    expect(cleared.memberIds, ['m1', 'm2']);
    expect(cleared.hostMemberId, 'm2');
    expect(cleared.hostSummaryEnabled, isTrue);
    final reloaded = await ConversationRepository().loadConversation(group.id);
    expect(reloaded!.hostMemberId, 'm2');
    // Dissolving the last group works.
    await repo.deleteConversation(group.id);
    expect(await repo.loadConversations(), isEmpty);
  });

  test('member enabled round-trips and defaults true for legacy json', () {
    const member = ModelMemberConfig(
        id: 'm1',
        name: '001',
        modelId: 'model',
        apiProfileId: 'p1',
        apiProfileName: 'P',
        enabled: false);
    final restored =
        ModelMemberConfig.fromJson(Map<String, dynamic>.from(member.toJson()));
    expect(restored.enabled, isFalse);
    final legacy = ModelMemberConfig.fromJson(const {
      'id': 'm2',
      'name': '002',
      'modelId': 'model',
      'apiProfileId': 'p1',
      'apiProfileName': 'P',
    });
    expect(legacy.enabled, isTrue);
  });

  test('role presets ported and custom roles persist', () async {
    expect(kRolePresets.length, 7);
    expect(kRolePresets.first.name, '证据风控');
    expect(kRolePresets.first.definition, contains('证据'));
    final repo = RolePresetRepository();
    await repo.saveCustomRole(
        const RolePreset('', '法务审查', '你负责法务审查：逐条核对条款。', isCustom: true));
    final all = await repo.loadAllRoles();
    expect(all.length, 8);
    expect(all.last.name, '法务审查');
    await repo.deleteCustomRole(all.last.id);
    expect((await repo.loadCustomRoles()), isEmpty);
  });

  test('appearance labels and dark palette flip', () {
    expect(appearanceLabel(ThemeMode.light), '浅色');
    expect(appearanceLabel(ThemeMode.dark), '深色');
    expect(appearanceLabel(ThemeMode.system), '跟随系统');
    buildAppTheme(Brightness.dark);
    expect(isDarkMode, isTrue);
    expect(canvas, const Color(0xFF10141C));
    buildAppTheme(Brightness.light);
    expect(isDarkMode, isFalse);
  });
}
