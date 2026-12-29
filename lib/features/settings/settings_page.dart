import 'dart:convert';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_theme.dart';
import '../../data/backup_service.dart';
import '../../data/role_preset_repository.dart';
import '../connectors/github_connector_page.dart';
import '../connectors/keenable_connector_page.dart';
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
                Divider(height: 1, indent: 68, color: line),
                ValueListenableBuilder<ThemeMode>(
                  valueListenable: appearanceMode,
                  builder: (context, mode, _) => _SettingsTile(
                    icon: CupertinoIcons.paintbrush,
                    title: '外观',
                    subtitle: appearanceLabel(mode),
                    onTap: () => _pickAppearance(context, mode),
                  ),
                ),
                Divider(height: 1, indent: 68, color: line),
                _SettingsTile(
                  icon: CupertinoIcons.person_crop_square,
                  title: '角色预置库',
                  subtitle: '预置与自定义角色 · 一段话定义',
                  onTap: () => Navigator.of(context).push(CupertinoPageRoute(
                      builder: (_) => const RoleLibraryPage())),
                ),
              ]),
            ),
            const SectionHeading('连接器'),
            Surface(
              padding: EdgeInsets.zero,
              child: Column(children: [
                _SettingsTile(
                  icon: CupertinoIcons.link,
                  title: 'GitHub',
                  subtitle: '只读读代码 · 加入群聊/任务讨论审查',
                  onTap: () => Navigator.of(context).push(
                    CupertinoPageRoute(
                        builder: (_) => const GitHubConnectorPage()),
                  ),
                ),
                Divider(height: 1, indent: 68, color: line),
                _SettingsTile(
                  icon: CupertinoIcons.globe,
                  title: 'Keenable 搜索',
                  subtitle: '联网搜索 · 群聊/任务回复前带来源',
                  onTap: () => Navigator.of(context).push(
                    CupertinoPageRoute(
                        builder: (_) => const KeenableConnectorPage()),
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
                  subtitle: '全数据一文件 · 含 API Key、GitHub 令牌与搜索 Key',
                  onTap: () => _exportBackup(context),
                ),
                Divider(height: 1, indent: 68, color: line),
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
                  applicationVersion: '2.5.0',
                  applicationLegalese: '多模型协作工作台',
                ),
              ),
            ),
            const SizedBox(height: 18),
            const Center(
              child: Text(
                '翰林院  ·  VERSION 2.5.0',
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

  Future<void> _pickAppearance(BuildContext context, ThemeMode current) async {
    final picked = await showModalBottomSheet<ThemeMode>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => SafeArea(
        top: false,
        child: Container(
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: surfaceColor,
            borderRadius: BorderRadius.circular(24),
          ),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            for (final mode in ThemeMode.values)
              ListTile(
                leading: Icon(
                    switch (mode) {
                      ThemeMode.light => CupertinoIcons.sun_max,
                      ThemeMode.dark => CupertinoIcons.moon,
                      ThemeMode.system => CupertinoIcons.circle_lefthalf_fill,
                    },
                    color: ink),
                title: Text(appearanceLabel(mode),
                    style: TextStyle(
                        fontSize: 15, fontWeight: FontWeight.w500, color: ink)),
                trailing: mode == current
                    ? const Icon(CupertinoIcons.checkmark, color: blue)
                    : null,
                onTap: () => Navigator.pop(sheetContext, mode),
              ),
          ]),
        ),
      ),
    );
    if (picked != null) await setAppearance(picked);
  }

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
          '备份文件含 ${exported.credentialCount} 个凭证明文（API Key、GitHub 令牌与搜索 Key），'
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
        leading:
            IconBadge(icon: icon, size: 38, iconSize: 19, background: iconTint),
        title: Text(title,
            style: TextStyle(
                fontSize: 14, fontWeight: FontWeight.w600, color: ink)),
        subtitle: Text(subtitle, style: TextStyle(fontSize: 11, color: muted)),
        trailing: Icon(CupertinoIcons.chevron_right, size: 15, color: muted),
        onTap: onTap,
      );
}

/// Pick a role from preset/custom library; definition is one paragraph
/// and copyable. Used by group roles and task assignment.
Future<RolePreset?> showRolePresetPicker(BuildContext context) async {
  final roles = await RolePresetRepository().loadAllRoles();
  if (!context.mounted) return null;
  return showModalBottomSheet<RolePreset>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) => SafeArea(
      top: false,
      child: Container(
        constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(sheetContext).height * .82),
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
        decoration: BoxDecoration(
          color: surfaceColor,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Align(
            alignment: Alignment.centerLeft,
            child: Text('选择角色',
                style: TextStyle(
                    fontSize: 18, fontWeight: FontWeight.w700, color: ink)),
          ),
          const SizedBox(height: 12),
          Flexible(
            child: ListView(shrinkWrap: true, children: [
              for (final role in roles)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(role.name,
                      style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: ink)),
                  subtitle: Text(role.definition,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style:
                          TextStyle(fontSize: 11, height: 1.5, color: muted)),
                  trailing: IconButton(
                    tooltip: '复制角色定义',
                    icon:
                        Icon(CupertinoIcons.doc_on_doc, size: 17, color: muted),
                    onPressed: () async {
                      await Clipboard.setData(
                          ClipboardData(text: role.definition));
                      if (sheetContext.mounted) {
                        ScaffoldMessenger.of(sheetContext).showSnackBar(
                            const SnackBar(content: Text('角色定义已复制')));
                      }
                    },
                  ),
                  onTap: () => Navigator.pop(sheetContext, role),
                ),
            ]),
          ),
        ]),
      ),
    ),
  );
}

class RoleLibraryPage extends StatefulWidget {
  const RoleLibraryPage({super.key});
  @override
  State<RoleLibraryPage> createState() => _RoleLibraryPageState();
}

class _RoleLibraryPageState extends State<RoleLibraryPage> {
  List<RolePreset> _custom = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final custom = await RolePresetRepository().loadCustomRoles();
    if (mounted) {
      setState(() {
        _custom = custom;
        _loading = false;
      });
    }
  }

  Future<void> _editRole([RolePreset? existing]) async {
    final name = TextEditingController(text: existing?.name ?? '');
    final definition = TextEditingController(text: existing?.definition ?? '');
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => SafeArea(
        top: false,
        child: Container(
          padding: EdgeInsets.fromLTRB(
              20, 18, 20, MediaQuery.viewInsetsOf(sheetContext).bottom + 24),
          decoration: BoxDecoration(
            color: canvas,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(existing == null ? '新建自定义角色' : '编辑自定义角色',
                    style: TextStyle(
                        fontSize: 20, fontWeight: FontWeight.w700, color: ink)),
                const SizedBox(height: 16),
                const FieldLabel('角色名'),
                TextField(
                    controller: name,
                    keyboardType: TextInputType.text,
                    decoration: appInputDecoration('如：法务审查')),
                const SizedBox(height: 14),
                const FieldLabel('角色定义（一段话）'),
                TextField(
                    controller: definition,
                    keyboardType: TextInputType.multiline,
                    minLines: 4,
                    maxLines: 8,
                    decoration: appInputDecoration('职责、产出、边界写成一段话')),
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  height: buttonHeight,
                  child: FilledButton(
                    onPressed: () => Navigator.pop(sheetContext, true),
                    style: FilledButton.styleFrom(
                        backgroundColor: ink,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(buttonRadius))),
                    child: const Text('保存角色'),
                  ),
                ),
              ]),
        ),
      ),
    );
    if (saved != true || name.text.trim().isEmpty) return;
    await RolePresetRepository().saveCustomRole(RolePreset(
        existing?.id ?? '', name.text.trim(), definition.text.trim(),
        isCustom: true));
    await _load();
  }

  Widget _roleTile(RolePreset role, {bool custom = false}) => Surface(
        padding: EdgeInsets.zero,
        child: ListTile(
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          title: Text(role.name,
              style: TextStyle(
                  fontSize: 14, fontWeight: FontWeight.w600, color: ink)),
          subtitle: Text(role.definition,
              style: TextStyle(fontSize: 11, height: 1.55, color: muted)),
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            IconButton(
              tooltip: '复制角色定义',
              icon: Icon(CupertinoIcons.doc_on_doc, size: 17, color: muted),
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: role.definition));
                if (mounted) {
                  ScaffoldMessenger.of(context)
                      .showSnackBar(const SnackBar(content: Text('角色定义已复制')));
                }
              },
            ),
            if (custom) ...[
              IconButton(
                tooltip: '编辑角色',
                icon: Icon(CupertinoIcons.pencil, size: 17, color: muted),
                onPressed: () => _editRole(role),
              ),
              IconButton(
                tooltip: '删除角色',
                icon: const Icon(CupertinoIcons.trash,
                    size: 17, color: Color(0xFFD9534F)),
                onPressed: () async {
                  await RolePresetRepository().deleteCustomRole(role.id);
                  await _load();
                },
              ),
            ],
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: canvas,
        appBar: AppBar(
          backgroundColor: canvas,
          surfaceTintColor: Colors.transparent,
          scrolledUnderElevation: 0,
          title: const Text('角色预置库',
              style: TextStyle(fontWeight: FontWeight.w700)),
          actions: [
            IconButton(
              tooltip: '新建自定义角色',
              onPressed: () => _editRole(),
              icon: const Icon(CupertinoIcons.plus),
            ),
          ],
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.fromLTRB(pageHorizontalPadding, 12,
                    pageHorizontalPadding, pageBottomPadding),
                children: [
                  const SectionHeading('预置角色', topPadding: 8),
                  for (final role in kRolePresets) ...[
                    _roleTile(role),
                    const SizedBox(height: 10),
                  ],
                  const SectionHeading('自定义角色'),
                  if (_custom.isEmpty)
                    Surface(
                      child: Text('还没有自定义角色，点右上角 + 新建。',
                          style: TextStyle(fontSize: 12, color: muted)),
                    )
                  else
                    for (final role in _custom) ...[
                      _roleTile(role, custom: true),
                      const SizedBox(height: 10),
                    ],
                ],
              ),
      );
}
