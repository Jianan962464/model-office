import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:model_office/core/api/keenable_client.dart';
import 'package:model_office/data/conversation_repository.dart';
import 'package:model_office/data/task_draft_repository.dart';
import 'package:model_office/features/tasks/task_context_resolver.dart';

void main() {
  group('KeenableClient', () {
    test('search posts query with X-API-Key and parses sources', () async {
      late http.Request seen;
      final client = KeenableClient(
        apiKey: 'keen-test',
        client: MockClient((request) async {
          seen = request;
          return http.Response(
              jsonEncode({
                'query': 'flutter',
                'mode': 'realtime',
                'results': [
                  {
                    'title': 'Flutter docs',
                    'url': 'https://docs.flutter.dev',
                    'snippet': 'Official docs',
                    'published_at': '2026-12-01T00:00:00Z',
                  },
                  {
                    'title': 'Fallback desc',
                    'url': 'https://example.com',
                    'description': 'from description',
                  },
                  {'title': 'No url dropped'},
                ],
              }),
              200);
        }),
      );
      final results = await client.search('flutter');
      expect(seen.method, 'POST');
      expect(seen.url.toString(), 'https://api.keenable.ai/v1/search');
      expect(seen.headers['X-API-Key'], 'keen-test');
      // Header values must be latin-1; a Chinese title throws before send.
      expect(seen.headers['X-Keenable-Title'], 'Hanlinyuan');
      expect(jsonDecode(seen.body)['query'], 'flutter');
      expect(results.length, 2);
      expect(results.first.snippet, 'Official docs');
      expect(results.last.snippet, 'from description');
      final context = buildWebSearchContext('flutter', results);
      expect(context, contains('https://docs.flutter.dev'));
      expect(context, contains('不要编造'));
    });

    test('402 quota and 401 key errors are plain, no key leak', () async {
      for (final (status, needle) in [(402, '额度'), (401, 'Key 无效')]) {
        final client = KeenableClient(
          apiKey: 'keen-secret-value',
          client: MockClient((_) async =>
              http.Response(jsonEncode({'message': 'nope'}), status)),
        );
        await expectLater(
          client.search('x'),
          throwsA(isA<KeenableFailure>()
              .having((e) => e.message, 'message', contains(needle))
              .having((e) => e.message, 'message',
                  isNot(contains('keen-secret-value')))),
        );
      }
    });

    test('network failures distinguish permission, DNS and offline', () async {
      final cases = <(Object, String)>[
        (
          const SocketException('Permission denied',
              osError: OSError('Permission denied', 13)),
          '缺少联网权限'
        ),
        (
          const SocketException('Failed host lookup: api.keenable.ai'),
          '域名解析失败'
        ),
        (
          const SocketException('Network is unreachable',
              osError: OSError('Network is unreachable', 101)),
          '网络不可达'
        ),
      ];
      for (final (error, needle) in cases) {
        final client = KeenableClient(
          apiKey: 'k',
          client: MockClient((_) async => throw error),
        );
        await expectLater(
          client.search('x'),
          throwsA(isA<KeenableFailure>()
              .having((e) => e.message, 'm', contains(needle))),
        );
      }
    });

    test('empty key and empty query fail before network', () async {
      await expectLater(
          KeenableClient(apiKey: ' ').search('x'),
          throwsA(isA<KeenableFailure>()
              .having((e) => e.message, 'm', contains('未配置'))));
      await expectLater(
          KeenableClient(apiKey: 'k').search('  '),
          throwsA(isA<KeenableFailure>()
              .having((e) => e.message, 'm', contains('为空'))));
    });
  });

  group('web search opt-in persistence', () {
    test('conversation flag and search note round-trip, old JSON defaults', () {
      final conv = Conversation.fromJson({
        'id': 'g1',
        'type': 'group',
        'title': 't',
        'memberIds': ['m1'],
        'messages': [
          {
            'id': 's1',
            'senderId': 'system',
            'senderName': '联网搜索',
            'content': '已联网搜索',
            'createdAtMillis': 1,
            'searchSources': ['标题\nhttps://example.com'],
            'searchContext': '【联网搜索结果】',
          }
        ],
        'createdAtMillis': 1,
        'updatedAtMillis': 1,
        'webSearchEnabled': true,
      });
      expect(conv.webSearchEnabled, isTrue);
      expect(conv.messages.single.searchSources.single,
          contains('https://example.com'));
      final restored =
          Conversation.fromJson(Map<String, dynamic>.from(conv.toJson()));
      expect(restored.webSearchEnabled, isTrue);
      expect(restored.messages.single.searchContext, contains('联网搜索'));
      final legacy = Conversation.fromJson({
        'id': 'g2',
        'type': 'group',
        'title': 't',
        'memberIds': <String>[],
        'messages': <Object?>[],
        'createdAtMillis': 1,
        'updatedAtMillis': 1,
      });
      expect(legacy.webSearchEnabled, isFalse);
    });

    test('task flag round-trips and web_search reaches task_only roles', () {
      const draft = TaskDraftRecord(
          id: 't1',
          title: 't',
          goal: 'g',
          mode: TaskExecutionMode.parallel,
          role: '研究分析',
          webSearchEnabled: true);
      final restored =
          TaskDraftRecord.fromJson(Map<String, dynamic>.from(draft.toJson()));
      expect(restored.webSearchEnabled, isTrue);
      final resolved =
          TaskContextResolver.resolve(scope: 'task_only', available: const [
        TaskContextItem(id: 'task_goal', kind: 'task_goal', content: 'g'),
        TaskContextItem(id: 'web_search', kind: 'web_search', content: 's'),
        TaskContextItem(id: 'x', kind: 'shared_source', content: 'hidden'),
      ]);
      expect(resolved.map((i) => i.kind), ['task_goal', 'web_search']);
    });
  });
}
