import 'features/tasks/task_center_page.dart';
import 'features/conversations/conversations_page.dart';
import 'features/archive/archive_page.dart';
import 'features/settings/settings_page.dart';
import 'dart:ui';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
  // Edge-to-edge: content draws behind transparent status/navigation
  // bars; SafeArea insets keep content clear of the gesture area.
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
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
            // One immersive overlay style for every route, dialog and
            // sheet: transparent bars, icon contrast follows the
            // resolved appearance (light/dark/system).
            builder: (context, child) =>
                AnnotatedRegion<SystemUiOverlayStyle>(
              value: immersiveOverlayStyle(brightness),
              child: child ?? const SizedBox.shrink(),
            ),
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
  int _todayConversations = 0;
  int _runningTasks = 0;
  int _archiveTotal = 0;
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
      final now = DateTime.now();
      final todayStart =
          DateTime(now.year, now.month, now.day).millisecondsSinceEpoch;
      _todayConversations = conversations
          .where((c) => c.messages.any((m) => m.createdAtMillis >= todayStart))
          .length;
      _runningTasks =
          snapshots.where((s) => s.status == TaskRunStatus.running).length;
      _archiveTotal = snapshots.length +
          conversations.where((c) => c.messages.isNotEmpty).length;
      _loadingRecent = false;
    });
  }

  @override
  Widget build(BuildContext context) => PageScaffold(
        title: '工作台',
        // Settings lives in the title row, top-right, aligned with
        // the title — never floating over content.
        action: IconButton(
          tooltip: '设置',
          onPressed: () => Navigator.of(context).push(
              CupertinoPageRoute(builder: (_) => const SettingsView())),
          style: IconButton.styleFrom(
            backgroundColor: surfaceColor,
            foregroundColor: ink,
            shape: CircleBorder(side: BorderSide(color: line)),
            fixedSize: const Size(40, 40),
          ),
          icon: const Icon(Icons.settings_rounded, size: 20),
        ),
        children: [
          Row(children: [
            _DataCard(
                icon: CupertinoIcons.chat_bubble_2,
                value: '$_todayConversations',
                label: '今日对话',
                onTap: widget.onOpenConversations),
            const SizedBox(width: 10),
            _DataCard(
                icon: CupertinoIcons.checkmark_seal,
                value: '$_runningTasks',
                label: '进行中任务',
                onTap: widget.onOpenTasks),
            const SizedBox(width: 10),
            _DataCard(
                icon: CupertinoIcons.archivebox,
                value: '$_archiveTotal',
                label: '档案总数',
                onTap: widget.onOpenArchive),
          ]),
          const SectionHeading('成员'),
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
                        '${_members[i].apiProfileName} · ${_members[i].modelId}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 11, color: muted)),
                    trailing: Text(_members[i].enabled ? '启用' : '已禁用',
                        style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: _members[i].enabled ? blue : muted)),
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

class _DataCard extends StatelessWidget {
  const _DataCard(
      {required this.icon,
      required this.value,
      required this.label,
      required this.onTap});
  final IconData icon;
  final String value, label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Expanded(
        child: GestureDetector(
          onTap: onTap,
          child: Surface(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 13),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              IconBadge(icon: icon, size: 32, iconSize: 16),
              const SizedBox(height: 12),
              Text(value,
                  style: TextStyle(
                      fontSize: 22, fontWeight: FontWeight.w700, color: ink)),
              const SizedBox(height: 3),
              Text(label, style: TextStyle(fontSize: 11, color: muted)),
            ]),
          ),
        ),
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
