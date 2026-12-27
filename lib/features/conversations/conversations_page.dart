import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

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
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: canvas,
        body: CustomScrollView(slivers: [
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                  pageHorizontalPadding, 24, pageHorizontalPadding, 22),
              child: PageHeader(title: '会话', subtitle: '单聊与群聊，统一收纳在这里。'),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: pageHorizontalPadding),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 15, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: line),
                ),
                child: Row(children: [
                  const Icon(CupertinoIcons.search, size: 17, color: muted),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _search,
                      keyboardType: TextInputType.text,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        hintText: '搜索成员或会话内容',
                        border: InputBorder.none,
                        hintStyle: TextStyle(fontSize: 12, color: muted),
                      ),
                    ),
                  ),
                  if (_search.text.isNotEmpty)
                    IconButton(
                      onPressed: () {
                        _search.clear();
                        setState(() {});
                      },
                      icon: const Icon(CupertinoIcons.xmark_circle_fill,
                          size: 16, color: muted),
                    ),
                ]),
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                  pageHorizontalPadding, 18, pageHorizontalPadding, 0),
              child: SegmentedControl(children: [
                SegmentedTab(
                    label: '全部',
                    selected: _kind == ConversationKind.all,
                    onTap: () => setState(() => _kind = ConversationKind.all)),
                SegmentedTab(
                    label: '单聊',
                    selected: _kind == ConversationKind.single,
                    onTap: () =>
                        setState(() => _kind = ConversationKind.single)),
                SegmentedTab(
                    label: '群聊',
                    selected: _kind == ConversationKind.group,
                    onTap: () =>
                        setState(() => _kind = ConversationKind.group)),
              ]),
            ),
          ),
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: pageHorizontalPadding),
              child: SectionHeading(
                '最近会话',
                trailing:
                    Text('0 条', style: TextStyle(fontSize: 11, color: muted)),
              ),
            ),
          ),
          SliverFillRemaining(
            hasScrollBody: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(pageHorizontalPadding, 0,
                  pageHorizontalPadding, pageBottomPadding),
              child: EmptyState(
                icon: CupertinoIcons.chat_bubble_2,
                title: _search.text.isNotEmpty
                    ? '没有找到匹配会话'
                    : _kind == ConversationKind.single
                        ? '还没有单聊'
                        : _kind == ConversationKind.group
                            ? '还没有群聊'
                            : '还没有会话',
                detail: _search.text.isNotEmpty
                    ? '试试缩短关键词，或检查成员名称。'
                    : _kind == ConversationKind.single
                        ? '添加模型成员后，从成员入口进入对应的持续单聊。'
                        : _kind == ConversationKind.group
                            ? '群聊创建后，成员讨论与主持人总结会集中显示在这里。'
                            : '添加模型成员并开始交流后，单聊与群聊都会汇集在这里。',
              ),
            ),
          ),
        ]),
      );
}
