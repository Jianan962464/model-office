import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/api/github_client.dart';
import '../../core/theme/app_theme.dart';
import '../../data/conversation_repository.dart';
import '../../data/github_connector_repository.dart';
import '../../data/task_draft_repository.dart';

/// Read-only GitHub connector: members read code to discuss and
/// review; nothing here commits code or triggers builds.
class GitHubConnectorPage extends StatefulWidget {
  const GitHubConnectorPage({super.key});
  @override
  State<GitHubConnectorPage> createState() => _GitHubConnectorPageState();
}

class _GitHubConnectorPageState extends State<GitHubConnectorPage> {
  final _repo = GitHubConnectorRepository();
  final _tokenController = TextEditingController();
  final _searchController = TextEditingController();
  final _searchFocus = FocusNode();
  bool _searchOpen = false;

  bool _loading = true;
  bool _busy = false;
  String? _error;
  GitHubAccount? _account;
  bool _hasToken = false;

  List<GitHubRepo> _repos = const [];
  GitHubRepo? _selectedRepo;
  List<String> _branches = const [];
  String? _branch;
  List<GitHubTreeEntry> _tree = const [];
  bool _treeTruncated = false;
  String _currentDir = '';
  final Set<String> _selected = {};

  GitHubClient? get _client {
    final token = _tokenController.text.trim();
    return token.isEmpty ? null : GitHubClient(token: token);
  }

  @override
  void initState() {
    super.initState();
    _restore();
  }

  @override
  void dispose() {
    _tokenController.dispose();
    _searchController.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  Future<void> _restore() async {
    final token = await _repo.readToken();
    if (token != null && token.isNotEmpty) {
      _tokenController.text = token;
      _hasToken = true;
    }
    if (mounted) setState(() => _loading = false);
    if (_hasToken) await _connect(restoreSelection: true);
  }

  void _toast(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } on GitHubFailure catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) setState(() => _error = '操作失败，请重试。');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _connect({bool restoreSelection = false}) async {
    final client = _client;
    if (client == null) {
      setState(() => _error = '先填入 GitHub 令牌。');
      return;
    }
    await _run(() async {
      final account = await client.fetchAccount();
      final repos = await client.listRepos();
      await _repo.saveToken(_tokenController.text);
      if (!mounted) return;
      setState(() {
        _account = account;
        _repos = repos;
        _hasToken = true;
      });
      if (restoreSelection) {
        final saved = await _repo.loadSelection();
        GitHubRepo? match;
        for (final repo in repos) {
          if (repo.fullName == saved.repo) match = repo;
        }
        if (match != null) {
          await _pickRepo(match, preferredBranch: saved.branch);
        }
      }
    });
  }

  Future<void> _deleteToken() async {
    await _repo.deleteToken();
    if (!mounted) return;
    setState(() {
      _tokenController.clear();
      _hasToken = false;
      _account = null;
      _repos = const [];
      _selectedRepo = null;
      _branches = const [];
      _branch = null;
      _tree = const [];
      _selected.clear();
    });
    _toast('GitHub 令牌已删除');
  }

  Future<void> _pickRepo(GitHubRepo repo, {String? preferredBranch}) async {
    final client = _client;
    if (client == null) return;
    await _run(() async {
      final branches = await client.listBranches(repo);
      final branch =
          (preferredBranch != null && branches.contains(preferredBranch))
              ? preferredBranch
              : (branches.contains(repo.defaultBranch)
                  ? repo.defaultBranch
                  : (branches.isEmpty ? repo.defaultBranch : branches.first));
      if (!mounted) return;
      setState(() {
        _selectedRepo = repo;
        _branches = branches;
        _branch = branch;
        _selected.clear();
        _currentDir = '';
      });
      await _loadTree();
    });
  }

  Future<void> _loadTree() async {
    final client = _client;
    final repo = _selectedRepo;
    final branch = _branch;
    if (client == null || repo == null || branch == null) return;
    final result = await client.fetchTree(repo, branch);
    await _repo.saveSelection(repo.fullName, branch);
    if (!mounted) return;
    setState(() {
      _tree = result.entries;
      _treeTruncated = result.truncated;
      _selected.clear();
      _currentDir = '';
    });
  }

  List<GitHubTreeEntry> get _visibleEntries {
    final query = _searchController.text.trim().toLowerCase();
    if (query.isNotEmpty) {
      return _tree
          .where((entry) => entry.path.toLowerCase().contains(query))
          .take(300)
          .toList();
    }
    final prefix = _currentDir.isEmpty ? '' : '$_currentDir/';
    final seen = <String>{};
    final out = <GitHubTreeEntry>[];
    for (final entry in _tree) {
      if (!entry.path.startsWith(prefix)) continue;
      final rest = entry.path.substring(prefix.length);
      if (rest.isEmpty) continue;
      final first = rest.split('/').first;
      final childPath = prefix.isEmpty ? first : '$prefix$first';
      if (!seen.add(childPath)) continue;
      final isDir = rest.contains('/') || entry.isDirectory;
      out.add(GitHubTreeEntry(
          path: childPath,
          isDirectory: isDir,
          size: isDir ? null : entry.size));
    }
    out.sort((a, b) {
      if (a.isDirectory != b.isDirectory) return a.isDirectory ? -1 : 1;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return out;
  }

  Future<void> _viewFile(GitHubTreeEntry entry) async {
    final client = _client;
    final repo = _selectedRepo;
    final branch = _branch;
    if (client == null || repo == null || branch == null) return;
    await _run(() async {
      final file = await client.fetchFile(repo, branch, entry.path);
      if (!mounted) return;
      await Navigator.of(context).push(CupertinoPageRoute(
        builder: (_) => Scaffold(
          backgroundColor: canvas,
          appBar: AppBar(
            backgroundColor: canvas,
            surfaceTintColor: Colors.transparent,
            scrolledUnderElevation: 0,
            title: Text(entry.path,
                style:
                    const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
          ),
          body: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(pageHorizontalPadding, 8,
                pageHorizontalPadding, pageBottomPadding),
            child: SelectableText(
              file.text,
              style: TextStyle(
                  fontSize: 12,
                  height: 1.55,
                  color: ink,
                  fontFamily: 'monospace'),
            ),
          ),
        ),
      ));
    });
  }

  /// Fetches selected code and builds the context bundle, reporting
  /// caps and skips honestly before anything is attached.
  Future<({String text, String summary})?> _buildContext() async {
    final client = _client;
    final repo = _selectedRepo;
    final branch = _branch;
    if (client == null || repo == null || branch == null) return null;
    final expanded = expandGitHubSelection(_tree, _selected);
    if (expanded.files.isEmpty) {
      _toast('先勾选要加入上下文的文件或目录');
      return null;
    }
    final contents = <GitHubFileContent>[];
    final skipped = <String>[];
    for (final entry in expanded.files) {
      if ((entry.size ?? 0) > 512 * 1024) {
        skipped.add('${entry.path}（过大）');
        continue;
      }
      try {
        contents.add(await client.fetchFile(repo, branch, entry.path));
      } on GitHubFailure catch (error) {
        skipped.add(error.message);
      }
    }
    if (contents.isEmpty) {
      setState(() => _error = '选中的文件都无法读取：${skipped.join('；')}');
      return null;
    }
    final built = buildGitHubCodeContext(
      repoFullName: repo.fullName,
      branch: branch,
      files: contents,
      skipped: skipped,
    );
    final notes = <String>[
      '包含 ${built.includedFiles} 个文件',
      if (expanded.dropped > 0)
        '超过 $githubContextMaxFiles 个文件上限，${expanded.dropped} 个未包含',
      if (built.truncated) '内容达到上限已截断（文中已标注）',
      if (skipped.isNotEmpty) '跳过 ${skipped.length} 个',
    ];
    return (text: built.text, summary: notes.join(' · '));
  }

  ChatAttachment _contextAttachment(String text) => ChatAttachment(
        name:
            'github-${_selectedRepo!.name}-${_branch!.replaceAll('/', '-')}.md',
        mime: 'text/markdown',
        isImage: false,
        textContent: text,
      );

  Future<void> _addToGroup() async {
    await _run(() async {
      final built = await _buildContext();
      if (built == null || !mounted) return;
      final conversations = await ConversationRepository().loadConversations();
      final groups = conversations.where((c) => c.isGroup).toList();
      if (!mounted) return;
      if (groups.isEmpty) {
        _toast('还没有群聊，先到会话页建一个群再加入代码');
        return;
      }
      final picked = await _pickTarget<Conversation>(
        title: '加入群聊上下文',
        subtitle: built.summary,
        items: groups,
        label: (c) => c.title,
        detail: (c) => '${c.memberIds.length} 位成员',
      );
      if (picked == null || !mounted) return;
      final now = DateTime.now().millisecondsSinceEpoch;
      await ConversationRepository().appendMessage(
        picked.id,
        ChatMessage(
          id: ConversationRepository.newId('msg'),
          senderId: ChatMessage.userSenderId,
          senderName: '001',
          content: '【GitHub 代码上下文】${_selectedRepo!.fullName} @ $_branch'
              '（${built.summary}）。请成员基于附件代码讨论审查，引用文件路径。',
          createdAtMillis: now,
          attachments: [_contextAttachment(built.text)],
        ),
      );
      _toast('已加入群聊「${picked.title}」，到会话页 @ 成员讨论');
    });
  }

  Future<void> _addToTask() async {
    await _run(() async {
      final built = await _buildContext();
      if (built == null || !mounted) return;
      final drafts = await TaskDraftRepository().loadDrafts();
      if (!mounted) return;
      if (drafts.isEmpty) {
        _toast('还没有任务，先到任务页建一个任务再加入代码');
        return;
      }
      final picked = await _pickTarget<TaskDraftRecord>(
        title: '加入任务上下文',
        subtitle: built.summary,
        items: drafts,
        label: (d) => d.title.isEmpty ? '未命名任务' : d.title,
        detail: (d) => '附件 ${d.attachments.length}/6',
      );
      if (picked == null || !mounted) return;
      if (picked.attachments.length >= 6) {
        _toast('该任务附件已满 6 个，先移除一个再加入');
        return;
      }
      await TaskDraftRepository().saveDraft(TaskDraftRecord(
        id: picked.id,
        title: picked.title,
        goal: picked.goal,
        mode: picked.mode,
        role: picked.role,
        roles: picked.roles,
        assignments: picked.assignments,
        attachments: [...picked.attachments, _contextAttachment(built.text)],
        webSearchEnabled: picked.webSearchEnabled,
        status: picked.status,
        schemaVersion: picked.schemaVersion,
      ));
      _toast('已加入任务「${picked.title}」附件，派活时成员都能读');
    });
  }

  Future<T?> _pickTarget<T>({
    required String title,
    required String subtitle,
    required List<T> items,
    required String Function(T) label,
    required String Function(T) detail,
  }) =>
      showModalBottomSheet<T>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (sheetContext) => SafeArea(
          top: false,
          child: Container(
            constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(sheetContext).height * .8),
            margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
            decoration: BoxDecoration(
              color: surfaceColor,
              borderRadius: BorderRadius.circular(24),
            ),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Align(
                alignment: Alignment.centerLeft,
                child: Text(title,
                    style: TextStyle(
                        fontSize: 18, fontWeight: FontWeight.w700, color: ink)),
              ),
              const SizedBox(height: 4),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(subtitle,
                    style: TextStyle(fontSize: 12, color: muted)),
              ),
              const SizedBox(height: 12),
              Flexible(
                child: ListView(shrinkWrap: true, children: [
                  for (final item in items)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(label(item),
                          style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: ink)),
                      subtitle: Text(detail(item),
                          style: TextStyle(fontSize: 11, color: muted)),
                      onTap: () => Navigator.pop(sheetContext, item),
                    ),
                ]),
              ),
            ]),
          ),
        ),
      );

  Future<void> _chooseRepo() async {
    if (_repos.isEmpty) {
      _toast('令牌能读的仓库为空，先测试连接');
      return;
    }
    final picked = await _pickTarget<GitHubRepo>(
      title: '选择仓库',
      subtitle: '共 ${_repos.length} 个可读仓库',
      items: _repos,
      label: (r) => r.fullName,
      detail: (r) => '${r.isPrivate ? '私有' : '公开'} · 默认分支 ${r.defaultBranch}'
          '${(r.description ?? '').isEmpty ? '' : ' · ${r.description}'}',
    );
    if (picked != null) await _pickRepo(picked);
  }

  Future<void> _chooseBranch() async {
    if (_branches.isEmpty) return;
    final picked = await _pickTarget<String>(
      title: '选择分支',
      subtitle: _selectedRepo?.fullName ?? '',
      items: _branches,
      label: (b) => b,
      detail: (b) => b == _branch ? '当前分支' : '',
    );
    if (picked == null || picked == _branch) return;
    setState(() => _branch = picked);
    await _run(_loadTree);
  }

  @override
  Widget build(BuildContext context) {
    AppearanceScope.of(context);
    return Scaffold(
      backgroundColor: canvas,
      appBar: AppBar(
        backgroundColor: canvas,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        title: const Text('GitHub 连接器',
            style: TextStyle(fontWeight: FontWeight.w700)),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(pageHorizontalPadding, 12,
                  pageHorizontalPadding, pageBottomPadding),
              children: [
                const GradientHeader(
                  icon: CupertinoIcons.lock_shield,
                  title: '只读连接',
                  detail: '成员读代码讨论审查；不提交代码、不触发构建，构建交奈雪。',
                ),
                if (_error != null) ...[
                  const SizedBox(height: 14),
                  GestureDetector(
                    onLongPress: () async {
                      await Clipboard.setData(ClipboardData(text: _error!));
                      _toast('错误已复制');
                    },
                    child: Surface(
                      child: Text('$_error\n（长按复制）',
                          style: const TextStyle(
                              fontSize: 12,
                              height: 1.5,
                              color: Color(0xFFD9534F))),
                    ),
                  ),
                ],
                const SectionHeading('令牌'),
                Surface(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const FieldLabel('GitHub 令牌'),
                        TextField(
                          controller: _tokenController,
                          keyboardType: TextInputType.text,
                          decoration:
                              appInputDecoration('粘贴细粒度令牌（只需 Contents 只读）'),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          _account == null
                              ? '建议在 GitHub 生成细粒度令牌，只给目标仓库 Contents 读取权限。'
                                  '令牌只存本机安全存储；导出备份含令牌明文，与 API Key 同等保管。'
                              : '已连接账号：${_account!.label} · 只读',
                          style: TextStyle(
                              fontSize: 12, height: 1.55, color: muted),
                        ),
                        const SizedBox(height: 14),
                        Row(children: [
                          Expanded(
                            child: SizedBox(
                              height: buttonHeight,
                              child: FilledButton(
                                onPressed: _busy ? null : () => _connect(),
                                style: FilledButton.styleFrom(
                                    backgroundColor: ink,
                                    shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(
                                            buttonRadius))),
                                child: Text(_busy ? '连接中…' : '保存并测试连接'),
                              ),
                            ),
                          ),
                          if (_hasToken) ...[
                            const SizedBox(width: 10),
                            IconButton(
                              tooltip: '删除令牌',
                              onPressed: _busy ? null : _deleteToken,
                              icon: const Icon(CupertinoIcons.trash,
                                  color: Color(0xFFD9534F)),
                            ),
                          ],
                        ]),
                      ]),
                ),
                if (_account != null) ...[
                  const SectionHeading('仓库与分支'),
                  Surface(
                    padding: EdgeInsets.zero,
                    child: Column(children: [
                      ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 7),
                        leading: IconBadge(
                            icon: CupertinoIcons.folder,
                            size: 38,
                            iconSize: 19,
                            background: iconTint),
                        title: Text(_selectedRepo?.fullName ?? '选择仓库',
                            style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: ink)),
                        subtitle: Text(
                            _selectedRepo == null
                                ? '共 ${_repos.length} 个可读仓库'
                                : '${_selectedRepo!.isPrivate ? '私有' : '公开'}仓库',
                            style: TextStyle(fontSize: 11, color: muted)),
                        trailing: Icon(CupertinoIcons.chevron_right,
                            size: 15, color: muted),
                        onTap: _busy ? null : _chooseRepo,
                      ),
                      if (_selectedRepo != null) ...[
                        Divider(height: 1, indent: 68, color: line),
                        ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 7),
                          leading: IconBadge(
                              icon: CupertinoIcons.arrow_branch,
                              size: 38,
                              iconSize: 19,
                              background: iconTint),
                          title: Text(_branch ?? '选择分支',
                              style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: ink)),
                          subtitle: Text('共 ${_branches.length} 个分支',
                              style: TextStyle(fontSize: 11, color: muted)),
                          trailing: Icon(CupertinoIcons.chevron_right,
                              size: 15, color: muted),
                          onTap: _busy ? null : _chooseBranch,
                        ),
                      ],
                    ]),
                  ),
                ],
                if (_selectedRepo != null && _tree.isNotEmpty) ...[
                  SectionHeading('文件',
                      trailing: HeaderIconButton(
                        tooltip: _searchOpen ? '收起搜索' : '搜索文件',
                        icon: CupertinoIcons.search,
                        onPressed: () {
                          setState(() {
                            _searchOpen = !_searchOpen;
                            if (!_searchOpen) _searchController.clear();
                          });
                          if (_searchOpen) {
                            WidgetsBinding.instance.addPostFrameCallback(
                                (_) => _searchFocus.requestFocus());
                          } else {
                            _searchFocus.unfocus();
                          }
                        },
                      )),
                  if (_searchOpen) ...[
                    TextField(
                      controller: _searchController,
                      focusNode: _searchFocus,
                      keyboardType: TextInputType.text,
                      decoration: appInputDecoration('搜索文件名或路径'),
                      onChanged: (_) => setState(() {}),
                    ),
                    const SizedBox(height: 10),
                  ],
                  if (_treeTruncated)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Text('仓库过大，GitHub 截断了文件树，列表可能不完整。',
                          style: TextStyle(fontSize: 12, color: muted)),
                    ),
                  if (_currentDir.isNotEmpty &&
                      _searchController.text.trim().isEmpty)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: () => setState(() {
                          final parts = _currentDir.split('/');
                          _currentDir = parts.length <= 1
                              ? ''
                              : parts.sublist(0, parts.length - 1).join('/');
                        }),
                        icon: const Icon(CupertinoIcons.chevron_left, size: 15),
                        label: Text(_currentDir),
                      ),
                    ),
                  Surface(
                    padding: EdgeInsets.zero,
                    child: Column(children: [
                      for (final entry in _visibleEntries)
                        ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 2),
                          leading: Checkbox(
                            value: _selected.contains(entry.path),
                            onChanged: (checked) => setState(() {
                              if (checked == true) {
                                _selected.add(entry.path);
                              } else {
                                _selected.remove(entry.path);
                              }
                            }),
                          ),
                          title: Text(
                              _searchController.text.trim().isEmpty
                                  ? entry.name
                                  : entry.path,
                              style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                  color: ink)),
                          subtitle: Text(
                              entry.isDirectory
                                  ? '目录（勾选包含其下文件）'
                                  : '${entry.size ?? 0} 字节 · 点按查看',
                              style: TextStyle(fontSize: 11, color: muted)),
                          trailing: Icon(
                              entry.isDirectory
                                  ? CupertinoIcons.folder
                                  : CupertinoIcons.doc_text,
                              size: 17,
                              color: muted),
                          onTap: () {
                            if (entry.isDirectory &&
                                _searchController.text.trim().isEmpty) {
                              setState(() => _currentDir = entry.path);
                            } else if (!entry.isDirectory) {
                              _viewFile(entry);
                            }
                          },
                        ),
                      if (_visibleEntries.isEmpty)
                        Padding(
                          padding: const EdgeInsets.all(18),
                          child: Text('没有匹配的文件。',
                              style: TextStyle(fontSize: 12, color: muted)),
                        ),
                    ]),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    '已勾选 ${_selected.length} 项 · 上下文上限 '
                    '$githubContextMaxFiles 个文件 / $githubContextMaxChars 字，'
                    '超出截断并在文中标注。',
                    style: TextStyle(fontSize: 12, color: muted),
                  ),
                  const SizedBox(height: 12),
                  Row(children: [
                    Expanded(
                      child: SizedBox(
                        height: buttonHeight,
                        child: FilledButton(
                          onPressed: _busy ? null : _addToGroup,
                          style: FilledButton.styleFrom(
                              backgroundColor: ink,
                              shape: RoundedRectangleBorder(
                                  borderRadius:
                                      BorderRadius.circular(buttonRadius))),
                          child: const Text('加入群聊'),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: SizedBox(
                        height: buttonHeight,
                        child: OutlinedButton(
                          onPressed: _busy ? null : _addToTask,
                          style: OutlinedButton.styleFrom(
                              shape: RoundedRectangleBorder(
                                  borderRadius:
                                      BorderRadius.circular(buttonRadius))),
                          child: const Text('加入任务'),
                        ),
                      ),
                    ),
                  ]),
                ],
              ],
            ),
    );
  }
}
