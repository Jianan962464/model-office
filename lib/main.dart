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
      appBarTheme: const AppBarTheme(backgroundColor: canvas, foregroundColor: ink, elevation: 0),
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
  final pages = const [HomeView(), ConversationsPage(), TaskCenterPage(), ArchiveView()];
  @override
  Widget build(BuildContext context) {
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
        padding: const EdgeInsets.fromLTRB(22, 18, 22, 20),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: const TextStyle(fontSize: 30, height: 1.12, fontWeight: FontWeight.w700, letterSpacing: -.7, color: ink)),
            if (subtitle != null) ...[const SizedBox(height: 7), Text(subtitle!, style: const TextStyle(fontSize: 13, color: muted))],
          ])),
          if (action != null) action!,
        ]),
      )),
      SliverPadding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 30), sliver: SliverList(delegate: SliverChildListDelegate(children))),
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
  const HomeView({super.key});
  @override
  Widget build(BuildContext context) => PageScaffold(
    title: '工作台',
    subtitle: '让多个模型，在同一个空间协作。',
    children: [
      Surface(
        padding: const EdgeInsets.all(22),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [Container(width: 38, height: 38, decoration: BoxDecoration(color: blue.withOpacity(.1), borderRadius: BorderRadius.circular(13)), child: const Icon(CupertinoIcons.sparkles, color: blue)), const SizedBox(width: 11), const Text('MODEL OFFICE', style: TextStyle(fontSize: 11, letterSpacing: 1.5, color: muted, fontWeight: FontWeight.w700))]),
          const SizedBox(height: 20),
          const Text('把复杂问题，\\n交给一组模型。', style: TextStyle(fontSize: 27, height: 1.28, fontWeight: FontWeight.w700, letterSpacing: -.7, color: ink)),
          const SizedBox(height: 10),
          const Text('从一次对话开始，逐步形成可追踪的协作流程。', style: TextStyle(color: muted, fontSize: 13, height: 1.6)),
          const SizedBox(height: 20),
          Row(children: [
            Expanded(child: FilledButton.icon(onPressed: () {}, icon: const Icon(CupertinoIcons.chat_bubble_text, size: 17), label: const Text('开始会话'), style: FilledButton.styleFrom(backgroundColor: ink, minimumSize: const Size(0, 46), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))))),
            const SizedBox(width: 10),
            OutlinedButton(onPressed: () {}, style: OutlinedButton.styleFrom(minimumSize: const Size(52, 46), side: const BorderSide(color: line), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))), child: const Icon(CupertinoIcons.arrow_up_right, size: 18, color: ink)),
          ]),
        ]),
      ),
      const SectionHeading('空间概览'),
      Row(children: const [
        Expanded(child: _MetricCard(value: '0', label: '模型成员', icon: CupertinoIcons.person_2)),
        SizedBox(width: 10),
        Expanded(child: _MetricCard(value: '0', label: '进行中任务', icon: CupertinoIcons.list_bullet)),
        SizedBox(width: 10),
        Expanded(child: _MetricCard(value: '0', label: '近期会话', icon: CupertinoIcons.bubble_left)),
      ]),
      const SectionHeading('快速入口'),
      Surface(padding: EdgeInsets.zero, child: Column(children: const [
        _QuickRow(icon: CupertinoIcons.chat_bubble_2, title: '会话空间', detail: '继续与模型成员交流'),
        Divider(height: 1, indent: 58, color: line),
        _QuickRow(icon: CupertinoIcons.checkmark_seal, title: '任务中心', detail: '组织多模型分工执行'),
        Divider(height: 1, indent: 58, color: line),
        _QuickRow(icon: CupertinoIcons.archivebox, title: '资料档案', detail: '查看沉淀的输出与文件'),
      ])),
      const SectionHeading('最近动态', trailing: Text('暂无记录', style: TextStyle(fontSize: 12, color: muted))),
      const Surface(child: Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Center(child: Text('新的协作动态会显示在这里', style: TextStyle(fontSize: 13, color: muted))))),
    ],
  );
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({required this.value, required this.label, required this.icon});
  final String value, label;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Surface(padding: const EdgeInsets.fromLTRB(12, 14, 10, 13), radius: 18, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Icon(icon, size: 17, color: muted), const SizedBox(height: 11),
    Text(value, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: ink)),
    const SizedBox(height: 2), Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10, color: muted)),
  ]));
}

class _QuickRow extends StatelessWidget {
  const _QuickRow({required this.icon, required this.title, required this.detail});
  final IconData icon;
  final String title, detail;
  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
    leading: Container(width: 38, height: 38, decoration: BoxDecoration(color: const Color(0xFFF0F4FA), borderRadius: BorderRadius.circular(12)), child: Icon(icon, size: 18, color: ink)),
    title: Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: ink)),
    subtitle: Text(detail, style: const TextStyle(fontSize: 11, color: muted)),
    trailing: const Icon(CupertinoIcons.chevron_right, size: 15, color: muted),
  );
}

class ConversationsView extends StatelessWidget {
  const ConversationsView({super.key});
  @override
  Widget build(BuildContext context) => PageScaffold(
    title: '会话',
    subtitle: '单聊与群聊，统一收纳在这里。',
    action: IconButton(onPressed: () {}, icon: const Icon(CupertinoIcons.square_pencil, color: ink)),
    children: [
      Surface(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 3), child: const Row(children: [Icon(CupertinoIcons.search, size: 18, color: muted), SizedBox(width: 9), Expanded(child: TextField(decoration: InputDecoration(hintText: '搜索会话', border: InputBorder.none, hintStyle: TextStyle(color: muted, fontSize: 13))))])),
      const SectionHeading('最近会话'),
      const _EmptyState(icon: CupertinoIcons.chat_bubble_2, title: '还没有会话', detail: '添加模型成员后，即可开始单聊或创建群聊。'),
    ],
  );
}

class TasksView extends StatelessWidget {
  const TasksView({super.key});
  @override
  Widget build(BuildContext context) => PageScaffold(
    title: '任务',
    subtitle: '把目标拆解为清晰、可追踪的协作。',
    action: IconButton(onPressed: () {}, icon: const Icon(CupertinoIcons.plus, color: ink)),
    children: const [
      Surface(child: Row(children: [Expanded(child: _TaskFilter(label: '全部', active: true)), Expanded(child: _TaskFilter(label: '进行中')), Expanded(child: _TaskFilter(label: '已完成'))])),
      SizedBox(height: 24),
      _EmptyState(icon: CupertinoIcons.checkmark_circle, title: '暂无任务', detail: '创建任务后，可为模型成员分配职责并查看执行结果。'),
    ],
  );
}

class _TaskFilter extends StatelessWidget {
  const _TaskFilter({required this.label, this.active = false});
  final String label;
  final bool active;
  @override
  Widget build(BuildContext context) => Container(padding: const EdgeInsets.symmetric(vertical: 9), decoration: BoxDecoration(color: active ? blue.withOpacity(.1) : Colors.transparent, borderRadius: BorderRadius.circular(11)), child: Center(child: Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: active ? blue : muted))));
}

class ArchiveView extends StatelessWidget {
  const ArchiveView({super.key});
  @override
  Widget build(BuildContext context) => PageScaffold(
    title: '档案',
    subtitle: '沉淀重要结论、交付物与历史记录。',
    children: const [
      Surface(padding: EdgeInsets.zero, child: Column(children: [
        _ArchiveRow(icon: CupertinoIcons.doc_text, title: '文档与报告', count: '0 项'),
        Divider(height: 1, indent: 58, color: line),
        _ArchiveRow(icon: CupertinoIcons.folder, title: '文件资料', count: '0 项'),
        Divider(height: 1, indent: 58, color: line),
        _ArchiveRow(icon: CupertinoIcons.clock, title: '历史记录', count: '0 项'),
      ])),
      SizedBox(height: 24),
      _EmptyState(icon: CupertinoIcons.archivebox, title: '档案空间已就绪', detail: '任务交付物与重要会话内容将在这里归档。'),
    ],
  );
}

class _ArchiveRow extends StatelessWidget {
  const _ArchiveRow({required this.icon, required this.title, required this.count});
  final IconData icon;
  final String title, count;
  @override
  Widget build(BuildContext context) => ListTile(contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4), leading: Icon(icon, color: muted), title: Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: ink)), trailing: Row(mainAxisSize: MainAxisSize.min, children: [Text(count, style: const TextStyle(fontSize: 12, color: muted)), const SizedBox(width: 8), const Icon(CupertinoIcons.chevron_right, size: 14, color: muted)]));
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.icon, required this.title, required this.detail});
  final IconData icon;
  final String title, detail;
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.symmetric(vertical: 42, horizontal: 24), child: Column(children: [
    Container(width: 62, height: 62, decoration: BoxDecoration(color: const Color(0xFFEAF0FA), borderRadius: BorderRadius.circular(21)), child: Icon(icon, size: 26, color: blue)),
    const SizedBox(height: 17), Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: ink)),
    const SizedBox(height: 7), Text(detail, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, height: 1.6, color: muted)),
  ]));
}

class SettingsView extends StatelessWidget {
  const SettingsView({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: canvas,
    appBar: AppBar(title: const Text('设置', style: TextStyle(fontWeight: FontWeight.w700))),
    body: ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 30), children: [
      Surface(padding: EdgeInsets.zero, child: Column(children: [
        _SettingsTile(icon: CupertinoIcons.person_2, title: '成员管理', subtitle: '管理成员、API 配置与模型', onTap: () => Navigator.of(context).push(CupertinoPageRoute(builder: (_) => const MemberManagementPage()))),
        const Divider(height: 1, indent: 62, color: line),
        const _SettingsTile(icon: CupertinoIcons.paintbrush, title: '外观', subtitle: '浅色、深色与显示偏好'),
        const Divider(height: 1, indent: 62, color: line),
        const _SettingsTile(icon: CupertinoIcons.info_circle, title: '关于 Model Office', subtitle: '版本与项目信息'),
      ])),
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

class MemberManagementView extends StatefulWidget {
  const MemberManagementView({super.key});
  @override
  State<MemberManagementView> createState() => _MemberManagementViewState();
}
class _MemberManagementViewState extends State<MemberManagementView> {
  int section = 0;
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: canvas,
    appBar: AppBar(title: const Text('成员管理', style: TextStyle(fontWeight: FontWeight.w700)), actions: [IconButton(onPressed: () {}, icon: const Icon(CupertinoIcons.plus))]),
    body: ListView(padding: const EdgeInsets.fromLTRB(20, 10, 20, 28), children: [
      Row(children: const [Expanded(child: _MetricCard(value: '0', label: '全部成员', icon: CupertinoIcons.person_2)), SizedBox(width: 10), Expanded(child: _MetricCard(value: '0', label: '已启用成员', icon: CupertinoIcons.checkmark_circle))]),
      const SizedBox(height: 22),
      Surface(padding: const EdgeInsets.all(5), child: Row(children: [
        _MemberTab(title: '全部成员', active: section == 0, onTap: () => setState(() => section = 0)),
        _MemberTab(title: 'API 配置', active: section == 1, onTap: () => setState(() => section = 1)),
        _MemberTab(title: '模型管理', active: section == 2, onTap: () => setState(() => section = 2)),
      ])),
      const SizedBox(height: 18),
      if (section == 0) const _EmptyState(icon: CupertinoIcons.person_2, title: '还没有模型成员', detail: '添加 API 配置并选择模型，创建你的第一个成员。')
      else if (section == 1) _ManagementPlaceholder(title: 'API 配置', detail: '集中管理供应商、Base URL 与共享 API Key。', button: '添加 API 配置')
      else _ManagementPlaceholder(title: '模型管理', detail: '管理已创建的模型成员及其模型参数。', button: '添加模型成员'),
    ]),
  );
}

class _MemberTab extends StatelessWidget {
  const _MemberTab({required this.title, required this.active, required this.onTap});
  final String title;
  final bool active;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Expanded(child: GestureDetector(onTap: onTap, child: AnimatedContainer(duration: const Duration(milliseconds: 180), padding: const EdgeInsets.symmetric(vertical: 11), decoration: BoxDecoration(color: active ? blue.withOpacity(.1) : Colors.transparent, borderRadius: BorderRadius.circular(13)), child: Center(child: Text(title, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: active ? blue : muted))))));
}

class _ManagementPlaceholder extends StatelessWidget {
  const _ManagementPlaceholder({required this.title, required this.detail, required this.button});
  final String title, detail, button;
  @override
  Widget build(BuildContext context) => Surface(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: ink)),
    const SizedBox(height: 8), Text(detail, style: const TextStyle(fontSize: 12, color: muted, height: 1.6)),
    const SizedBox(height: 18), SizedBox(width: double.infinity, child: OutlinedButton.icon(onPressed: () {}, icon: const Icon(CupertinoIcons.plus, size: 16), label: Text(button), style: OutlinedButton.styleFrom(foregroundColor: blue, side: BorderSide(color: blue.withOpacity(.25)), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)), padding: const EdgeInsets.symmetric(vertical: 13)))),
  ]));
}
