import 'features/tasks/task_center_page.dart';
import 'features/conversations/conversations_page.dart';
import 'features/members/member_management_page.dart';
import 'dart:ui';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

const ink = Color(0xFF17243A);
const muted = Color(0xFF8491A3);
const canvas = Color(0xFFF4F6FA);
const blue = Color(0xFF477DE8);
const line = Color(0xFFE9EDF3);

void main() => runApp(const ModelOfficeApp());

class ModelOfficeApp extends StatelessWidget {
  const ModelOfficeApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'Model Office',
    theme: ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: canvas,
      colorScheme: ColorScheme.fromSeed(seedColor: blue, brightness: Brightness.light),
      fontFamily: null,
      splashFactory: NoSplash.splashFactory,
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: CupertinoPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.windows: CupertinoPageTransitionsBuilder(),
          TargetPlatform.linux: CupertinoPageTransitionsBuilder(),
        },
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: canvas,
        foregroundColor: ink,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: ink),
      ),
      dividerTheme: const DividerThemeData(
        color: line,
        thickness: 1,
        space: 1,
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: Colors.transparent,
        modalBackgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        titleTextStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: ink),
        contentTextStyle: const TextStyle(fontSize: 13, height: 1.55, color: muted),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: const Color(0xFF243653),
        contentTextStyle: const TextStyle(fontSize: 13, color: Colors.white),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        insetPadding: const EdgeInsets.fromLTRB(18, 0, 18, 14),
      ),
    ),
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
      HomeView(onOpenConversations: () => setState(() => selected = 1), onOpenTasks: () => setState(() => selected = 2), onOpenArchive: () => setState(() => selected = 3)),
      const ConversationsPage(), const TaskCenterPage(), const ArchiveView(),
    ];
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    return Scaffold(
      body: SafeArea(bottom: false, child: IndexedStack(index: selected, children: pages)),
      floatingActionButton: selected == 0 ? FloatingActionButton.small(
        heroTag: 'settings',
        elevation: 0,
        backgroundColor: Colors.white,
        foregroundColor: ink,
        onPressed: () => Navigator.of(context).push(CupertinoPageRoute(builder: (_) => const SettingsView())),
        child: const Icon(Icons.settings_rounded, size: 20),
      ) : null,
      bottomNavigationBar: keyboard ? null : SafeArea(
        minimum: const EdgeInsets.fromLTRB(18, 0, 18, 10),
        top: false,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(25),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
            child: Container(
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(.91),
                borderRadius: BorderRadius.circular(25),
                border: Border.all(color: Colors.white, width: 1.2),
                boxShadow: const [BoxShadow(color: Color(0x140D2848), blurRadius: 28, offset: Offset(0, 8))],
              ),
              child: NavigationBar(
                height: 70,
                backgroundColor: Colors.transparent,
                elevation: 0,
                selectedIndex: selected,
                indicatorColor: blue.withOpacity(.11),
                labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
                onDestinationSelected: (v) => setState(() => selected = v),
                destinations: const [
                  NavigationDestination(icon: Icon(CupertinoIcons.square_grid_2x2), selectedIcon: Icon(CupertinoIcons.square_grid_2x2_fill), label: '工作台'),
                  NavigationDestination(icon: Icon(CupertinoIcons.chat_bubble_2), selectedIcon: Icon(CupertinoIcons.chat_bubble_2_fill), label: '会话'),
                  NavigationDestination(icon: Icon(CupertinoIcons.checkmark_circle), selectedIcon: Icon(CupertinoIcons.checkmark_circle_fill), label: '任务'),
                  NavigationDestination(icon: Icon(CupertinoIcons.archivebox), selectedIcon: Icon(CupertinoIcons.archivebox_fill), label: '档案'),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class PageScaffold extends StatelessWidget {
  const PageScaffold({super.key, required this.title, required this.children, this.action, this.subtitle});
  final String title;
  final String? subtitle;
  final Widget? action;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => CustomScrollView(
    slivers: [
      SliverToBoxAdapter(child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 24, 22, 22),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: const TextStyle(fontSize: 30, height: 1.12, fontWeight: FontWeight.w700, letterSpacing: -.7, color: ink)),
            if (subtitle != null) ...[const SizedBox(height: 7), Text(subtitle!, style: const TextStyle(fontSize: 13, color: muted))],
          ])),
          if (action != null) action!,
        ]),
      )),
      SliverPadding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 36), sliver: SliverList(delegate: SliverChildListDelegate(children))),
    ],
  );
}

class Surface extends StatelessWidget {
  const Surface({super.key, required this.child, this.padding = const EdgeInsets.all(18), this.radius = 22});
  final Widget child;
  final EdgeInsets padding;
  final double radius;
  @override
  Widget build(BuildContext context) => Container(
    padding: padding,
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(radius), border: Border.all(color: line), boxShadow: const [BoxShadow(color: Color(0x070D2848), blurRadius: 18, offset: Offset(0, 5))]),
    child: Material(color: Colors.transparent, child: child),
  );
}

class SectionHeading extends StatelessWidget {
  const SectionHeading(this.title, {super.key, this.trailing});
  final String title;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(2, 24, 2, 12),
    child: Row(children: [Expanded(child: Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: ink))), if (trailing != null) trailing!]),
  );
}

class HomeView extends StatelessWidget {
  const HomeView({super.key, required this.onOpenConversations, required this.onOpenTasks, required this.onOpenArchive});
  final VoidCallback onOpenConversations;
  final VoidCallback onOpenTasks;
  final VoidCallback onOpenArchive;

  @override
  Widget build(BuildContext context) => PageScaffold(
    title: '工作台',
    subtitle: '一个清晰、安静的多模型协作空间。',
    children: [
      _WorkspaceHero(onOpenConversations: onOpenConversations, onOpenTasks: onOpenTasks),
      const SectionHeading('空间概览'),
      Row(children: const [
        Expanded(child: _MetricCard(value: '—', label: '模型成员', icon: CupertinoIcons.person_2)),
        SizedBox(width: 10),
        Expanded(child: _MetricCard(value: '—', label: '进行中任务', icon: CupertinoIcons.list_bullet)),
        SizedBox(width: 10),
        Expanded(child: _MetricCard(value: '—', label: '近期会话', icon: CupertinoIcons.bubble_left)),
      ]),
      const SectionHeading('工作空间'),
      Surface(padding: EdgeInsets.zero, child: Column(children: [
        _QuickRow(icon: CupertinoIcons.chat_bubble_2, title: '会话', detail: '与单个成员交流，或发起群聊讨论', onTap: onOpenConversations),
        const Divider(height: 1, indent: 68, color: line),
        _QuickRow(icon: CupertinoIcons.checkmark_seal, title: '任务中心', detail: '拆分目标、分配角色并追踪执行', onTap: onOpenTasks),
        const Divider(height: 1, indent: 68, color: line),
        _QuickRow(icon: CupertinoIcons.archivebox, title: '档案', detail: '集中查看沉淀的内容与交付物', onTap: onOpenArchive),
      ])),
      const SectionHeading('最近动态', trailing: Text('RECENT', style: TextStyle(fontSize: 10, letterSpacing: 1.1, color: muted, fontWeight: FontWeight.w600))),
      const Surface(
        padding: EdgeInsets.symmetric(horizontal: 18, vertical: 22),
        child: Row(children: [
          _QuietIcon(icon: CupertinoIcons.waveform_path, tint: Color(0xFF7C91B4)),
          SizedBox(width: 13),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('动态将在这里汇集', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: ink)),
            SizedBox(height: 4),
            Text('会话与任务产生的关键进展，会按时间整理。', style: TextStyle(fontSize: 11, height: 1.5, color: muted)),
          ])),
        ]),
      ),
    ],
  );
}

class _WorkspaceHero extends StatelessWidget {
  const _WorkspaceHero({required this.onOpenConversations, required this.onOpenTasks});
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
      boxShadow: const [BoxShadow(color: Color(0x1C203754), blurRadius: 24, offset: Offset(0, 11))],
    ),
    child: Stack(children: [
      Positioned(right: -35, top: -58, child: Container(
        width: 190, height: 190,
        decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.white.withOpacity(.08), width: 30)),
      )),
      Positioned(right: 30, bottom: -78, child: Container(
        width: 150, height: 150,
        decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withOpacity(.035)),
      )),
      Padding(
        padding: const EdgeInsets.fromLTRB(22, 22, 22, 21),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
              width: 34, height: 34,
              decoration: BoxDecoration(color: Colors.white.withOpacity(.12), borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.white.withOpacity(.12))),
              child: const Icon(CupertinoIcons.sparkles, color: Color(0xFFE1EAF8), size: 17),
            ),
            const SizedBox(width: 10),
            const Text('MODEL OFFICE', style: TextStyle(fontSize: 10, letterSpacing: 2.0, color: Color(0xFFB8C7DC), fontWeight: FontWeight.w700)),
            const Spacer(),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(color: Colors.white.withOpacity(.09), borderRadius: BorderRadius.circular(20), border: Border.all(color: Colors.white.withOpacity(.1))),
              child: const Text('CALM WORKSPACE', style: TextStyle(fontSize: 8, letterSpacing: 1.1, color: Color(0xFFD3DEED), fontWeight: FontWeight.w600)),
            ),
          ]),
          const SizedBox(height: 25),
          const Text('让不同的模型，\n一起把事情做好。', style: TextStyle(fontSize: 26, height: 1.32, fontWeight: FontWeight.w700, letterSpacing: -.5, color: Colors.white)),
          const SizedBox(height: 9),
          const Text('从交流、协作到交付，让每一步都有迹可循。', style: TextStyle(fontSize: 12, height: 1.6, color: Color(0xFFB8C7DC))),
          const SizedBox(height: 22),
          Row(children: [
            Expanded(child: FilledButton.icon(
              onPressed: onOpenConversations,
              icon: const Icon(CupertinoIcons.arrow_up_right, size: 15),
              label: const Text('进入会话'),
              style: FilledButton.styleFrom(
                foregroundColor: const Color(0xFF1B2A43),
                backgroundColor: const Color(0xFFF3F6FB),
                minimumSize: const Size(0, 44),
                textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
            )),
            const SizedBox(width: 10),
            Expanded(child: OutlinedButton.icon(
              onPressed: onOpenTasks,
              icon: const Icon(CupertinoIcons.square_list, size: 15),
              label: const Text('创建任务'),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                side: BorderSide(color: Colors.white.withOpacity(.28)),
                minimumSize: const Size(0, 44),
                textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
            )),
          ]),
        ]),
      ),
    ]),
  );
}

class _QuietIcon extends StatelessWidget {
  const _QuietIcon({required this.icon, required this.tint});
  final IconData icon;
  final Color tint;
  @override
  Widget build(BuildContext context) => Container(
    width: 40, height: 40,
    decoration: BoxDecoration(color: const Color(0xFFF0F3F8), borderRadius: BorderRadius.circular(14)),
    child: Icon(icon, size: 18, color: tint),
  );
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({required this.value, required this.label, required this.icon});
  final String value, label;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
    height: 76,
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: line),
      boxShadow: const [BoxShadow(color: Color(0x060D2848), blurRadius: 14, offset: Offset(0, 4))],
    ),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
      Icon(icon, size: 15, color: muted),
      Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Text(value, style: const TextStyle(fontSize: 18, height: 1, fontWeight: FontWeight.w700, color: ink)),
        const SizedBox(width: 5),
        Expanded(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 9, color: muted))),
      ]),
    ]),
  );
}

class _QuickRow extends StatelessWidget {
  const _QuickRow({required this.icon, required this.title, required this.detail, required this.onTap});
  final IconData icon;
  final String title, detail;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
    leading: Container(width: 38, height: 38, decoration: BoxDecoration(color: const Color(0xFFF0F4FA), borderRadius: BorderRadius.circular(12)), child: Icon(icon, size: 18, color: ink)),
    title: Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: ink)),
    subtitle: Text(detail, style: const TextStyle(fontSize: 11, color: muted)),
    trailing: const Icon(CupertinoIcons.chevron_right, size: 15, color: muted),
    onTap: onTap,
  );
}

class ArchiveView extends StatelessWidget {
  const ArchiveView({super.key});
  @override
  Widget build(BuildContext context) => PageScaffold(
    title: '档案',
    subtitle: '沉淀重要结论、交付物与历史记录。',
    children: [
      Container(
        padding: const EdgeInsets.fromLTRB(20, 21, 20, 20),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFE9EFF8), Color(0xFFF8FAFD)]),
          border: Border.all(color: const Color(0xFFE2E9F2)),
        ),
        child: Row(children: [
          Container(width: 50, height: 50, decoration: BoxDecoration(color: Colors.white.withOpacity(.85), borderRadius: BorderRadius.circular(17)), child: const Icon(CupertinoIcons.archivebox_fill, color: Color(0xFF617DAB), size: 23)),
          const SizedBox(width: 15),
          const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('你的知识与成果空间', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: ink)),
            SizedBox(height: 5),
            Text('将重要输出收纳在一起，方便回顾与继续使用。', style: TextStyle(fontSize: 11, height: 1.55, color: muted)),
          ])),
        ]),
      ),
      const SectionHeading('内容分类'),
      Surface(padding: EdgeInsets.zero, child: Column(children: [
        _ArchiveRow(icon: CupertinoIcons.doc_text, title: '文档与报告', count: '0 项', onTap: () => ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('暂无归档文档。')))),
        const Divider(height: 1, indent: 64, color: line),
        _ArchiveRow(icon: CupertinoIcons.folder, title: '文件资料', count: '0 项', onTap: () => ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('暂无归档文件。')))),
        const Divider(height: 1, indent: 64, color: line),
        _ArchiveRow(icon: CupertinoIcons.clock, title: '历史记录', count: '0 项', onTap: () => ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('暂无历史记录。')))),
      ])),
      const SectionHeading('最近归档', trailing: Text('RECENT', style: TextStyle(fontSize: 10, letterSpacing: 1.1, color: muted, fontWeight: FontWeight.w600))),
      const Surface(
        padding: EdgeInsets.symmetric(horizontal: 22, vertical: 27),
        child: Column(children: [
          _QuietIcon(icon: CupertinoIcons.tray, tint: Color(0xFF7C91B4)),
          SizedBox(height: 13),
          Text('这里暂时还很安静', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: ink)),
          SizedBox(height: 6),
          Text('任务交付物与重要会话内容归档后，会在这里按时间呈现。', textAlign: TextAlign.center, style: TextStyle(fontSize: 11, height: 1.6, color: muted)),
        ]),
      ),
    ],
  );
}

class _ArchiveRow extends StatelessWidget {
  const _ArchiveRow({required this.icon, required this.title, required this.count, required this.onTap});
  final IconData icon;
  final String title, count;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => ListTile(contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4), leading: Icon(icon, color: muted), title: Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: ink)), trailing: Row(mainAxisSize: MainAxisSize.min, children: [Text(count, style: const TextStyle(fontSize: 12, color: muted)), const SizedBox(width: 8), const Icon(CupertinoIcons.chevron_right, size: 14, color: muted)]), onTap: onTap);
}

class SettingsView extends StatelessWidget {
  const SettingsView({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: canvas,
    appBar: AppBar(title: const Text('设置', style: TextStyle(fontWeight: FontWeight.w700))),
    body: ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 36), children: [
      Container(
        padding: const EdgeInsets.fromLTRB(20, 21, 20, 20),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFE9EFF8), Color(0xFFF8FAFD)]),
          border: Border.all(color: const Color(0xFFE2E9F2)),
        ),
        child: Row(children: [
          Container(width: 48, height: 48, decoration: BoxDecoration(color: Colors.white.withOpacity(.9), borderRadius: BorderRadius.circular(16)), child: const Icon(CupertinoIcons.slider_horizontal_3, color: Color(0xFF617DAB), size: 22)),
          const SizedBox(width: 14),
          const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('工作空间设置', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: ink)),
            SizedBox(height: 5),
            Text('管理协作成员、连接配置与应用偏好。', style: TextStyle(fontSize: 11, height: 1.55, color: muted)),
          ])),
        ]),
      ),
      const SectionHeading('管理与偏好'),
      Surface(padding: EdgeInsets.zero, child: Column(children: [
        _SettingsTile(icon: CupertinoIcons.person_2, title: '成员管理', subtitle: '管理成员、API 配置与模型', onTap: () => Navigator.of(context).push(CupertinoPageRoute(builder: (_) => const MemberManagementPage()))),
        const Divider(height: 1, indent: 62, color: line),
        _SettingsTile(icon: CupertinoIcons.paintbrush, title: '外观', subtitle: '浅色、深色与显示偏好', onTap: () => showDialog<void>(context: context, builder: (dialogContext) => AlertDialog(title: const Text('外观设置'), content: const Text('当前版本使用浅色 Calm Workspace 主题。深色主题将在后续版本接入。'), actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('知道了'))]))),
        const Divider(height: 1, indent: 62, color: line),
        _SettingsTile(icon: CupertinoIcons.info_circle, title: '关于 Model Office', subtitle: '版本与项目信息', onTap: () => showAboutDialog(context: context, applicationName: 'Model Office', applicationVersion: '2.0.0', applicationLegalese: 'Calm Workspace · Multi-model collaboration')),
      ])),
      const SizedBox(height: 18),
      const Center(child: Text('MODEL OFFICE  ·  VERSION 2.0.0', style: TextStyle(fontSize: 9, letterSpacing: 1.15, fontWeight: FontWeight.w600, color: Color(0xFFA3ADBA)))),
    ]),
  );
}

class _SettingsTile extends StatelessWidget {
  const _SettingsTile({required this.icon, required this.title, required this.subtitle, this.onTap});
  final IconData icon;
  final String title, subtitle;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => ListTile(contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7), leading: Container(width: 38, height: 38, decoration: BoxDecoration(color: const Color(0xFFEAF1FF), borderRadius: BorderRadius.circular(12)), child: Icon(icon, size: 19, color: blue)), title: Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: ink)), subtitle: Text(subtitle, style: const TextStyle(fontSize: 11, color: muted)), trailing: const Icon(CupertinoIcons.chevron_right, size: 15, color: muted), onTap: onTap);
}

