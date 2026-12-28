import 'dart:convert';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_theme.dart';
import '../../data/backup_service.dart';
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
                      content: const Text('当前版本使用浅色主题。深色主题将在后续版本接入。'),
                      actions: [
                        TextButton(
                            onPressed: () => Navigator.pop(dialogContext),
                            child: const Text('知道了')),
                      ],
                    ),
                  ),
                ),
              ]),
            ),
            const SectionHeading('数据'),
            Surface(
              padding: EdgeInsets.zero,
              child: Column(children: [
                _SettingsTile(
                  icon: CupertinoIcons.square_arrow_up,
                  title: '导出备份',
                  subtitle: '全数据一文件 · 含 API Key',
                  onTap: () => _exportBackup(context),
                ),
                const Divider(height: 1, indent: 68, color: line),
                _SettingsTile(
                  icon: CupertinoIcons.square_arrow_down,
                  title: '导入备份',
                  subtitle: '选 hanlin-backup 文件 · 覆盖当前数据',
                  onTap: () => _importBackup(context),
                ),
              ]),
            ),
            const SectionHeading('关于'),
            Surface(
              padding: EdgeInsets.zero,
              child: _SettingsTile(
                icon: CupertinoIcons.info_circle,
                title: '关于翰林院',
                subtitle: '版本与项目信息',
                onTap: () => showAboutDialog(
                  context: context,
                  applicationName: '翰林院',
                  applicationVersion: '2.3.0',
                  applicationLegalese: '多模型协作工作台',
                ),
              ),
            ),
            const SizedBox(height: 18),
            const Center(
              child: Text(
                '翰林院  ·  VERSION 2.3.0',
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

  static const _channel = MethodChannel('modeloffice/files');

  Future<void> _exportBackup(BuildContext context) async {
    final service = BackupService();
    final BackupExport exported;
    try {
      exported = await service.buildBackup();
    } catch (_) {
      if (context.mounted) _toast(context, '生成备份失败，请重试');
      return;
    }
    if (!context.mounted) return;
    final action = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('导出备份'),
        content: SelectableText(
          '${exported.summary.summaryLine}\n'
          '附件图片 ${exported.attachmentCount} 个'
          '${exported.missingAttachments > 0 ? '（${exported.missingAttachments} 个已丢失，未打包）' : ''}\n\n'
          '备份文件含 ${exported.credentialCount} 个 API Key 明文，'
          '只应自己保管，不要发给任何人。',
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('取消')),
          TextButton(
              onPressed: () => Navigator.pop(dialogContext, 'share'),
              child: const Text('分享')),
          FilledButton(
              onPressed: () => Navigator.pop(dialogContext, 'save'),
              child: const Text('保存到文件')),
        ],
      ),
    );
    if (action == null || !context.mounted) return;
    final now = DateTime.now();
    final stamp =
        '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}';
    final name = 'hanlin-backup-$stamp.json';
    try {
      final ok = await _channel.invokeMethod<bool>(
        action == 'save' ? 'saveFile' : 'shareFile',
        {'name': name, 'base64': base64Encode(utf8.encode(exported.json))},
      );
      if (context.mounted && ok == true) {
        _toast(context, action == 'save' ? '备份已保存' : '备份已分享');
      }
    } on PlatformException catch (error) {
      if (context.mounted) {
        _toast(context, error.message ?? '导出失败，请重试');
      }
    } catch (_) {
      if (context.mounted) _toast(context, '导出失败，请重试');
    }
  }

  Future<void> _importBackup(BuildContext context) async {
    final service = BackupService();
    final Map<dynamic, dynamic>? picked;
    try {
      picked = await _channel.invokeMapMethod<dynamic, dynamic>('pickBackup');
    } on PlatformException catch (error) {
      if (context.mounted) {
        _toast(context, error.message ?? '选择文件失败，请重试');
      }
      return;
    } catch (_) {
      if (context.mounted) _toast(context, '选择文件失败，请重试');
      return;
    }
    if (picked == null || !context.mounted) return;
    final base64Data = picked['base64']?.toString() ?? '';
    if (base64Data.isEmpty) {
      _toast(context, '文件是空的，请重新选择');
      return;
    }
    final BackupPreview preview;
    try {
      preview = service.parseBackup(utf8.decode(base64Decode(base64Data)));
    } on FormatException catch (error) {
      if (context.mounted) _toast(context, error.message);
      return;
    } catch (_) {
      if (context.mounted) _toast(context, '这不是翰林院备份文件');
      return;
    }
    if (!context.mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('导入备份'),
        content: SelectableText(preview.summaryText),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('取消')),
          FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('覆盖导入')),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    try {
      final report = await service.applyBackup(preview);
      if (!context.mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('导入完成'),
          content: SelectableText(report.summaryText),
          actions: [
            FilledButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('知道了')),
          ],
        ),
      );
    } catch (_) {
      if (context.mounted) {
        _toast(context, '导入失败，当前数据未被覆盖，请重试');
      }
    }
  }

  void _toast(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }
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
