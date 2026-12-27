import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import '../members/member_management_page.dart';

const _ink = Color(0xFF17243A);
const _muted = Color(0xFF8491A3);
const _blue = Color(0xFF477DE8);
const _line = Color(0xFFE9EDF3);
const _canvas = Color(0xFFF4F6FA);

class SettingsView extends StatelessWidget {
  const SettingsView({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: _canvas,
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
            Text('工作空间设置', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: _ink)),
            SizedBox(height: 5),
            Text('管理协作成员、连接配置与应用偏好。', style: TextStyle(fontSize: 11, height: 1.55, color: _muted)),
          ])),
        ]),
      ),
      const _SettingsSectionHeading('管理与偏好'),
      _SettingsSurface(padding: EdgeInsets.zero, child: Column(children: [
        _SettingsTile(icon: CupertinoIcons.person_2, title: '成员管理', subtitle: '管理成员、API 配置与模型', onTap: () => Navigator.of(context).push(CupertinoPageRoute(builder: (_) => const MemberManagementPage()))),
        const Divider(height: 1, indent: 62, color: _line),
        _SettingsTile(icon: CupertinoIcons.paintbrush, title: '外观', subtitle: '浅色、深色与显示偏好', onTap: () => showDialog<void>(context: context, builder: (dialogContext) => AlertDialog(title: const Text('外观设置'), content: const Text('当前版本使用浅色 Calm Workspace 主题。深色主题将在后续版本接入。'), actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('知道了'))]))),
        const Divider(height: 1, indent: 62, color: _line),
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
  Widget build(BuildContext context) => ListTile(contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7), leading: Container(width: 38, height: 38, decoration: BoxDecoration(color: const Color(0xFFEAF1FF), borderRadius: BorderRadius.circular(12)), child: Icon(icon, size: 19, color: _blue)), title: Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _ink)), subtitle: Text(subtitle, style: const TextStyle(fontSize: 11, color: _muted)), trailing: const Icon(CupertinoIcons.chevron_right, size: 15, color: _muted), onTap: onTap);
}

class _SettingsSurface extends StatelessWidget {
  const _SettingsSurface({required this.child, this.padding = EdgeInsets.zero});
  final Widget child;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) => Container(
    padding: padding,
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22), border: Border.all(color: _line), boxShadow: const [BoxShadow(color: Color(0x070D2848), blurRadius: 18, offset: Offset(0, 5))]),
    child: Material(color: Colors.transparent, child: child),
  );
}
class _SettingsSectionHeading extends StatelessWidget {
  const _SettingsSectionHeading(this.title, {super.key});
  final String title;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(2, 24, 2, 12),
    child: Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: _ink)),
  );
}
