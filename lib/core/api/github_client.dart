import 'dart:convert';

import 'package:http/http.dart' as http;

/// Read-only GitHub REST client for the connector.
///
/// Every call is a GET: this client cannot commit code, open pull
/// requests or trigger builds by construction. Building stays with
/// 奈雪; members only read code here to discuss and review it.
/// The token is passed in per client instance, sent only in the
/// Authorization header, and never appears in errors or logs.
class GitHubFailure implements Exception {
  const GitHubFailure(this.message);
  final String message;
  @override
  String toString() => message;
}

class GitHubAccount {
  const GitHubAccount({required this.login, this.name});
  final String login;
  final String? name;
  String get label =>
      (name == null || name!.isEmpty || name == login) ? login : '$name（$login）';
}

class GitHubRepo {
  const GitHubRepo({
    required this.owner,
    required this.name,
    required this.fullName,
    required this.isPrivate,
    required this.defaultBranch,
    this.description,
  });
  final String owner;
  final String name;
  final String fullName;
  final bool isPrivate;
  final String defaultBranch;
  final String? description;
}

class GitHubTreeEntry {
  const GitHubTreeEntry({
    required this.path,
    required this.isDirectory,
    this.size,
  });
  final String path;
  final bool isDirectory;
  final int? size;
  String get name => path.split('/').last;
}

class GitHubFileContent {
  const GitHubFileContent({
    required this.path,
    required this.text,
    required this.sizeBytes,
  });
  final String path;
  final String text;
  final int sizeBytes;
}

class GitHubClient {
  GitHubClient({required String token, http.Client? client})
      : _token = token.trim(),
        _client = client ?? http.Client();

  final String _token;
  final http.Client _client;

  static const _base = 'https://api.github.com';

  Future<Object?> _get(String pathAndQuery) async {
    final http.Response response;
    try {
      response = await _client
          .get(
            Uri.parse('$_base$pathAndQuery'),
            headers: {
              'Authorization': 'Bearer $_token',
              'Accept': 'application/vnd.github+json',
              'X-GitHub-Api-Version': '2022-11-28',
            },
          )
          .timeout(const Duration(seconds: 30));
    } catch (_) {
      throw const GitHubFailure('连不上 GitHub，请检查网络后重试。');
    }
    if (response.statusCode == 200) {
      try {
        return jsonDecode(utf8.decode(response.bodyBytes));
      } catch (_) {
        throw const GitHubFailure('GitHub 返回了无法解析的数据，请重试。');
      }
    }
    throw GitHubFailure(_errorMessage(response));
  }

  String _errorMessage(http.Response response) {
    var detail = '';
    try {
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is Map && decoded['message'] is String) {
        detail = decoded['message'] as String;
      }
    } catch (_) {
      // Keep the status-based message only.
    }
    final hint = switch (response.statusCode) {
      401 => '令牌无效或已过期，请重新生成后填入。',
      403 => '令牌权限不足或触发限流。只读连接只需 Contents 读取权限。',
      404 => '找不到该资源：仓库不存在，或令牌没有这个仓库的读取权限。',
      _ => 'GitHub 请求失败。',
    };
    return '$hint（HTTP ${response.statusCode}${detail.isEmpty ? '' : ' · $detail'}）';
  }

  /// Tests the token and returns the account it belongs to.
  Future<GitHubAccount> fetchAccount() async {
    final data = await _get('/user');
    if (data is! Map || data['login'] is! String) {
      throw const GitHubFailure('GitHub 账号信息不完整，请重试。');
    }
    return GitHubAccount(
        login: data['login'] as String, name: data['name'] as String?);
  }

  /// Repositories the token can read, most recently updated first.
  Future<List<GitHubRepo>> listRepos() async {
    final repos = <GitHubRepo>[];
    for (var page = 1; page <= 3; page++) {
      final data = await _get(
          '/user/repos?per_page=100&page=$page&sort=updated&type=all');
      if (data is! List) break;
      for (final item in data.whereType<Map>()) {
        final owner = (item['owner'] as Map?)?['login'] as String?;
        final name = item['name'] as String?;
        if (owner == null || name == null) continue;
        repos.add(GitHubRepo(
          owner: owner,
          name: name,
          fullName: item['full_name'] as String? ?? '$owner/$name',
          isPrivate: item['private'] as bool? ?? false,
          defaultBranch: item['default_branch'] as String? ?? 'main',
          description: item['description'] as String?,
        ));
      }
      if (data.length < 100) break;
    }
    return repos;
  }

  Future<List<String>> listBranches(GitHubRepo repo) async {
    final data = await _get(
        '/repos/${repo.owner}/${repo.name}/branches?per_page=100');
    if (data is! List) return const [];
    return data
        .whereType<Map>()
        .map((item) => item['name'] as String?)
        .whereType<String>()
        .toList();
  }

  /// Full recursive file tree for [branch]. [truncated] is true when
  /// GitHub cut the listing short (very large repositories).
  Future<({List<GitHubTreeEntry> entries, bool truncated})> fetchTree(
      GitHubRepo repo, String branch) async {
    final ref = Uri.encodeComponent(branch);
    final data = await _get(
        '/repos/${repo.owner}/${repo.name}/git/trees/$ref?recursive=1');
    if (data is! Map || data['tree'] is! List) {
      throw const GitHubFailure('仓库文件树为空或无法读取。');
    }
    final entries = <GitHubTreeEntry>[];
    for (final item in (data['tree'] as List).whereType<Map>()) {
      final path = item['path'] as String?;
      final type = item['type'] as String?;
      if (path == null || type == null) continue;
      if (type != 'blob' && type != 'tree') continue;
      entries.add(GitHubTreeEntry(
        path: path,
        isDirectory: type == 'tree',
        size: (item['size'] as num?)?.toInt(),
      ));
    }
    entries.sort((a, b) {
      if (a.isDirectory != b.isDirectory) return a.isDirectory ? -1 : 1;
      return a.path.toLowerCase().compareTo(b.path.toLowerCase());
    });
    return (entries: entries, truncated: data['truncated'] as bool? ?? false);
  }

  /// One file's text. Binary or oversized files are refused with a
  /// plain reason instead of being fed to members as garbage.
  Future<GitHubFileContent> fetchFile(
      GitHubRepo repo, String branch, String path) async {
    final encodedPath = path.split('/').map(Uri.encodeComponent).join('/');
    final ref = Uri.encodeQueryComponent(branch);
    final data = await _get(
        '/repos/${repo.owner}/${repo.name}/contents/$encodedPath?ref=$ref');
    if (data is! Map) {
      throw GitHubFailure('无法读取文件 $path。');
    }
    final size = (data['size'] as num?)?.toInt() ?? 0;
    final encoding = data['encoding'] as String?;
    final content = data['content'] as String?;
    if (encoding != 'base64' || content == null) {
      throw GitHubFailure(
          '文件 $path 太大，GitHub 接口不直接返回内容，已跳过。');
    }
    final bytes = base64Decode(content.replaceAll('\n', ''));
    if (bytes.contains(0)) {
      throw GitHubFailure('文件 $path 是二进制文件，已跳过。');
    }
    return GitHubFileContent(
      path: path,
      text: utf8.decode(bytes, allowMalformed: true),
      sizeBytes: size,
    );
  }
}
