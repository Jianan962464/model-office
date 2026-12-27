import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:model_office/core/api/openai_compatible_client.dart';

void main() {
  test('fetchModels returns only unique models exposed by the supplied key',
      () async {
    late String authorization;
    final client = OpenAICompatibleClient(client: MockClient((request) async {
      authorization = request.headers['Authorization']!;
      expect(request.url.path, '/v1/models');
      return http.Response(
          jsonEncode({
            'data': [
              {'id': 'model-z'},
              {'id': 'model-a'},
              {'id': 'model-z'},
              {'name': 'missing-id'},
              null,
            ],
          }),
          200);
    }));

    final models = await client.fetchModels(
        baseUrl: 'https://api.example.com/v1/', apiKey: 'secret-test-key');

    expect(authorization, 'Bearer secret-test-key');
    expect(models.map((model) => model.id).toList(), ['model-a', 'model-z']);
    client.close();
  });

  test('connection test validates the API models endpoint', () async {
    final client = OpenAICompatibleClient(client: MockClient((request) async {
      expect(request.method, 'GET');
      return http.Response(
          jsonEncode({
            'data': [
              {'id': 'available-model'}
            ]
          }),
          200);
    }));

    expect(
        await client.testConnection(
            baseUrl: 'https://api.example.com/v1', apiKey: 'key'),
        1);
    client.close();
  });

  test('model test performs a real chat completion request', () async {
    final client = OpenAICompatibleClient(client: MockClient((request) async {
      expect(request.method, 'POST');
      expect(request.url.path, '/v1/chat/completions');
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      expect(body['model'], 'available-model');
      expect(body['max_tokens'], 8);
      expect(body['messages'], isA<List>());
      return http.Response(
          jsonEncode({
            'id': 'completion-test',
            'choices': [
              {
                'message': {'content': 'OK'}
              }
            ]
          }),
          200);
    }));

    await expectLater(
      client.testModel(
          baseUrl: 'https://api.example.com/v1',
          apiKey: 'key',
          modelId: 'available-model'),
      completes,
    );
    client.close();
  });

  test('chatCompletion returns model text and rejects empty responses',
      () async {
    http.Request? capturedRequest;
    final client = OpenAICompatibleClient(client: MockClient((request) async {
      capturedRequest = request;
      return http.Response.bytes(
        utf8.encode(jsonEncode({
          'choices': [
            {
              'message': {'content': '  已完成分析。  '}
            }
          ],
        })),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    }));

    final answer = await client.chatCompletion(
      baseUrl: 'https://api.example.com/v1',
      apiKey: 'key',
      modelId: 'research-model',
      messages: const [
        {'role': 'user', 'content': '请分析这份材料'},
      ],
      maxTokens: 1200,
      temperature: 0.2,
    );
    expect(answer, '已完成分析。');
    expect(capturedRequest, isNotNull);
    expect(capturedRequest!.method, 'POST');
    expect(capturedRequest!.url.path, '/v1/chat/completions');
    final payload = jsonDecode(capturedRequest!.body) as Map<String, dynamic>;
    expect(payload['model'], 'research-model');
    expect(payload['messages'], hasLength(1));
    expect(payload['messages'][0]['role'], 'user');
    expect(payload['messages'][0]['content'], '请分析这份材料');
    expect(payload['max_tokens'], 1200);
    expect(payload['temperature'], 0.2);
    client.close();

    final emptyClient =
        OpenAICompatibleClient(client: MockClient((request) async {
      return http.Response(jsonEncode({'choices': []}), 200);
    }));
    await expectLater(
      emptyClient.chatCompletion(
        baseUrl: 'https://api.example.com/v1',
        apiKey: 'key',
        modelId: 'research-model',
        messages: const [
          {'role': 'user', 'content': 'hello'}
        ],
      ),
      throwsA(isA<ApiRequestFailure>()
          .having((error) => error.code, 'code', 'empty_completion')),
    );
    emptyClient.close();
  });

  test('unauthorized responses return a sanitized credential error', () async {
    final client = OpenAICompatibleClient(client: MockClient((request) async {
      return http.Response(
          jsonEncode({
            'error': {'message': 'invalid key'}
          }),
          401);
    }));

    await expectLater(
      client.fetchModels(
          baseUrl: 'https://api.example.com/v1', apiKey: 'secret'),
      throwsA(isA<ApiRequestFailure>()
          .having((error) => error.code, 'code', 'authentication_failed')),
    );
    client.close();
  });
}
