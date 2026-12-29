import 'package:shared_preferences/shared_preferences.dart';

import '../core/api/github_client.dart';
import '../core/storage/secure_credential_store.dart';

/// Caps for code context handed to members. The total matches the
/// existing text-attachment ceiling so a context bundle behaves like
/// any other attachment in chat and tasks.
const githubContextMaxChars = 60000;
const githubContextPerFileMaxChars = 20000;
const githubContextMaxFiles = 30;

/// Token + last selection for the read-only GitHub connector.
/// The token lives only in secure storage (same store as API keys,
/// so backup export carries it under the same plaintext warning).
class GitHubConnectorRepository {
  GitHubConnectorRepository({SecureCredentialStore? credentials})
      : _credentials = credentials ?? SecureCredentialStore();

  final SecureCredentialStore _credentials;

  static const _repoKey = 'model_office.github.repo.v1';
  static const _branchKey = 'model_office.github.branch.v1';

  Future<String?> readToken() => _credentials.readGitHubToken();
  Future<void> saveToken(String token) =>
      _credentials.saveGitHubToken(token.trim());
  Future<void> deleteToken() => _credentials.deleteGitHubToken();

  Future<({String? repo, String? branch})> loadSelection() async {
    final prefs = await SharedPreferences.getInstance();
    return (
      repo: prefs.getString(_repoKey),
      branch: prefs.getString(_branchKey)
    );
  }

  Future<void> saveSelection(String repoFullName, String branch) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_repoKey, repoFullName);
    await prefs.setString(_branchKey, branch);
  }
}

/// Expands selected files/directories into the concrete file list,
/// capped at [githubContextMaxFiles]. Returns the files plus how
/// many were dropped by the cap, so the UI can say so honestly.
({List<GitHubTreeEntry> files, int dropped}) expandGitHubSelection(
  List<GitHubTreeEntry> tree,
  Set<String> selectedPaths,
) {
  final files = <GitHubTreeEntry>[];
  final seen = <String>{};
  for (final entry in tree) {
    if (entry.isDirectory) continue;
    final picked = selectedPaths.contains(entry.path) ||
        selectedPaths.any((dir) => entry.path.startsWith('$dir/'));
    if (picked && seen.add(entry.path)) files.add(entry);
  }
  files.sort((a, b) => a.path.compareTo(b.path));
  if (files.length <= githubContextMaxFiles) {
    return (files: files, dropped: 0);
  }
  return (
    files: files.sublist(0, githubContextMaxFiles),
    dropped: files.length - githubContextMaxFiles,
  );
}

/// Builds the code-context bundle members read. Per-file and total
/// caps apply; every cut is marked in the text itself, never silent.
({String text, bool truncated, int includedFiles}) buildGitHubCodeContext({
  required String repoFullName,
  required String branch,
  required List<GitHubFileContent> files,
  List<String> skipped = const [],
}) {
  final buffer = StringBuffer()
    ..writeln('【GitHub 代码上下文 · 只读】')
    ..writeln('仓库：$repoFullName · 分支：$branch')
    ..writeln('以下为成员讨论审查用的代码原文，请引用文件路径讨论。')
    ..writeln();
  var truncated = false;
  var included = 0;
  for (final file in files) {
    var body = file.text;
    var cut = false;
    if (body.length > githubContextPerFileMaxChars) {
      body = body.substring(0, githubContextPerFileMaxChars);
      cut = true;
    }
    final section = '--- 文件：${file.path} ---\n$body\n'
        '${cut ? '…（此文件过长，已截断）\n' : ''}\n';
    if (buffer.length + section.length > githubContextMaxChars) {
      final room = githubContextMaxChars - buffer.length;
      if (room > 400) {
        buffer.write(section.substring(0, room));
        included++;
      }
      truncated = true;
      buffer.writeln('\n…（上下文达到 $githubContextMaxChars 字上限，'
          '其余文件未包含，请缩小选择范围）');
      break;
    }
    buffer.write(section);
    included++;
    if (cut) truncated = true;
  }
  if (skipped.isNotEmpty) {
    buffer.writeln('未包含（跳过）：${skipped.join('；')}');
  }
  return (
    text: buffer.toString(),
    truncated: truncated,
    includedFiles: included
  );
}
