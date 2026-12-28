import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../members/member_management_page.dart';

class SettingsView extends StatelessWidget {
  const SettingsView({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: canvas,
        appBar: AppBar(
            title: const Text('设置',
                style: TextStyle(fontWeight: FontWeight.w700))),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(pageHorizontalPadding, 12,
              pageHorizontalPadding, pageBottomPadding),
          children: [
            const GradientHeader(
              icon: CupertinoIcons.slider_horizontal_3,
              title: '工作空间设置',
              detail: '管理协作成员、连接配置与应用偏好。',
            ),
            const SectionHeading('管理与偏好'),
            Surface(
              padding: EdgeInsets.zero,
              child: Column(children: [
                _SettingsTile(
                  icon: CupertinoIcons.person_2,
                  title: '成员管理',
                  subtitle: '管理成员、API 配置与模型',
                  onTap: () => Navigator.of(context).push(
                    CupertinoPageRoute(
                        builder: (_) => const MemberManagementPage()),
                  ),
                ),
                const Divider(height: 1, indent: 68, color: line),
                _SettingsTile(
                  icon: CupertinoIcons.paintbrush,
                  title: '外观',
                  subtitle: '浅色主题 · 深色后续接入',
                  onTap: () => showDialog<void>(
                    context: context,
                    builder: (dialogContext) => AlertDialog(
                      title: const Text('外观设置'),
                      content: const Text(
                          '当前版本使用浅色 Calm Workspace 主题。深色主题将在后续版本接入。'),
                      actions: [
                        TextButton(
                            onPressed: () => Navigator.pop(dialogContext),
                            child: const Text('知道了')),
                      ],
                    ),
                  ),
                ),
                const Divider(height: 1, indent: 68, color: line),
                _SettingsTile(
                  icon: CupertinoIcons.info_circle,
                  title: '关于 Model Office',
                  subtitle: '版本与项目信息',
                  onTap: () => showAboutDialog(
                    context: context,
                    applicationName: 'Model Office',
                    applicationVersion: '2.2.4',
                    applicationLegalese:
                        'Calm Workspace · Multi-model collaboration',
                  ),
                ),
              ]),
            ),
            const SizedBox(height: 18),
            const Center(
              child: Text(
                'MODEL OFFICE  ·  VERSION 2.2.4',
                style: TextStyle(
                    fontSize: 9,
                    letterSpacing: 1.15,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFFA3ADBA)),
              ),
            ),
          ],
        ),
      );
}

class _SettingsTile extends StatelessWidget {
  const _SettingsTile(
      {required this.icon,
      required this.title,
      required this.subtitle,
      this.onTap});
  final IconData icon;
  final String title, subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
        leading: IconBadge(
            icon: icon,
            size: 38,
            iconSize: 19,
            background: const Color(0xFFEAF1FF)),
        title: Text(title,
            style: const TextStyle(
                fontSize: 14, fontWeight: FontWeight.w600, color: ink)),
        subtitle:
            Text(subtitle, style: const TextStyle(fontSize: 11, color: muted)),
        trailing:
            const Icon(CupertinoIcons.chevron_right, size: 15, color: muted),
        onTap: onTap,
      );
}
