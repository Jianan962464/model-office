import 'dart:convert';

import 'package:http/http.dart' as http;

/// Keenable web search client (official API: POST
/// https://api.keenable.ai/v1/search, X-API-Key header).
/// Free tier is 100,000 requests/month per organization; the provider
/// logs queries by default, so private questions must not be searched.
class KeenableFailure implements Exception {
  const KeenableFailure(this.message);
  final String message;
  @override
  String toString() => message;
}

class KeenableSearchResult {
  const KeenableSearchResult({
    required this.title,
    required this.url,
    required this.snippet,
    this.publishedAt,
  });

  final String title;
  final String url;
  final String snippet;
  final String? publishedAt;
}

class KeenableClient {
  KeenableClient({required String apiKey, http.Client? client})
      : _apiKey = apiKey.trim(),
        _client = client ?? http.Client();

  final String _apiKey;
  final http.Client _client;

  static const _endpoint = 'https://api.keenable.ai/v1/search';

  Future<List<KeenableSearchResult>> search(String query,
      {int maxResults = 5}) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      throw const KeenableFailure('搜索问题为空，未发起搜索。');
    }
    if (_apiKey.isEmpty) {
      throw const KeenableFailure('未配置 Keenable Key：到设置→连接器→Keenable 搜索填入后再试。');
    }
    final http.Response response;
    try {
      response = await _client
          .post(
            Uri.parse(_endpoint),
            headers: {
              'X-API-Key': _apiKey,
              'X-Keenable-Title': '翰林院',
              'Content-Type': 'application/json',
              'Accept': 'application/json',
            },
            body: jsonEncode({
              'query': trimmed,
              'max_results': maxResults.clamp(1, 50),
              'mode': 'realtime',
              'snippet_max_length': 1200,
            }),
          )
          .timeout(const Duration(seconds: 30));
    } catch (_) {
      throw const KeenableFailure('连不上 Keenable 搜索，请检查网络后重试。');
    }
    Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(response.bodyBytes));
    } catch (_) {
      decoded = null;
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw KeenableFailure(_errorMessage(response.statusCode, decoded));
    }
    final results = decoded is Map ? decoded['results'] : null;
    if (results is! List) {
      throw const KeenableFailure('Keenable 返回了无法解析的数据，请重试。');
    }
    return results
        .whereType<Map>()
        .map((item) {
          final map = Map<String, dynamic>.from(item);
          final snippet = (map['snippet'] as String?)?.trim() ?? '';
          final description = (map['description'] as String?)?.trim() ?? '';
          return KeenableSearchResult(
            title: (map['title'] as String?)?.trim().isNotEmpty == true
                ? (map['title'] as String).trim()
                : '未命名来源',
            url: (map['url'] as String?)?.trim() ?? '',
            snippet: snippet.isNotEmpty ? snippet : description,
            publishedAt: (map['published_at'] as String?)?.trim(),
          );
        })
        .where((r) => r.url.isNotEmpty)
        .toList();
  }

  String _errorMessage(int status, Object? decoded) {
    var detail = '';
    if (decoded is Map) {
      final raw = decoded['message'] ?? decoded['error'] ?? decoded['detail'];
      if (raw is String && raw.trim().isNotEmpty) detail = '（${raw.trim()}）';
    }
    return switch (status) {
      400 => 'Keenable 搜索请求不合法$detail，请换个问法重试。',
      401 || 403 => 'Keenable Key 无效或无权限$detail，请到设置→连接器重新填入。',
      402 => 'Keenable 免费额度已用完$detail，本月额度重置后再试。',
      429 => 'Keenable 搜索太频繁$detail，稍等片刻再试。',
      >= 500 => 'Keenable 服务暂时不可用（HTTP $status）$detail，稍后再试。',
      _ => 'Keenable 搜索失败（HTTP $status）$detail。',
    };
  }
}

/// Context block handed to members: results with source links, plus an
/// instruction to cite and never invent beyond the sources.
String buildWebSearchContext(String query, List<KeenableSearchResult> results) {
  final buffer = StringBuffer()
    ..writeln('【联网搜索结果 · Keenable】')
    ..writeln('搜索问题：$query')
    ..writeln('以下为实时搜索到的来源。回答时引用来源标题与链接；'
        '来源没写的内容不要编造，冲突时如实指出。');
  if (results.isEmpty) {
    buffer.writeln('（本次搜索无结果。不要编造来源，如实说明未搜到。）');
    return buffer.toString();
  }
  for (var i = 0; i < results.length; i++) {
    final r = results[i];
    buffer
      ..writeln()
      ..writeln('[${i + 1}] ${r.title}')
      ..writeln('链接：${r.url}');
    if (r.publishedAt != null && r.publishedAt!.isNotEmpty) {
      buffer.writeln('发布时间：${r.publishedAt}');
    }
    if (r.snippet.isNotEmpty) buffer.writeln(r.snippet);
  }
  return buffer.toString();
}
