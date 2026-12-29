import 'features/tasks/task_center_page.dart';
import 'features/conversations/conversations_page.dart';
import 'features/archive/archive_page.dart';
import 'features/settings/settings_page.dart';
import 'dart:ui';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'core/theme/app_theme.dart';
import 'data/conversation_repository.dart';
import 'data/model_member_repository.dart';
import 'data/task_draft_repository.dart';
import 'data/task_execution_repository.dart';
import 'features/conversations/chat_page.dart';
import 'features/tasks/task_execution_engine.dart';

export 'core/theme/app_theme.dart'
    show PageScaffold, SectionHeading, Surface, blue, canvas, ink, line, muted;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await loadAppearance();
  runApp(const ModelOfficeApp());
}

class ModelOfficeApp extends StatelessWidget {
  const ModelOfficeApp({super.key});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<ThemeMode>(
        valueListenable: appearanceMode,
        builder: (context, mode, _) {
          final platform = MediaQuery.platformBrightnessOf(context);
          final brightness = switch (mode) {
            ThemeMode.light => Brightness.light,
            ThemeMode.dark => Brightness.dark,
            ThemeMode.system => platform,
          };
          return MaterialApp(
            debugShowCheckedModeBanner: false,
            title: '翰林院',
            locale: const Locale('zh', 'CN'),
            supportedLocales: const [Locale('zh', 'CN'), Locale('en')],
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
            ],
            theme: buildAppTheme(brightness),
            home: const AppShell(),
          );
        },
      );
}

class AppShell extends StatefulWidget {
  const AppShell({super.key});
  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int selected = 0;

  /// Bumped on every tab selection so each page reloads real data
  /// instead of keeping its first-build state in the IndexedStack.
  int _refreshTick = 0;

  void _select(int index) => setState(() {
        selected = index;
        _refreshTick++;
      });

  @override
  Widget build(BuildContext context) {
    final pages = [
      HomeView(
          refreshTick: _refreshTick,
          onOpenConversations: () => _select(1),
          onOpenTasks: () => _select(2),
          onOpenArchive: () => _select(3)),
      ConversationsPage(refreshTick: _refreshTick),
      TaskCenterPage(refreshTick: _refreshTick),
      ArchiveView(refreshTick: _refreshTick),
    ];
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    return Scaffold(
      body: SafeArea(
          bottom: false, child: IndexedStack(index: selected, children: pages)),
      floatingActionButton: selected == 0
          ? FloatingActionButton.small(
              heroTag: 'settings',
              elevation: 0,
              backgroundColor: surfaceColor,
              foregroundColor: ink,
              onPressed: () => Navigator.of(context).push(
                  CupertinoPageRoute(builder: (_) => const SettingsView())),
              child: const Icon(Icons.settings_rounded, size: 20),
            )
          : null,
      bottomNavigationBar: keyboard
          ? null
          : SafeArea(
              minimum: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              top: false,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(28),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
                  child: Container(
                    decoration: BoxDecoration(
                      color: surfaceColor.withValues(alpha: .92),
                      borderRadius: BorderRadius.circular(28),
                      border: Border.all(color: line),
                      boxShadow: const [
                        BoxShadow(
                            color: Color(0x0D0D2848),
                            blurRadius: 20,
                            offset: Offset(0, 6))
                      ],
                    ),
                    child: NavigationBar(
                      height: 70,
                      backgroundColor: Colors.transparent,
                      elevation: 0,
                      selectedIndex: selected,
                      indicatorColor: blue.withValues(alpha: .11),
                      labelBehavior:
                          NavigationDestinationLabelBehavior.alwaysShow,
                      onDestinationSelected: _select,
                      destinations: const [
                        NavigationDestination(
                            icon: Icon(CupertinoIcons.square_grid_2x2),
                            selectedIcon:
                                Icon(CupertinoIcons.square_grid_2x2_fill),
                            label: '工作台'),
                        NavigationDestination(
                            icon: Icon(CupertinoIcons.chat_bubble_2),
                            selectedIcon:
                                Icon(CupertinoIcons.chat_bubble_2_fill),
                            label: '会话'),
                        NavigationDestination(
                            icon: Icon(CupertinoIcons.checkmark_circle),
                            selectedIcon:
                                Icon(CupertinoIcons.checkmark_circle_fill),
                            label: '任务'),
                        NavigationDestination(
                            icon: Icon(CupertinoIcons.archivebox),
                            selectedIcon: Icon(CupertinoIcons.archivebox_fill),
                            label: '档案'),
                      ],
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}

class _RecentItem {
  const _RecentItem(
      {required this.icon,
      required this.title,
      required this.detail,
      required this.timeMillis,
      required this.onTap});
  final IconData icon;
  final String title;
  final String detail;
  final int timeMillis;
  final VoidCallback onTap;
}

class HomeView extends StatefulWidget {
  const HomeView(
      {super.key,
      this.refreshTick = 0,
      required this.onOpenConversations,
      required this.onOpenTasks,
      required this.onOpenArchive});
  final int refreshTick;
  final VoidCallback onOpenConversations;
  final VoidCallback onOpenTasks;
  final VoidCallback onOpenArchive;
  @override
  State<HomeView> createState() => _HomeViewState();
}

class _HomeViewState extends State<HomeView> {
  List<_RecentItem> _recent = [];
  List<ModelMemberConfig> _members = [];
  int _conversationCount = 0;
  int _messageCount = 0;
  int _taskDone = 0;
  int _taskTotal = 0;
  bool _loadingRecent = true;

  @override
  void initState() {
    super.initState();
    _loadRecent();
  }

  @override
  void didUpdateWidget(HomeView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshTick != widget.refreshTick) _loadRecent();
  }

  /// Real recent activity: latest conversations and task executions,
  /// merged by time. No seeded entries.
  Future<void> _loadRecent() async {
    final members = await ModelMemberRepository().loadMembers();
    final results = await Future.wait([
      ConversationRepository()
          .syncMemberNames({for (final m in members) m.id: m.displayName}),
      TaskExecutionRepository().loadAllSnapshots(),
      TaskDraftRepository().loadDrafts(),
    ]);
    if (!mounted) return;
    final conversations = results[0] as List<Conversation>;
    final snapshots = results[1] as List<TaskExecutionSnapshot>;
    final drafts = results[2] as List<TaskDraftRecord>;
    final draftTitles = {for (final d in drafts) d.id: d.title};
    final items = <_RecentItem>[
      for (final c in conversations.where((c) => c.messages.isNotEmpty))
        _RecentItem(
          icon: c.isGroup
              ? CupertinoIcons.person_2
              : CupertinoIcons.chat_bubble_2,
          title: c.isGroup ? '${c.title}（群聊）' : c.title,
          detail: c.lastMessage!.isUser
              ? '我：${c.lastMessage!.content}'
              : '${c.lastMessage!.senderName}：${c.lastMessage!.content}',
          timeMillis: c.updatedAtMillis,
          onTap: () async {
            await Navigator.of(context).push(CupertinoPageRoute(
                builder: (_) => ChatPage(conversationId: c.id)));
            await _loadRecent();
          },
        ),
      for (final snapshot in snapshots)
        _RecentItem(
          icon: CupertinoIcons.checkmark_seal,
          title: draftTitles[snapshot.taskId] ?? '已删除的任务草稿',
          detail: '任务${switch (snapshot.status) {
            TaskRunStatus.completed => '已完成',
            TaskRunStatus.partial => '部分完成',
            TaskRunStatus.failed => '已失败',
            TaskRunStatus.cancelled => '已取消',
            TaskRunStatus.running => '执行中'
          }}'
              ' · 完成 ${snapshot.completedCount}/${snapshot.members.length}'
              '${snapshot.failedCount > 0 ? ' · 失败 ${snapshot.failedCount}' : ''}',
          timeMillis: snapshot.updatedAtMillis,
          onTap: widget.onOpenTasks,
        ),
    ]..sort((a, b) => b.timeMillis.compareTo(a.timeMillis));
    setState(() {
      _recent = items.take(5).toList();
      _members = members;
      _conversationCount = conversations.length;
      _messageCount =
          conversations.fold(0, (sum, c) => sum + c.messages.length);
      _taskTotal = snapshots.length;
      _taskDone =
          snapshots.where((s) => s.status == TaskRunStatus.completed).length;
      _loadingRecent = false;
    });
  }

  @override
  Widget build(BuildContext context) => PageScaffold(
        title: '工作台',
        children: [
          _WorkspaceHero(
              onOpenConversations: widget.onOpenConversations,
              onOpenTasks: widget.onOpenTasks),
          const SectionHeading('成员统计'),
          Surface(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 16),
            child: Row(children: [
              _StatCell(
                  label: '启用成员',
                  value:
                      '${_members.where((m) => m.enabled).length}/${_members.length}'),
              _StatCell(label: '会话', value: '$_conversationCount'),
              _StatCell(label: '消息', value: '$_messageCount'),
              _StatCell(label: '任务完成', value: '$_taskDone/$_taskTotal'),
            ]),
          ),
          if (_members.isNotEmpty) ...[
            const SizedBox(height: 10),
            Surface(
              padding: EdgeInsets.zero,
              child: Column(children: [
                for (var i = 0; i < _members.length; i++) ...[
                  if (i > 0) Divider(height: 1, indent: 68, color: line),
                  ListTile(
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                    leading: MemberAvatar(
                        name: _members[i].displayName,
                        size: 38,
                        available: _members[i].enabled),
                    title: Text(_members[i].displayName,
                        style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: ink)),
                    subtitle: Text(
                        _members[i].enabled
                            ? _members[i].modelId
                            : '已禁用 · ${_members[i].modelId}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 11, color: muted)),
                  ),
                ],
              ]),
            ),
          ],
          const SectionHeading('工作空间'),
          Surface(
              padding: EdgeInsets.zero,
              child: Column(children: [
                _QuickRow(
                    icon: CupertinoIcons.chat_bubble_2,
                    title: '会话',
                    detail: '与单个成员交流，或发起群聊讨论',
                    onTap: widget.onOpenConversations),
                Divider(height: 1, indent: 68, color: line),
                _QuickRow(
                    icon: CupertinoIcons.checkmark_seal,
                    title: '任务中心',
                    detail: '拆分目标、分配角色并追踪执行',
                    onTap: widget.onOpenTasks),
                Divider(height: 1, indent: 68, color: line),
                _QuickRow(
                    icon: CupertinoIcons.archivebox,
                    title: '档案',
                    detail: '集中查看沉淀的内容与交付物',
                    onTap: widget.onOpenArchive),
              ])),
          SectionHeading('最近动态',
              trailing: Text('RECENT',
                  style: TextStyle(
                      fontSize: 10,
                      letterSpacing: 1.1,
                      color: muted,
                      fontWeight: FontWeight.w600))),
          if (_loadingRecent)
            const Surface(
              padding: EdgeInsets.symmetric(horizontal: 18, vertical: 22),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_recent.isEmpty)
            Surface(
              padding: EdgeInsets.symmetric(horizontal: 18, vertical: 22),
              child: Row(children: [
                IconBadge(
                    icon: CupertinoIcons.waveform_path,
                    background: quietTint,
                    foreground: Color(0xFF7C91B4)),
                SizedBox(width: 13),
                Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                      Text('还没有动态',
                          style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: ink)),
                      SizedBox(height: 4),
                      Text('开始一次会话或执行一个任务后，进展会按时间出现在这里。',
                          style: TextStyle(
                              fontSize: 11, height: 1.5, color: muted)),
                    ])),
              ]),
            )
          else
            Surface(
              padding: EdgeInsets.zero,
              child: Column(children: [
                for (var i = 0; i < _recent.length; i++) ...[
                  if (i > 0) Divider(height: 1, indent: 68, color: line),
                  ListTile(
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
                    leading: IconBadge(
                        icon: _recent[i].icon,
                        size: 38,
                        background: quietTint,
                        foreground: ink),
                    title: Row(children: [
                      Expanded(
                        child: Text(_recent[i].title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: ink)),
                      ),
                      Text(formatChatTime(_recent[i].timeMillis),
                          style: TextStyle(fontSize: 10, color: muted)),
                    ]),
                    subtitle: Text(_recent[i].detail,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 11, color: muted)),
                    onTap: _recent[i].onTap,
                  ),
                ],
              ]),
            ),
        ],
      );
}

class _StatCell extends StatelessWidget {
  const _StatCell({required this.label, required this.value});
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) => Expanded(
        child: Column(children: [
          Text(value,
              style: TextStyle(
                  fontSize: 18, fontWeight: FontWeight.w700, color: ink)),
          const SizedBox(height: 4),
          Text(label, style: TextStyle(fontSize: 11, color: muted)),
        ]),
      );
}

class _WorkspaceHero extends StatelessWidget {
  const _WorkspaceHero(
      {required this.onOpenConversations, required this.onOpenTasks});
  final VoidCallback onOpenConversations;
  final VoidCallback onOpenTasks;

  @override
  Widget build(BuildContext context) => Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(28),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF243653), Color(0xFF17263F), Color(0xFF30486B)],
          ),
          boxShadow: const [
            BoxShadow(
                color: Color(0x1C203754), blurRadius: 24, offset: Offset(0, 11))
          ],
        ),
        child: Stack(children: [
          Positioned(
              right: -35,
              top: -58,
              child: Container(
                width: 190,
                height: 190,
                decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                        color: Colors.white.withValues(alpha: .08), width: 30)),
              )),
          Positioned(
              right: 30,
              bottom: -78,
              child: Container(
                width: 150,
                height: 150,
                decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white.withValues(alpha: .035)),
              )),
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 22, 22, 21),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: .12),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                          color: Colors.white.withValues(alpha: .12))),
                  child: const Icon(CupertinoIcons.sparkles,
                      color: Color(0xFFE1EAF8), size: 17),
                ),
                const SizedBox(width: 10),
                const Text('MODEL OFFICE',
                    style: TextStyle(
                        fontSize: 10,
                        letterSpacing: 2.0,
                        color: Color(0xFFB8C7DC),
                        fontWeight: FontWeight.w700)),
                const Spacer(),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: .09),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                          color: Colors.white.withValues(alpha: .1))),
                  child: const Text('CALM WORKSPACE',
                      style: TextStyle(
                          fontSize: 8,
                          letterSpacing: 1.1,
                          color: Color(0xFFD3DEED),
                          fontWeight: FontWeight.w600)),
                ),
              ]),
              const SizedBox(height: 25),
              const Text('让不同的模型，\n一起把事情做好。',
                  style: TextStyle(
                      fontSize: 26,
                      height: 1.32,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -.5,
                      color: Colors.white)),
              const SizedBox(height: 9),
              const Text('从交流、协作到交付，让每一步都有迹可循。',
                  style: TextStyle(
                      fontSize: 12, height: 1.6, color: Color(0xFFB8C7DC))),
              const SizedBox(height: 22),
              Row(children: [
                Expanded(
                    child: FilledButton.icon(
                  onPressed: onOpenConversations,
                  icon: const Icon(CupertinoIcons.arrow_up_right, size: 15),
                  label: const Text('进入会话'),
                  style: FilledButton.styleFrom(
                    foregroundColor: const Color(0xFF1B2A43),
                    backgroundColor: quietTint,
                    minimumSize: const Size(0, buttonHeight),
                    textStyle: const TextStyle(
                        fontSize: 12, fontWeight: FontWeight.w700),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14)),
                  ),
                )),
                const SizedBox(width: 10),
                Expanded(
                    child: OutlinedButton.icon(
                  onPressed: onOpenTasks,
                  icon: const Icon(CupertinoIcons.square_list, size: 15),
                  label: const Text('查看任务'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side:
                        BorderSide(color: Colors.white.withValues(alpha: .28)),
                    minimumSize: const Size(0, buttonHeight),
                    textStyle: const TextStyle(
                        fontSize: 12, fontWeight: FontWeight.w600),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14)),
                  ),
                )),
              ]),
            ]),
          ),
        ]),
      );
}

class _QuickRow extends StatelessWidget {
  const _QuickRow(
      {required this.icon,
      required this.title,
      required this.detail,
      required this.onTap});
  final IconData icon;
  final String title, detail;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
        leading: IconBadge(
            icon: icon, size: 38, background: quietTint, foreground: ink),
        title: Text(title,
            style: TextStyle(
                fontSize: 14, fontWeight: FontWeight.w600, color: ink)),
        subtitle: Text(detail, style: TextStyle(fontSize: 11, color: muted)),
        trailing: Icon(CupertinoIcons.chevron_right, size: 15, color: muted),
        onTap: onTap,
      );
}
