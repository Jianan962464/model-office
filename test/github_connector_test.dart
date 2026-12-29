import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:model_office/core/api/github_client.dart';
import 'package:model_office/data/github_connector_repository.dart';

void main() {
  group('GitHubClient read-only', () {
    test('account, repos, branches, tree and file parse; only GET', () async {
      final methods = <String>[];
      final client = GitHubClient(
        token: 'test-token',
        client: MockClient((request) async {
          methods.add(request.method);
          expect(request.headers['Authorization'], 'Bearer test-token');
          final path = request.url.path;
          if (path == '/user') {
            return http.Response(
                jsonEncode({'login': 'octo', 'name': 'Octo'}), 200);
          }
          if (path == '/user/repos') {
            return http.Response(
                jsonEncode([
                  {
                    'name': 'demo',
                    'full_name': 'octo/demo',
                    'private': true,
                    'default_branch': 'main',
                    'owner': {'login': 'octo'},
                  }
                ]),
                200);
          }
          if (path.endsWith('/branches')) {
            return http.Response(
                jsonEncode([
                  {'name': 'main'},
                  {'name': 'dev'}
                ]),
                200);
          }
          if (path.contains('/git/trees/')) {
            return http.Response(
                jsonEncode({
                  'truncated': false,
                  'tree': [
                    {'path': 'lib', 'type': 'tree'},
                    {'path': 'lib/main.dart', 'type': 'blob', 'size': 12},
                  ],
                }),
                200);
          }
          if (path.contains('/contents/')) {
            return http.Response(
                jsonEncode({
                  'size': 12,
                  'encoding': 'base64',
                  'content': base64Encode(utf8.encode('void main() {}')),
                }),
                200);
          }
          return http.Response('{}', 404);
        }),
      );
      final account = await client.fetchAccount();
      expect(account.label, 'Octo（octo）');
      final repos = await client.listRepos();
      expect(repos.single.fullName, 'octo/demo');
      expect(repos.single.isPrivate, isTrue);
      expect(await client.listBranches(repos.single), ['main', 'dev']);
      final tree = await client.fetchTree(repos.single, 'main');
      expect(tree.entries.length, 2);
      expect(tree.truncated, isFalse);
      final file =
          await client.fetchFile(repos.single, 'main', 'lib/main.dart');
      expect(file.text, 'void main() {}');
      expect(methods.toSet(), {'GET'});
    });

    test('401 error is plain and never leaks the token', () async {
      final client = GitHubClient(
        token: 'secret-token-value',
        client: MockClient((_) async => http.Response(
            jsonEncode({'message': 'Bad credentials'}), 401)),
      );
      await expectLater(
        client.fetchAccount(),
        throwsA(isA<GitHubFailure>()
            .having((e) => e.message, 'message', contains('令牌无效'))
            .having((e) => e.message, 'message',
                isNot(contains('secret-token-value')))),
      );
    });

    test('binary file is refused with a plain reason', () async {
      final client = GitHubClient(
        token: 't',
        client: MockClient((_) async => http.Response(
            jsonEncode({
              'size': 3,
              'encoding': 'base64',
              'content': base64Encode([1, 0, 2]),
            }),
            200)),
      );
      const repo = GitHubRepo(
          owner: 'o',
          name: 'r',
          fullName: 'o/r',
          isPrivate: false,
          defaultBranch: 'main');
      await expectLater(client.fetchFile(repo, 'main', 'a.bin'),
          throwsA(isA<GitHubFailure>()));
    });
  });

  group('code context bundle', () {
    test('directory selection expands and caps file count honestly', () {
      final tree = [
        const GitHubTreeEntry(path: 'lib', isDirectory: true),
        for (var i = 0; i < 40; i++)
          GitHubTreeEntry(path: 'lib/f$i.dart', isDirectory: false, size: 1),
        const GitHubTreeEntry(path: 'README.md', isDirectory: false, size: 1),
      ];
      final expanded = expandGitHubSelection(tree, {'lib'});
      expect(expanded.files.length, githubContextMaxFiles);
      expect(expanded.dropped, 10);
    });

    test('per-file and total caps truncate with in-text markers', () {
      final big = 'x' * (githubContextPerFileMaxChars + 5000);
      final built = buildGitHubCodeContext(
        repoFullName: 'o/r',
        branch: 'main',
        files: [
          GitHubFileContent(path: 'a.dart', text: big, sizeBytes: big.length),
          GitHubFileContent(path: 'b.dart', text: big, sizeBytes: big.length),
          GitHubFileContent(path: 'c.dart', text: big, sizeBytes: big.length),
          GitHubFileContent(path: 'd.dart', text: big, sizeBytes: big.length),
        ],
        skipped: const ['e.bin（二进制）'],
      );
      expect(built.truncated, isTrue);
      expect(built.text, contains('只读'));
      expect(built.text, contains('已截断'));
      expect(built.text, contains('未包含（跳过）'));
      expect(built.text.length,
          lessThanOrEqualTo(githubContextMaxChars + 200));
    });
  });
}
