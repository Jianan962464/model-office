import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

class ArchiveView extends StatelessWidget {
  const ArchiveView({super.key});

  @override
  Widget build(BuildContext context) => const PageScaffold(
        title: '档案',
        subtitle: '沉淀重要结论、交付物与历史记录。',
        children: [
          GradientHeader(
            icon: CupertinoIcons.archivebox_fill,
            title: '你的知识与成果空间',
            detail: '将重要输出收纳在一起，方便回顾与继续使用。',
          ),
          SectionHeading('内容分类'),
          Surface(
            padding: EdgeInsets.zero,
            child: Column(children: [
              _ArchiveRow(
                  icon: CupertinoIcons.doc_text, title: '文档与报告', count: '0 项'),
              Divider(height: 1, indent: 68, color: line),
              _ArchiveRow(
                  icon: CupertinoIcons.folder, title: '文件资料', count: '0 项'),
              Divider(height: 1, indent: 68, color: line),
              _ArchiveRow(
                  icon: CupertinoIcons.clock, title: '历史记录', count: '0 项'),
            ]),
          ),
          SectionHeading(
            '最近归档',
            trailing: Text(
              'RECENT',
              style: TextStyle(
                  fontSize: 10,
                  letterSpacing: 1.1,
                  color: muted,
                  fontWeight: FontWeight.w600),
            ),
          ),
          EmptyState(
            icon: CupertinoIcons.tray,
            title: '这里暂时还很安静',
            detail: '任务交付物与重要会话内容归档后，会在这里按时间呈现。',
          ),
        ],
      );
}

class _ArchiveRow extends StatelessWidget {
  const _ArchiveRow(
      {required this.icon, required this.title, required this.count});
  final IconData icon;
  final String title, count;

  @override
  Widget build(BuildContext context) => ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
        leading: IconBadge(
            icon: icon, size: 38, background: quietTint, foreground: muted),
        title: Text(title,
            style: const TextStyle(
                fontSize: 14, fontWeight: FontWeight.w600, color: ink)),
        trailing:
            Text(count, style: const TextStyle(fontSize: 12, color: muted)),
      );
}
