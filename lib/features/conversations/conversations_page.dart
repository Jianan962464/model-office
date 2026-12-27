import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

const _ink = Color(0xFF17243A);
const _muted = Color(0xFF8491A3);
const _blue = Color(0xFF477DE8);
const _line = Color(0xFFE9EDF3);
const _canvas = Color(0xFFF4F6FA);

enum ConversationKind { all, single, group }

class ConversationsPage extends StatefulWidget {
  const ConversationsPage({super.key});
  @override
  State<ConversationsPage> createState() => _ConversationsPageState();
}

class _ConversationsPageState extends State<ConversationsPage> {
  ConversationKind _kind = ConversationKind.all;
  final _search = TextEditingController();

  @override
  void dispose() { _search.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: _canvas,
    body: SafeArea(bottom: false, child: CustomScrollView(slivers: [
      SliverToBoxAdapter(child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 22),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('会话', style: TextStyle(fontSize: 30, fontWeight: FontWeight.w700, letterSpacing: -.7, color: _ink)),
            SizedBox(height: 7),
            Text('单聊与群聊，统一收纳在这里。', style: TextStyle(fontSize: 13, color: _muted)),
          ])),
          IconButton(onPressed: _showCreateMenu, icon: const Icon(CupertinoIcons.square_pencil, color: _ink)),
        ]),
      )),
      SliverToBoxAdapter(child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 3),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(17), border: Border.all(color: _line)),
          child: Row(children: [
            const Icon(CupertinoIcons.search, size: 17, color: _muted),
            const SizedBox(width: 10),
            Expanded(child: TextField(
              controller: _search, keyboardType: TextInputType.text,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(hintText: '搜索成员或会话内容', border: InputBorder.none, hintStyle: TextStyle(fontSize: 12, color: _muted)),
            )),
            if (_search.text.isNotEmpty) IconButton(onPressed: () { _search.clear(); setState(() {}); }, icon: const Icon(CupertinoIcons.xmark_circle_fill, size: 16, color: _muted)),
          ]),
        ),
      )),
      SliverToBoxAdapter(child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
        child: Container(
          padding: const EdgeInsets.all(5),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: _line)),
          child: Row(children: [
            _FilterTab(label: '全部', selected: _kind == ConversationKind.all, onTap: () => setState(() => _kind = ConversationKind.all)),
            _FilterTab(label: '单聊', selected: _kind == ConversationKind.single, onTap: () => setState(() => _kind = ConversationKind.single)),
            _FilterTab(label: '群聊', selected: _kind == ConversationKind.group, onTap: () => setState(() => _kind = ConversationKind.group)),
          ]),
        ),
      )),
      SliverToBoxAdapter(child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 26, 22, 12),
        child: Row(children: [
          const Expanded(child: Text('最近会话', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: _ink))),
          Text('0 条', style: const TextStyle(fontSize: 11, color: _muted)),
        ]),
      )),
      SliverFillRemaining(hasScrollBody: false, child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 112),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 36),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22), border: Border.all(color: _line), boxShadow: const [BoxShadow(color: Color(0x070D2848), blurRadius: 18, offset: Offset(0, 5))]),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Container(width: 66, height: 66, decoration: BoxDecoration(color: const Color(0xFFEAF0FF), borderRadius: BorderRadius.circular(22)), child: const Icon(CupertinoIcons.chat_bubble_2, size: 27, color: _blue)),
            const SizedBox(height: 17),
            Text(_search.text.isNotEmpty ? '没有找到匹配会话' : _kind == ConversationKind.single ? '还没有单聊' : _kind == ConversationKind.group ? '还没有群聊' : '还没有会话', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: _ink)),
            const SizedBox(height: 7),
            Text(
              _search.text.isNotEmpty
                  ? '试试缩短关键词，或检查成员名称。'
                  : _kind == ConversationKind.single
                      ? '添加模型成员后，从成员入口进入对应的持续单聊。'
                      : _kind == ConversationKind.group
                          ? '群聊创建后，成员讨论与主持人总结会集中显示在这里。'
                          : '添加模型成员并开始交流后，单聊与群聊都会汇集在这里。',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12, height: 1.65, color: _muted),
            ),
            const SizedBox(height: 20),
            OutlinedButton.icon(onPressed: _showCreateMenu, icon: const Icon(CupertinoIcons.plus, size: 16), label: const Text('新建会话'), style: OutlinedButton.styleFrom(foregroundColor: _blue, side: const BorderSide(color: Color(0xFFDCE6FA)), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)), padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12))),
          ]),
        ),
      )),
    ])),
  );

  void _showCreateMenu() {
    showModalBottomSheet<void>(
      context: context, backgroundColor: Colors.transparent,
      builder: (sheetContext) => SafeArea(child: Container(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
        decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.vertical(top: Radius.circular(25))),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('开始新的会话', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: _ink)),
          const SizedBox(height: 7),
          const Text('单聊由模型成员入口自动进入；群聊可以在这里创建。', style: TextStyle(fontSize: 12, color: _muted)),
          const SizedBox(height: 18),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const _ActionIcon(icon: CupertinoIcons.person, color: _blue),
            title: const Text('模型成员单聊', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _ink)),
            subtitle: const Text('每位成员对应唯一持续会话', style: TextStyle(fontSize: 11, color: _muted)),
            onTap: () { Navigator.pop(sheetContext); ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('请先在「设置 → 成员管理」添加模型成员。'))); },
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const _ActionIcon(icon: CupertinoIcons.person_3, color: _blue),
            title: const Text('创建群聊', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _ink)),
            subtitle: const Text('邀请多个模型成员共同讨论', style: TextStyle(fontSize: 11, color: _muted)),
            onTap: () { Navigator.pop(sheetContext); ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('请先添加模型成员，群聊创建流程随后接入。'))); },
          ),
        ]),
      )),
    );
  }
}

class _FilterTab extends StatelessWidget {
  const _FilterTab({required this.label, required this.selected, required this.onTap});
  final String label; final bool selected; final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Expanded(
    child: Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(
              color: selected ? const Color(0xFFEAF0FF) : Colors.transparent,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Center(
              child: AnimatedDefaultTextStyle(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOut,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                  color: selected ? _blue : _muted,
                ),
                child: Text(label),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _ActionIcon extends StatelessWidget {
  const _ActionIcon({required this.icon, required this.color});
  final IconData icon; final Color color;
  @override
  Widget build(BuildContext context) => Container(width: 40, height: 40, decoration: BoxDecoration(color: const Color(0xFFEAF0FF), borderRadius: BorderRadius.circular(13)), child: Icon(icon, color: color, size: 19));
}
