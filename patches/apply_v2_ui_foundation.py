from pathlib import Path

# V2 UI foundation: this runs AFTER all legacy screen patches so no earlier
# generator can silently restore the five-tab shell.
screens = Path("lib/screens")
screens.mkdir(parents=True, exist_ok=True)

settings = r"""import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'members.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 28),
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(2, 8, 2, 22),
          child: Text('设置', style: TextStyle(
            fontSize: 32, height: 1.12, fontWeight: FontWeight.w700,
            letterSpacing: -0.7, color: Color(0xFF1C1C1E),
          )),
        ),
        _SettingsGroup(children: [
          _SettingsTile(
            icon: CupertinoIcons.person_2,
            title: '成员管理',
            subtitle: '管理模型成员、API 配置与模型',
            onTap: () => Navigator.of(context).push(
              CupertinoPageRoute<void>(builder: (_) => const _MemberManagementRoute()),
            ),
          ),
        ]),
        const SizedBox(height: 18),
        _SettingsGroup(children: const [
          _SettingsTile(
            icon: CupertinoIcons.paintbrush,
            title: '外观',
            subtitle: '主题与显示偏好',
            trailing: Text('跟随系统', style: TextStyle(fontSize: 13, color: Color(0xFF8E8E93))),
          ),
          _SettingsTile(
            icon: CupertinoIcons.info_circle,
            title: '关于 Model Office',
            subtitle: '版本与项目信息',
          ),
        ]),
      ],
    );
  }
}

class _MemberManagementRoute extends StatelessWidget {
  const _MemberManagementRoute();

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFFF4F6F9),
    appBar: AppBar(
      title: const Text('成员管理'),
      leading: IconButton(
        icon: const Icon(CupertinoIcons.back),
        onPressed: () => Navigator.of(context).pop(),
      ),
    ),
    body: const SafeArea(child: MembersPage()),
  );
}

class _SettingsGroup extends StatelessWidget {
  const _SettingsGroup({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: const Color(0xFFE9EDF2)),
    ),
    child: Column(children: [
      for (var i = 0; i < children.length; i++) ...[
        if (i > 0) const Divider(height: 1, indent: 58),
        children[i],
      ],
    ]),
  );
}

class _SettingsTile extends StatelessWidget {
  const _SettingsTile({
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
  });
  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
    leading: Container(
      width: 38, height: 38,
      decoration: BoxDecoration(
        color: const Color(0xFFEAF2FF),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(icon, size: 19, color: const Color(0xFF1677F9)),
    ),
    title: Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
    subtitle: subtitle == null ? null : Text(subtitle!, style: const TextStyle(fontSize: 12, color: Color(0xFF8E8E93))),
    trailing: trailing ?? const Icon(CupertinoIcons.chevron_right, size: 16, color: Color(0xFFC7C7CC)),
    onTap: onTap,
  );
}
"""
(screens / "settings.dart").write_text(settings)

shell = r"""import 'dart:ui' as ui;
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../state/app_controller.dart';
import 'home.dart';
import 'chats.dart';
import 'tasks.dart';
import 'archive.dart';
import 'settings.dart';

class MainShell extends StatefulWidget {
  const MainShell({super.key});
  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int index = 0;
  final pages = const [HomePage(), ChatsPage(), TasksPage(), ArchivePage()];

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<AppController>();
    final dark = Theme.of(context).brightness == Brightness.dark;
    final keyboardVisible = MediaQuery.viewInsetsOf(context).bottom > 0;
    return Scaffold(
      extendBody: true,
      body: SafeArea(
        bottom: false,
        child: controller.loading
          ? const Center(child: CupertinoActivityIndicator())
          : IndexedStack(index: index, children: pages),
      ),
      bottomNavigationBar: keyboardVisible ? null : SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 0, 16, 9),
        top: false,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(25),
          child: BackdropFilter(
            filter: ui.ImageFilter.blur(sigmaX: 24, sigmaY: 24),
            child: Container(
              decoration: BoxDecoration(
                color: dark ? const Color(0xD91D2732) : const Color(0xEFFFFFFF),
                borderRadius: BorderRadius.circular(25),
                border: Border.all(color: dark ? Colors.white.withOpacity(.13) : const Color(0xFFFFFFFF)),
                boxShadow: const [BoxShadow(color: Color(0x160D2438), blurRadius: 26, offset: Offset(0, 8))],
              ),
              child: NavigationBar(
                height: 70,
                elevation: 0,
                backgroundColor: Colors.transparent,
                indicatorColor: Theme.of(context).colorScheme.primary.withOpacity(.11),
                selectedIndex: index,
                onDestinationSelected: (value) => setState(() => index = value),
                labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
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
      floatingActionButton: index == 0 ? FloatingActionButton.small(
        heroTag: 'model-office-settings',
        elevation: 1,
        backgroundColor: dark ? const Color(0xFF303B48) : Colors.white,
        foregroundColor: const Color(0xFF526477),
        onPressed: () => Navigator.of(context).push(
          CupertinoPageRoute<void>(builder: (_) => const Scaffold(
            backgroundColor: Color(0xFFF4F6F9),
            body: SafeArea(child: SettingsPage()),
          )),
        ),
        child: const Icon(Icons.settings_rounded),
      ) : null,
    );
  }
}

Widget pageTitle(String title, {Widget? action}) => Padding(
  padding: const EdgeInsets.fromLTRB(20, 18, 16, 14),
  child: Row(
    crossAxisAlignment: CrossAxisAlignment.center,
    children: [
      Expanded(child: Text(title, style: const TextStyle(
        fontSize: 24, height: 1.2, fontWeight: FontWeight.w700,
        letterSpacing: -0.35, color: Color(0xFF17233D),
      ))),
      if (action != null) action,
    ],
  ),
);
"""
(screens / "shell.dart").write_text(shell)

# Hard assertions: fail CI if legacy navigation or a top-level MembersPage returns.
written = (screens / "shell.dart").read_text()
assert "final pages = const [HomePage(), ChatsPage(), TasksPage(), ArchivePage()]" in written
assert written.count("NavigationDestination(") == 4
assert "MembersPage" not in written
assert "SettingsPage" in written
assert "keyboardVisible ? null" in written
print("V2 UI shell verified: four destinations; member management moved to Settings; navigation hides for keyboard.")
