import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../data/conversation_repository.dart';
import '../../data/model_member_repository.dart';
import 'chat_page.dart';
import '../settings/settings_page.dart' show showRolePresetPicker;

enum _Filter { all, single, group }

class ConversationsPage extends StatefulWidget {
  const ConversationsPage({super.key, this.refreshTick = 0});

  /// Bumped by the shell each time the tab is selected, so the list
  /// reloads instead of showing what was true at first build.
  final int refreshTick;

  @override
  State<ConversationsPage> createState() => _ConversationsPageState();
}

class _ConversationsPageState extends State<ConversationsPage> {
  final _conversations = ConversationRepository();
  final _membersRepository = ModelMemberRepository();
  final _search = TextEditingController();
  final _searchFocus = FocusNode();
  bool _searchOpen = false;
  _Filter _filter = _Filter.all;
  List<Conversation> _items = [];
  List<ModelMemberConfig> _members = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(ConversationsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshTick != widget.refreshTick) _load();
  }

  @override
  void dispose() {
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final members = await _membersRepository.loadMembers();
      // Heal stale titles/names from member renames before showing.
      final items = await _conversations
          .syncMemberNames({for (final m in members) m.id: m.displayName});
      if (!mounted) return;
      setState(() {
        _items = items;
        _members = members;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('$error')));
    }
  }

  String _memberNames(Conversation conversation) {
    final byId = {for (final m in _members) m.id: m.displayName};
    return conversation.memberIds
        .map((id) {
          final role = conversation.memberRoles[id]?.trim();
          return (conversation.isGroup && role != null && role.isNotEmpty)
              ? role
              : byId[id];
        })
        .whereType<String>()
        .join('、');
  }

  bool _matches(Conversation conversation, String query) {
    if (query.isEmpty) return true;
    final haystack = [
      conversation.title,
      _memberNames(conversation),
      conversation.lastMessage?.content ?? '',
      conversation.lastMessage?.senderName ?? '',
    ].join(' ').toLowerCase();
    return haystack.contains(query);
  }

  List<Conversation> get _visible {
    final query = _search.text.trim().toLowerCase();
    return _items.where((conversation) {
      final kindMatches = switch (_filter) {
        _Filter.all => true,
        _Filter.single => conversation.type == ConversationType.single,
        _Filter.group => conversation.type == ConversationType.group,
      };
      return kindMatches && _matches(conversation, query);
    }).toList();
  }

  int _count(_Filter filter) => _items
      .where((c) => switch (filter) {
            _Filter.all => true,
            _Filter.single => c.type == ConversationType.single,
            _Filter.group => c.type == ConversationType.group,
          })
      .length;

  /// Members without a single chat yet, offered as one-tap entries.
  List<ModelMemberConfig> get _membersWithoutChat {
    final query = _search.text.trim().toLowerCase();
    final chatted = _items
        .where((c) => c.type == ConversationType.single)
        .expand((c) => c.memberIds)
        .toSet();
    return _members
        .where((m) =>
            !chatted.contains(m.id) &&
            (query.isEmpty || m.displayName.toLowerCase().contains(query)))
        .toList();
  }

  Future<void> _openChat(String conversationId) async {
    await Navigator.of(context).push(CupertinoPageRoute(
        builder: (_) => ChatPage(conversationId: conversationId)));
    await _load();
  }

  Future<void> _openSingle(ModelMemberConfig member) async {
    final conversation = await _conversations.ensureSingleChat(
        memberId: member.id, memberName: member.displayName);
    if (!mounted) return;
    await _openChat(conversation.id);
  }

  Future<void> _pickSingleMember() async {
    if (_members.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('请先在「设置 → 成员管理」添加模型成员。')));
      return;
    }
    final member = await showModalBottomSheet<ModelMemberConfig>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
          decoration: BoxDecoration(
              color: canvas,
              borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Align(
              alignment: Alignment.centerLeft,
              child: Text('开始单聊',
                  style: TextStyle(
                      fontSize: 18, fontWeight: FontWeight.w700, color: ink)),
            ),
            const SizedBox(height: 12),
            ..._members.map((m) => ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: MemberAvatar(name: m.displayName, size: 38),
                  title: Text(m.displayName,
                      style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: ink)),
                  subtitle: Text(m.enabled ? m.modelId : '已禁用 · ${m.modelId}',
                      style: TextStyle(fontSize: 11, color: muted)),
                  onTap: () => Navigator.pop(sheetContext, m),
                )),
          ]),
        ),
      ),
    );
    if (member != null && mounted) await _openSingle(member);
  }

  Future<void> _createGroup() async {
    final enabledMembers = _members.where((m) => m.enabled).toList();
    if (enabledMembers.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('建群至少需要 2 位成员，请先在「设置 → 成员管理」添加成员。')));
      return;
    }
    final draft = await showModalBottomSheet<_GroupDraft>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _GroupComposer(members: enabledMembers),
    );
    if (draft == null || !mounted) return;
    final conversation = await _conversations.createGroup(
        title: draft.title,
        memberIds: draft.memberIds,
        memberRoles: draft.roles,
        memberRoleDefinitions: draft.roleDefinitions);
    if (!mounted) return;
    await _openChat(conversation.id);
  }

  Future<void> _conversationMenu(Conversation conversation) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => SafeArea(
        top: false,
        child: Container(
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
              color: surfaceColor, borderRadius: BorderRadius.circular(24)),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            ListTile(
              leading: Icon(CupertinoIcons.trash, color: ink),
              title: Text('删除聊天记录', style: TextStyle(fontSize: 15, color: ink)),
              subtitle: Text(
                  conversation.isGroup ? '保留群聊与成员，只清消息' : '保留成员，只清消息',
                  style: TextStyle(fontSize: 11, color: muted)),
              onTap: () => Navigator.pop(sheetContext, 'clear'),
            ),
            ListTile(
              leading: const Icon(CupertinoIcons.xmark_circle,
                  color: Color(0xFFD9534F)),
              title: Text(conversation.isGroup ? '解散群聊' : '删除单聊',
                  style:
                      const TextStyle(fontSize: 15, color: Color(0xFFD9534F))),
              onTap: () => Navigator.pop(sheetContext, 'delete'),
            ),
          ]),
        ),
      ),
    );
    if (!mounted || action == null) return;
    if (action == 'clear') {
      await _clearMessages(conversation);
    } else {
      await _deleteConversation(conversation);
    }
  }

  Future<void> _clearMessages(Conversation conversation) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('删除「${conversation.title}」的聊天记录？'),
        content: Text(conversation.isGroup
            ? '只删除全部消息，群聊与成员保留。此操作不可恢复。'
            : '只删除全部消息，成员与单聊保留。此操作不可恢复。'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('取消')),
          FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('删除记录')),
        ],
      ),
    );
    if (confirmed != true) return;
    await _conversations.clearMessages(conversation.id);
    await _load();
  }

  Future<void> _deleteConversation(Conversation conversation) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(conversation.isGroup
            ? '解散群聊「${conversation.title}」？'
            : '删除「${conversation.title}」？'),
        content: Text(conversation.isGroup
            ? '解散后群聊及全部历史记录将被删除，成员本身不受影响；这是最后一个群也可以解散，之后可重新建群。此操作不可恢复。'
            : '单聊历史记录将被删除，成员本身不受影响；之后可重新开始单聊。此操作不可恢复。'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('取消')),
          FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(conversation.isGroup ? '解散' : '删除')),
        ],
      ),
    );
    if (confirmed != true) return;
    await _conversations.deleteConversation(conversation.id);
    await _load();
  }

  void _toggleSearch() {
    setState(() {
      _searchOpen = !_searchOpen;
      if (!_searchOpen) _search.clear();
    });
    if (_searchOpen) {
      WidgetsBinding.instance
          .addPostFrameCallback((_) => _searchFocus.requestFocus());
    } else {
      _searchFocus.unfocus();
    }
  }

  @override
  Widget build(BuildContext context) {
    AppearanceScope.of(context);
    final visible = _visible;
    final starters = _filter == _Filter.group
        ? const <ModelMemberConfig>[]
        : _membersWithoutChat;
    return Scaffold(
      backgroundColor: canvas,
      body: CustomScrollView(slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
                pageHorizontalPadding, 24, pageHorizontalPadding, 14),
            child: PageHeader(
              title: '会话',
              action: HeaderActionCapsule(children: [
                HeaderCapsuleIconButton(
                  tooltip: _searchOpen ? '收起搜索' : '搜索',
                  icon: CupertinoIcons.search,
                  onPressed: _toggleSearch,
                ),
                HeaderCapsulePopupButton<String>(
                  tooltip: '新建会话',
                  icon: CupertinoIcons.plus,
                  onSelected: (value) {
                    if (value == 'group') _createGroup();
                    if (value == 'single') _pickSingleMember();
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'group', child: Text('新建群聊')),
                    PopupMenuItem(value: 'single', child: Text('开始单聊')),
                  ],
                ),
              ]),
            ),
          ),
        ),
        if (_searchOpen)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                  pageHorizontalPadding, 0, pageHorizontalPadding, 12),
              child: Container(
                height: 40,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  color: quietTint,
                  borderRadius: BorderRadius.circular(pillRadius),
                ),
                child: Row(children: [
                  Icon(CupertinoIcons.search, size: 17, color: muted),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _search,
                      focusNode: _searchFocus,
                      keyboardType: TextInputType.text,
                      textAlignVertical: TextAlignVertical.center,
                      style: TextStyle(fontSize: 14, height: 1, color: ink),
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        hintText: '搜索成员或会话内容',
                        border: InputBorder.none,
                        isDense: true,
                        contentPadding: EdgeInsets.zero,
                        hintStyle:
                            TextStyle(fontSize: 14, height: 1, color: muted),
                      ),
                    ),
                  ),
                  if (_search.text.isNotEmpty)
                    IconButton(
                      onPressed: () {
                        _search.clear();
                        setState(() {});
                      },
                      icon: Icon(CupertinoIcons.xmark_circle_fill,
                          size: 16, color: muted),
                    ),
                ]),
              ),
            ),
          ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
                pageHorizontalPadding, 12, pageHorizontalPadding, 0),
            child: SegmentedControl(children: [
              SegmentedTab(
                  label: '全部 ${_count(_Filter.all)}',
                  selected: _filter == _Filter.all,
                  onTap: () => setState(() => _filter = _Filter.all)),
              SegmentedTab(
                  label: '单聊 ${_count(_Filter.single)}',
                  selected: _filter == _Filter.single,
                  onTap: () => setState(() => _filter = _Filter.single)),
              SegmentedTab(
                  label: '群聊 ${_count(_Filter.group)}',
                  selected: _filter == _Filter.group,
                  onTap: () => setState(() => _filter = _Filter.group)),
            ]),
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 8)),
        if (_loading)
          const SliverFillRemaining(
              hasScrollBody: false,
              child: Center(child: CircularProgressIndicator()))
        else if (visible.isEmpty && starters.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(pageHorizontalPadding, 0,
                  pageHorizontalPadding, pageBottomPadding),
              child: EmptyState(
                icon: CupertinoIcons.chat_bubble_2,
                title: _search.text.isNotEmpty
                    ? '没有找到匹配会话'
                    : _filter == _Filter.single
                        ? '还没有单聊'
                        : _filter == _Filter.group
                            ? '还没有群聊'
                            : '还没有会话',
                detail: _search.text.isNotEmpty
                    ? '试试缩短关键词，或检查成员名称。'
                    : _filter == _Filter.group
                        ? '点右上角 + 选成员建群；群里 @ 成员指定回复，不 @ 全员并行回复，还可请主持人总结。'
                        : _members.isEmpty
                            ? '先在「设置 → 成员管理」添加模型成员，再从这里开始单聊或建群。'
                            : '点下方成员开始单聊，或点右上角 + 新建群聊。',
                action: _filter == _Filter.group && _search.text.isEmpty
                    ? OutlinedButton.icon(
                        onPressed: _createGroup,
                        icon: const Icon(CupertinoIcons.plus, size: 16),
                        label: const Text('新建群聊'),
                        style: OutlinedButton.styleFrom(
                            padding:
                                const EdgeInsets.symmetric(horizontal: 18)),
                      )
                    : null,
              ),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(pageHorizontalPadding, 0,
                pageHorizontalPadding, pageBottomPadding),
            sliver: SliverList(
              delegate: SliverChildListDelegate([
                ...visible.map((conversation) => Padding(
                      padding: const EdgeInsets.only(bottom: 2),
                      child: _ConversationRow(
                        conversation: conversation,
                        memberNames: _memberNames(conversation),
                        onTap: () => _openChat(conversation.id),
                        onLongPress: () => _conversationMenu(conversation),
                      ),
                    )),
                if (starters.isNotEmpty) ...[
                  const SectionHeading('开始单聊', topPadding: 14),
                  ...starters.map((member) => Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: ListTile(
                          contentPadding:
                              const EdgeInsets.symmetric(horizontal: 4),
                          leading:
                              MemberAvatar(name: member.displayName, size: 46),
                          title: Text(member.displayName,
                              style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: ink)),
                          subtitle: Text(
                              '${member.modelId} · ${member.apiProfileName}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 11, color: muted)),
                          trailing: const Icon(CupertinoIcons.chat_bubble_2,
                              size: 18, color: blue),
                          onTap: () => _openSingle(member),
                        ),
                      )),
                ],
              ]),
            ),
          ),
      ]),
    );
  }
}

class _ConversationRow extends StatelessWidget {
  const _ConversationRow({
    required this.conversation,
    required this.memberNames,
    required this.onTap,
    required this.onLongPress,
  });
  final Conversation conversation;
  final String memberNames;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    AppearanceScope.of(context);
    final last = conversation.lastMessage;
    final preview = last == null
        ? '还没有消息，点进去开始聊'
        : last.isUser
            ? last.content.isEmpty
                ? '[附件]'
                : last.content
            : conversation.isGroup
                ? '${last.senderName}：${last.content}'
                : last.content;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        borderRadius: BorderRadius.circular(controlRadius),
        highlightColor: quietTint,
        child: Container(
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: line, width: .6)),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 12),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            conversation.isGroup
                ? Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: quietTint,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(CupertinoIcons.person_2_fill,
                        size: 19, color: ink),
                  )
                : MemberAvatar(
                    name: conversation.title,
                    size: 46,
                    available: memberNames.isNotEmpty),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Expanded(
                        child: Text(conversation.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: ink)),
                      ),
                      const SizedBox(width: 8),
                      Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: Text(
                            formatChatTime(conversation.updatedAtMillis),
                            style: TextStyle(fontSize: 11, color: muted)),
                      ),
                    ]),
                    const SizedBox(height: 3),
                    Text(
                      preview,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 13, color: muted),
                    ),
                  ]),
            ),
          ]),
        ),
      ),
    );
  }
}

class _GroupDraft {
  const _GroupDraft(
      {required this.title,
      required this.memberIds,
      this.roles = const {},
      this.roleDefinitions = const {}});
  final String title;
  final List<String> memberIds;
  final Map<String, String> roles;
  final Map<String, String> roleDefinitions;
}

class _GroupComposer extends StatefulWidget {
  const _GroupComposer({required this.members});
  final List<ModelMemberConfig> members;
  @override
  State<_GroupComposer> createState() => _GroupComposerState();
}

class _GroupComposerState extends State<_GroupComposer> {
  final _title = TextEditingController();
  final Set<String> _selected = {};
  final Map<String, TextEditingController> _roles = {};
  final Map<String, TextEditingController> _roleDefinitions = {};

  TextEditingController _roleController(String memberId) =>
      _roles.putIfAbsent(memberId, TextEditingController.new);

  TextEditingController _roleDefinitionController(String memberId) =>
      _roleDefinitions.putIfAbsent(memberId, TextEditingController.new);

  @override
  void dispose() {
    _title.dispose();
    for (final controller in _roles.values) {
      controller.dispose();
    }
    for (final controller in _roleDefinitions.values) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    AppearanceScope.of(context);
    final canCreate = _selected.length >= 2;
    return SafeArea(
      top: false,
      child: Container(
        constraints:
            BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .9),
        padding: EdgeInsets.fromLTRB(
            20, 14, 20, MediaQuery.viewInsetsOf(context).bottom + 24),
        decoration: BoxDecoration(
            color: canvas,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
        child: SingleChildScrollView(
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Center(
                    child: Container(
                        width: 42,
                        height: 4,
                        decoration: BoxDecoration(
                            color: line,
                            borderRadius: BorderRadius.circular(4)))),
                const SizedBox(height: 22),
                Text('新建群聊',
                    style: TextStyle(
                        fontSize: 24, fontWeight: FontWeight.w700, color: ink)),
                const SizedBox(height: 6),
                Text('至少选 2 位成员。群里 @ 成员指定回复，不 @ 全员并行回复。',
                    style: TextStyle(fontSize: 12, color: muted)),
                const SizedBox(height: 22),
                const FieldLabel('群名称'),
                TextField(
                    controller: _title,
                    keyboardType: TextInputType.text,
                    onChanged: (_) => setState(() {}),
                    decoration: appInputDecoration('例如：方案讨论组（留空自动命名）')),
                const SizedBox(height: 20),
                FieldLabel('选择成员（已选 ${_selected.length} 位）'),
                ...widget.members.map((member) => Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Surface(
                        padding: EdgeInsets.zero,
                        child: CheckboxListTile(
                          value: _selected.contains(member.id),
                          activeColor: blue,
                          onChanged: (checked) => setState(() {
                            if (checked == true) {
                              _selected.add(member.id);
                            } else {
                              _selected.remove(member.id);
                            }
                          }),
                          secondary:
                              MemberAvatar(name: member.displayName, size: 34),
                          title: Text(member.displayName,
                              style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: ink)),
                          subtitle: Text(
                              '${member.modelId} · ${member.apiProfileName}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 11, color: muted)),
                        ),
                      ),
                    )),
                if (_selected.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  const FieldLabel('群内角色（可选，只在本群生效）'),
                  ...widget.members
                      .where((member) => _selected.contains(member.id))
                      .map((member) => Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  TextField(
                                    controller: _roleController(member.id),
                                    keyboardType: TextInputType.text,
                                    decoration: appInputDecoration(
                                        '${member.displayName} 的角色名，如：主持人、审查员'),
                                  ),
                                  Align(
                                    alignment: Alignment.centerRight,
                                    child: TextButton.icon(
                                      onPressed: () async {
                                        final role =
                                            await showRolePresetPicker(context);
                                        if (role != null && mounted) {
                                          setState(() {
                                            _roleController(member.id).text =
                                                role.name;
                                            _roleDefinitionController(member.id)
                                                .text = role.definition;
                                          });
                                        }
                                      },
                                      icon: const Icon(CupertinoIcons.book,
                                          size: 15),
                                      label: const Text('从角色预置库选'),
                                    ),
                                  ),
                                  TextField(
                                    controller:
                                        _roleDefinitionController(member.id),
                                    keyboardType: TextInputType.multiline,
                                    minLines: 2,
                                    maxLines: 4,
                                    decoration: appInputDecoration(
                                        '角色定义（一段话人设/职责，留空用成员默认）'),
                                  ),
                                ]),
                          )),
                ],
                const SizedBox(height: 14),
                SizedBox(
                    width: double.infinity,
                    height: buttonHeight,
                    child: FilledButton(
                      onPressed: canCreate
                          ? () {
                              final chosen = widget.members
                                  .where((m) => _selected.contains(m.id))
                                  .toList();
                              final title = _title.text.trim().isEmpty
                                  ? chosen.map((m) => m.displayName).join('、')
                                  : _title.text.trim();
                              Navigator.pop(
                                  context,
                                  _GroupDraft(
                                      title: title,
                                      memberIds:
                                          chosen.map((m) => m.id).toList(),
                                      roles: {
                                        for (final m in chosen)
                                          m.id: _roleController(m.id).text
                                      },
                                      roleDefinitions: {
                                        for (final m in chosen)
                                          m.id: _roleDefinitionController(m.id)
                                              .text
                                      }));
                            }
                          : null,
                      style: FilledButton.styleFrom(
                          backgroundColor: ink,
                          disabledBackgroundColor: quietTint,
                          shape: RoundedRectangleBorder(
                              borderRadius:
                                  BorderRadius.circular(buttonRadius))),
                      child: Text(canCreate
                          ? '创建群聊（${_selected.length} 位成员）'
                          : '至少选择 2 位成员'),
                    )),
              ]),
        ),
      ),
    );
  }
}
