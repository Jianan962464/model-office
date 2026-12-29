import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

class ModelOption {
  const ModelOption({required this.id});
  final String id;
}

class ApiRequestFailure implements Exception {
  const ApiRequestFailure(
      {required this.code, required this.message, required this.retryable});
  final String code;
  final String message;
  final bool retryable;

  @override
  String toString() => message;
}

class OpenAICompatibleClient {
  OpenAICompatibleClient(
      {http.Client? client, this.timeout = const Duration(seconds: 25)})
      : _client = client ?? http.Client();

  final http.Client _client;
  final Duration timeout;

  Future<int> testConnection(
      {required String baseUrl, required String apiKey}) async {
    final models = await fetchModels(baseUrl: baseUrl, apiKey: apiKey);
    return models.length;
  }

  Future<List<ModelOption>> fetchModels(
      {required String baseUrl, required String apiKey}) async {
    final uri = _endpoint(baseUrl, 'models');
    final response = await _send(
      () => _client.get(uri, headers: _headers(apiKey)).timeout(timeout),
      apiKey,
    );
    final body =
        _decode(utf8.decode(response.bodyBytes), response.statusCode, apiKey);
    final data = body['data'];
    if (data is! List) {
      throw const ApiRequestFailure(
          code: 'invalid_response',
          message: '供应商返回的数据格式不正确，未找到模型列表。',
          retryable: false);
    }
    final unique = <String>{};
    final models = <ModelOption>[];
    for (final item in data) {
      if (item is! Map) continue;
      final id = item['id'];
      if (id is String && id.trim().isNotEmpty && unique.add(id.trim())) {
        models.add(ModelOption(id: id.trim()));
      }
    }
    models.sort((a, b) => a.id.toLowerCase().compareTo(b.id.toLowerCase()));
    return models;
  }

  Future<void> testModel({
    required String baseUrl,
    required String apiKey,
    required String modelId,
  }) async {
    await chatCompletion(
      baseUrl: baseUrl,
      apiKey: apiKey,
      modelId: modelId,
      messages: const [
        {'role': 'user', 'content': 'Reply with OK.'},
      ],
      maxTokens: 1024,
      temperature: 0,
    );
  }

  Future<String> chatCompletion({
    required String baseUrl,
    required String apiKey,
    required String modelId,
    required List<Map<String, Object?>> messages,
    int? maxTokens,
    double? temperature,
  }) async {
    if (modelId.trim().isEmpty) {
      throw const ApiRequestFailure(
          code: 'model_required', message: '请先选择模型。', retryable: false);
    }
    if (messages.isEmpty) {
      throw const ApiRequestFailure(
          code: 'messages_required', message: '至少需要一条对话消息。', retryable: false);
    }
    var attemptTokens = maxTokens;
    for (var attempt = 0; attempt < 2; attempt++) {
      final payload = <String, Object?>{
        'model': modelId.trim(),
        'messages': messages,
        if (attemptTokens != null) 'max_tokens': attemptTokens,
        if (temperature != null) 'temperature': temperature,
      };
      final response = await _send(
        () => _client
            .post(
              _endpoint(baseUrl, 'chat/completions'),
              headers: _headers(apiKey),
              body: jsonEncode(payload),
            )
            .timeout(timeout),
        apiKey,
      );
      final body =
          _decode(utf8.decode(response.bodyBytes), response.statusCode, apiKey);
      final choices = body['choices'];
      if (choices is! List || choices.isEmpty || choices.first is! Map) {
        throw ApiRequestFailure(
          code: 'empty_completion',
          message: '模型请求成功，但供应商没有返回有效的回答内容。（返回字段：${body.keys.join(', ')}）',
          retryable: false,
        );
      }
      final choice = choices.first as Map;
      final finishReason = choice['finish_reason']?.toString();
      final message = choice['message'];
      if (message is! Map) {
        throw ApiRequestFailure(
          code: 'invalid_completion',
          message:
              '模型返回格式不正确，未找到回答消息。（finish_reason=$finishReason，choice 字段：${choice.keys.join(', ')}）',
          retryable: false,
        );
      }
      final text = _extractText(message['content']) ??
          _extractText(message['reasoning_content']) ??
          _extractText(message['reasoning']);
      if (text != null) return text;
      // Thinking models may spend the whole budget on reasoning and return
      // empty content with finish_reason=length; retry once with more room.
      if (finishReason == 'length' && attempt == 0) {
        final current = attemptTokens ?? 1024;
        attemptTokens = current * 4 > 8192 ? 8192 : current * 4;
        if (attemptTokens > current) continue;
      }
      throw ApiRequestFailure(
        code: 'empty_completion',
        message:
            '模型没有返回文本内容。（finish_reason=$finishReason，message 字段：${message.keys.join(', ')}）',
        retryable: finishReason == 'length',
      );
    }
    throw const ApiRequestFailure(
      code: 'empty_completion',
      message: '模型没有返回文本内容。',
      retryable: false,
    );
  }

  /// Streaming chat completion over SSE. Calls [onDelta] with each
  /// incremental text piece and returns the full text. Throws
  /// [ApiRequestFailure] when the provider rejects streaming or the
  /// stream yields no text, so callers can fall back to [chatCompletion]
  /// and say so honestly.
  Future<String> chatCompletionStream({
    required String baseUrl,
    required String apiKey,
    required String modelId,
    required List<Map<String, Object?>> messages,
    required void Function(String delta) onDelta,
    int? maxTokens,
    double? temperature,
  }) async {
    if (modelId.trim().isEmpty) {
      throw const ApiRequestFailure(
          code: 'model_required', message: '请先选择模型。', retryable: false);
    }
    final payload = <String, Object?>{
      'model': modelId.trim(),
      'messages': messages,
      'stream': true,
      if (maxTokens != null) 'max_tokens': maxTokens,
      if (temperature != null) 'temperature': temperature,
    };
    final request = http.Request('POST', _endpoint(baseUrl, 'chat/completions'))
      ..headers.addAll(_headers(apiKey))
      ..headers['Accept'] = 'text/event-stream'
      ..body = jsonEncode(payload);
    http.StreamedResponse response;
    try {
      response = await _client.send(request).timeout(timeout);
    } on TimeoutException {
      throw const ApiRequestFailure(
          code: 'timeout', message: '连接超时，请检查网络或稍后重试。', retryable: true);
    } on http.ClientException {
      throw const ApiRequestFailure(
          code: 'network_error',
          message: '网络连接失败，请检查 Base URL 与网络状态。',
          retryable: true);
    } on SocketException {
      throw const ApiRequestFailure(
          code: 'network_error',
          message: '网络连接失败，请检查 Base URL 与网络状态。',
          retryable: true);
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final body = await response.stream.bytesToString();
      _throwHttpFailure(http.Response(body, response.statusCode), apiKey);
    }
    final buffer = StringBuffer();
    var sawData = false;
    try {
      await for (final line in response.stream
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .timeout(timeout)) {
        final trimmed = line.trim();
        if (!trimmed.startsWith('data:')) continue;
        final data = trimmed.substring(5).trim();
        if (data == '[DONE]') break;
        if (data.isEmpty) continue;
        dynamic decoded;
        try {
          decoded = jsonDecode(data);
        } catch (_) {
          continue;
        }
        if (decoded is! Map) continue;
        sawData = true;
        final choices = decoded['choices'];
        if (choices is! List || choices.isEmpty || choices.first is! Map) {
          continue;
        }
        final choice = choices.first as Map;
        final delta = choice['delta'] ?? choice['message'];
        if (delta is! Map) continue;
        final piece = _extractDelta(delta['content']) ??
            _extractDelta(delta['reasoning_content']) ??
            _extractDelta(delta['reasoning']);
        if (piece != null && piece.isNotEmpty) {
          buffer.write(piece);
          onDelta(piece);
        }
      }
    } on TimeoutException {
      if (buffer.isNotEmpty) return buffer.toString();
      throw const ApiRequestFailure(
          code: 'timeout', message: '流式回复超时。', retryable: true);
    }
    final text = buffer.toString();
    if (text.trim().isEmpty) {
      throw ApiRequestFailure(
        code: 'empty_stream',
        message: sawData ? '流式回复没有返回文本内容。' : '供应商未返回流式数据。',
        retryable: true,
      );
    }
    return text;
  }

  String? _extractDelta(Object? value) {
    if (value is String) return value;
    if (value is List) {
      final text = value.whereType<Map>().map((part) {
        final t = part['text'] ?? part['content'];
        return t is String ? t : '';
      }).join();
      return text.isEmpty ? null : text;
    }
    return null;
  }

  String? _extractText(Object? value) {
    if (value is String && value.trim().isNotEmpty) return value.trim();
    if (value is List) {
      final text = value.whereType<Map>().map((part) {
        final t = part['text'] ?? part['content'];
        return t is String ? t : '';
      }).join();
      if (text.trim().isNotEmpty) return text.trim();
    }
    return null;
  }

  Future<http.Response> _send(
      Future<http.Response> Function() request, String apiKey) async {
    try {
      final response = await request();
      if (response.statusCode < 200 || response.statusCode >= 300) {
        _throwHttpFailure(response, apiKey);
      }
      return response;
    } on TimeoutException {
      throw const ApiRequestFailure(
          code: 'timeout', message: '连接超时，请检查网络或稍后重试。', retryable: true);
    } on ApiRequestFailure {
      rethrow;
    } on http.ClientException {
      throw const ApiRequestFailure(
          code: 'network_error',
          message: '网络连接失败，请检查 Base URL 与网络状态。',
          retryable: true);
    } on SocketException {
      throw const ApiRequestFailure(
          code: 'network_error',
          message: '网络连接失败，请检查 Base URL 与网络状态。',
          retryable: true);
    } on HandshakeException {
      throw const ApiRequestFailure(
          code: 'tls_error',
          message: '安全连接建立失败，请检查服务端证书与网络环境。',
          retryable: true);
    }
  }

  Map<String, dynamic> _decode(String raw, int statusCode, String apiKey) {
    dynamic decoded;
    try {
      decoded = jsonDecode(raw);
    } catch (_) {
      throw ApiRequestFailure(
        code: 'invalid_json',
        message: '供应商返回了无法识别的数据（HTTP $statusCode）。',
        retryable: statusCode >= 500,
      );
    }
    if (decoded is! Map) {
      throw const ApiRequestFailure(
          code: 'invalid_response',
          message: '供应商返回的数据格式不正确。',
          retryable: false);
    }
    return Map<String, dynamic>.from(decoded);
  }

  Never _throwHttpFailure(http.Response response, String apiKey) {
    final status = response.statusCode;
    final body = _safeErrorMessage(response.body, apiKey);
    final code = status == 401 || status == 403
        ? 'authentication_failed'
        : status == 404
            ? 'endpoint_not_found'
            : status == 429
                ? 'rate_limited'
                : status >= 500
                    ? 'provider_error'
                    : 'request_rejected';
    final message = status == 401 || status == 403
        ? 'API Key 无效或没有访问权限，请检查凭证。'
        : status == 404
            ? '接口地址不存在，请检查 Base URL。'
            : status == 429
                ? '请求过于频繁或额度受限，请稍后重试。'
                : status >= 500
                    ? '供应商服务暂时异常，请稍后重试。'
                    : body.isEmpty
                        ? '供应商拒绝了请求（HTTP $status）。'
                        : '请求失败（HTTP $status）：$body';
    throw ApiRequestFailure(
        code: code,
        message: message,
        retryable: status == 429 || status >= 500);
  }

  String _safeErrorMessage(String raw, String apiKey) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        final error = decoded['error'];
        if (error is Map && error['message'] is String) {
          return (error['message'] as String)
              .replaceAll(apiKey, '[已隐藏]')
              .trim();
        }
        if (error is String) return error.replaceAll(apiKey, '[已隐藏]').trim();
      }
    } catch (_) {
      return '';
    }
    return '';
  }

  Uri _endpoint(String baseUrl, String endpoint) {
    final parsed = Uri.tryParse(baseUrl.trim());
    if (parsed == null ||
        (parsed.scheme != 'https' && parsed.scheme != 'http') ||
        parsed.host.isEmpty) {
      throw const ApiRequestFailure(
          code: 'invalid_base_url',
          message: 'Base URL 格式无效，请填写完整的 http(s) 地址。',
          retryable: false);
    }
    final path = parsed.path.replaceFirst(RegExp(r'/+$'), '');
    return parsed.replace(path: '$path/$endpoint', query: null, fragment: null);
  }

  Map<String, String> _headers(String apiKey) => {
        'Authorization': 'Bearer ${apiKey.trim()}',
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      };

  void close() => _client.close();
}
