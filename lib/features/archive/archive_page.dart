import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

const _ink = Color(0xFF17243A);
const _muted = Color(0xFF8491A3);
const _line = Color(0xFFE9EDF3);
const _canvas = Color(0xFFF4F6FA);

class ArchiveView extends StatelessWidget {
  const ArchiveView({super.key});
  @override
  Widget build(BuildContext context) => _ArchivePageScaffold(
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
      const _ArchiveSectionHeading('内容分类'),
      _ArchiveSurface(padding: EdgeInsets.zero, child: Column(children: [
        _ArchiveRow(icon: CupertinoIcons.doc_text, title: '文档与报告', count: '0 项'),
        const Divider(height: 1, indent: 64, color: line),
        _ArchiveRow(icon: CupertinoIcons.folder, title: '文件资料', count: '0 项'),
        const Divider(height: 1, indent: 64, color: line),
        _ArchiveRow(icon: CupertinoIcons.clock, title: '历史记录', count: '0 项'),
      ])),
      const _ArchiveSectionHeading('最近归档', trailing: Text('RECENT', style: TextStyle(fontSize: 10, letterSpacing: 1.1, color: muted, fontWeight: FontWeight.w600))),
      const _ArchiveSurface(
        padding: EdgeInsets.symmetric(horizontal: 22, vertical: 27),
        child: Column(children: [
          _ArchiveQuietIcon(icon: CupertinoIcons.tray, tint: Color(0xFF7C91B4)),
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
  const _ArchiveRow({required this.icon, required this.title, required this.count});
  final IconData icon;
  final String title, count;
  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
    leading: Icon(icon, color: muted),
    title: Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: ink)),
    trailing: Text(count, style: const TextStyle(fontSize: 12, color: muted)),
  );
}

class _ArchivePageScaffold extends StatelessWidget {
  const _ArchivePageScaffold({required this.title, required this.children, this.subtitle});
  final String title;
  final String? subtitle;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => CustomScrollView(slivers: [
    SliverToBoxAdapter(child: Padding(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 22),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: const TextStyle(fontSize: 30, height: 1.12, fontWeight: FontWeight.w700, letterSpacing: -.7, color: _ink)),
        if (subtitle != null) ...[const SizedBox(height: 7), Text(subtitle!, style: const TextStyle(fontSize: 13, color: _muted))],
      ]),
    )),
    SliverPadding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 36), sliver: SliverList(delegate: SliverChildListDelegate(children))),
  ]);
}
class _ArchiveSurface extends StatelessWidget {
  const _ArchiveSurface({super.key, required this.child, this.padding = const EdgeInsets.all(18), this.radius = 22});
  final Widget child;
  final EdgeInsets padding;
  final double radius;
  @override
  Widget build(BuildContext context) => Container(
    padding: padding,
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(radius), border: Border.all(color: _line), boxShadow: const [BoxShadow(color: Color(0x070D2848), blurRadius: 18, offset: Offset(0, 5))]),
    child: Material(color: Colors.transparent, child: child),
  );
}
class _ArchiveSectionHeading extends StatelessWidget {
  const _ArchiveSectionHeading(this.title, {super.key, this.trailing});
  final String title;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(2, 24, 2, 12),
    child: Row(children: [Expanded(child: Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: _ink))), if (trailing != null) trailing!]),
  );
}
class _ArchiveQuietIcon extends StatelessWidget {
  const _ArchiveQuietIcon({required this.icon, required this.tint});
  final IconData icon;
  final Color tint;
  @override
  Widget build(BuildContext context) => Container(
    width: 40, height: 40,
    decoration: BoxDecoration(color: const Color(0xFFF0F3F8), borderRadius: BorderRadius.circular(14)),
    child: Icon(icon, size: 18, color: tint),
  );
}
