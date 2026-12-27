import 'features/tasks/task_center_page.dart';
import 'features/conversations/conversations_page.dart';
import 'features/archive/archive_page.dart';
import 'features/settings/settings_page.dart';
import 'dart:ui';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'core/theme/app_theme.dart';

export 'core/theme/app_theme.dart'
    show PageScaffold, SectionHeading, Surface, blue, canvas, ink, line, muted;

void main() => runApp(const ModelOfficeApp());

class ModelOfficeApp extends StatelessWidget {
  const ModelOfficeApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'Model Office',
        locale: const Locale('zh', 'CN'),
        supportedLocales: const [Locale('zh', 'CN'), Locale('en')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
        ],
        theme: buildAppTheme(),
        home: const AppShell(),
      );
}

class AppShell extends StatefulWidget {
  const AppShell({super.key});
  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int selected = 0;
  @override
  Widget build(BuildContext context) {
    final pages = [
      HomeView(
          onOpenConversations: () => setState(() => selected = 1),
          onOpenTasks: () => setState(() => selected = 2),
          onOpenArchive: () => setState(() => selected = 3)),
      const ConversationsPage(),
      const TaskCenterPage(),
      const ArchiveView(),
    ];
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    return Scaffold(
      body: SafeArea(
          bottom: false, child: IndexedStack(index: selected, children: pages)),
      floatingActionButton: selected == 0
          ? FloatingActionButton.small(
              heroTag: 'settings',
              elevation: 0,
              backgroundColor: Colors.white,
              foregroundColor: ink,
              onPressed: () => Navigator.of(context).push(
                  CupertinoPageRoute(builder: (_) => const SettingsView())),
              child: const Icon(Icons.settings_rounded, size: 20),
            )
          : null,
      bottomNavigationBar: keyboard
          ? null
          : SafeArea(
              minimum: const EdgeInsets.fromLTRB(20, 0, 20, 10),
              top: false,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(25),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
                  child: Container(
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: .91),
                      borderRadius: BorderRadius.circular(25),
                      border: Border.all(color: Colors.white, width: 1.2),
                      boxShadow: const [
                        BoxShadow(
                            color: Color(0x140D2848),
                            blurRadius: 28,
                            offset: Offset(0, 8))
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
                      onDestinationSelected: (v) =>
                          setState(() => selected = v),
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

class HomeView extends StatelessWidget {
  const HomeView(
      {super.key,
      required this.onOpenConversations,
      required this.onOpenTasks,
      required this.onOpenArchive});
  final VoidCallback onOpenConversations;
  final VoidCallback onOpenTasks;
  final VoidCallback onOpenArchive;

  @override
  Widget build(BuildContext context) => PageScaffold(
        title: '工作台',
        subtitle: '一个清晰、安静的多模型协作空间。',
        children: [
          _WorkspaceHero(
              onOpenConversations: onOpenConversations,
              onOpenTasks: onOpenTasks),
          const SectionHeading('工作空间'),
          Surface(
              padding: EdgeInsets.zero,
              child: Column(children: [
                _QuickRow(
                    icon: CupertinoIcons.chat_bubble_2,
                    title: '会话',
                    detail: '与单个成员交流，或发起群聊讨论',
                    onTap: onOpenConversations),
                const Divider(height: 1, indent: 68, color: line),
                _QuickRow(
                    icon: CupertinoIcons.checkmark_seal,
                    title: '任务中心',
                    detail: '拆分目标、分配角色并追踪执行',
                    onTap: onOpenTasks),
                const Divider(height: 1, indent: 68, color: line),
                _QuickRow(
                    icon: CupertinoIcons.archivebox,
                    title: '档案',
                    detail: '集中查看沉淀的内容与交付物',
                    onTap: onOpenArchive),
              ])),
          const SectionHeading('最近动态',
              trailing: Text('RECENT',
                  style: TextStyle(
                      fontSize: 10,
                      letterSpacing: 1.1,
                      color: muted,
                      fontWeight: FontWeight.w600))),
          const Surface(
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
                    Text('动态将在这里汇集',
                        style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: ink)),
                    SizedBox(height: 4),
                    Text('会话与任务产生的关键进展，会按时间整理。',
                        style:
                            TextStyle(fontSize: 11, height: 1.5, color: muted)),
                  ])),
            ]),
          ),
        ],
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
          borderRadius: BorderRadius.circular(26),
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
                      borderRadius: BorderRadius.circular(12),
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
                    backgroundColor: const Color(0xFFF3F6FB),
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
            icon: icon,
            size: 38,
            background: const Color(0xFFF0F4FA),
            foreground: ink),
        title: Text(title,
            style: const TextStyle(
                fontSize: 14, fontWeight: FontWeight.w600, color: ink)),
        subtitle:
            Text(detail, style: const TextStyle(fontSize: 11, color: muted)),
        trailing:
            const Icon(CupertinoIcons.chevron_right, size: 15, color: muted),
        onTap: onTap,
      );
}
