import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_theme.dart';
import '../../data/conversation_repository.dart';
import '../../data/model_member_repository.dart';
import 'attachment_picker.dart';
import 'chat_member_invoker.dart';

const _chatBackground = Color(0xFFF7F8FA);
const _ownBubble = Color(0xFFD9E9FF);
const _memberBubble = Color(0xFFEFF1F4);
const _inputFill = Color(0xFFEFF1F4);

/// Sends one turn to a member and returns the reply text. Injectable so
/// widget tests can drive the page without a network.
typedef ChatReplyFn = Future<String> Function(
    ModelMemberConfig member, List<Map<String, Object?>> messages);

/// Display name inside a conversation: group role name wins, otherwise
/// the member's custom/model name. Roles never leak into single chat.
String conversationDisplayName(
    Conversation conversation, ModelMemberConfig member) {
  final role = conversation.memberRoles[member.id]?.trim();
  if (conversation.isGroup && role != null && role.isNotEmpty) return role;
  return member.displayName;
}

/// Members explicitly @-mentioned in [text] (by role or custom name).
List<ModelMemberConfig> mentionedMembers(
        String text, List<ModelMemberConfig> members,
        {Map<String, String> roles = const {}}) =>
    members.where((member) {
      final role = roles[member.id]?.trim();
      return text.contains('@${member.displayName}') ||
          (role != null && role.isNotEmpty && text.contains('@$role'));
    }).toList();

/// Model context for [member]: a system identity line plus recent history.
/// The member's own past replies are assistant turns; the user and other
/// members are user turns, other members prefixed with their name so the
/// model can tell speakers apart. Error entries never enter context.
List<Map<String, Object?>> buildChatContext({
  required Conversation conversation,
  required ModelMemberConfig member,
  required List<ModelMemberConfig> roster,
}) {
  final others = roster
      .where((item) => item.id != member.id)
      .map((item) => conversationDisplayName(conversation, item))
      .join('、');
  // Role definition: group assignment overrides the member default;
  // single chat uses the member default. Empty = no persona paragraph.
  final groupDefinition =
      conversation.memberRoleDefinitions[member.id]?.trim() ?? '';
  final definition = conversation.isGroup && groupDefinition.isNotEmpty
      ? groupDefinition
      : member.roleDefinition.trim();
  final persona = definition.isEmpty ? '' : '你的角色定义：$definition\n';
  final system = conversation.isGroup
      ? '你是「${conversationDisplayName(conversation, member)}」'
          '（成员 ${member.displayName}，底层模型 ${member.modelId}），'
          'Model Office 群聊「${conversation.title}」的成员。群里还有：$others。'
          '$persona'
          '只以你自己的身份回复，不要冒充其他成员，不要替别人发言。'
          '区分事实、推断与未知项，不要编造来源。'
      : '你是「${member.displayName}」，Model Office 的模型成员，底层模型 ${member.modelId}。'
          '$persona'
          '直接、清楚地回答，区分事实、推断与未知项，不要编造来源。';
  final history = conversation.messages.where((m) => !m.isError).toList();
  final recent =
      history.length > 30 ? history.sublist(history.length - 30) : history;
  String withQuote(ChatMessage message) => message.hasQuote
      ? '（引用 ${message.quotedSenderName ?? ''} 的原话：「${message.quotedContent}」）\n${message.content}'
      : message.content;
  return [
    {'role': 'system', 'content': system},
    for (final message in recent)
      if (message.isUser)
        {'role': 'user',
          'content':
              attachmentContentParts(withQuote(message), message.attachments)}
      else if (message.senderId == member.id && !message.isHostSummary)
        {'role': 'assistant', 'content': message.content}
      else
        {
          'role': 'user',
          'content':
              '【${message.isHostSummary ? '主持人总结·' : ''}${message.senderName}】${withQuote(message)}'
        },
  ];
}

/// Prompt asking [host] to summarize the group transcript. The summary is
/// appended as a new message; original member replies stay untouched.
List<Map<String, Object?>> buildHostSummaryPrompt({
  required Conversation conversation,
  required ModelMemberConfig host,
}) {
  final history = conversation.messages.where((m) => !m.isError).toList();
  final recent =
      history.length > 50 ? history.sublist(history.length - 50) : history;
  final transcript = recent
      .map((m) =>
          '${m.isUser ? '用户' : m.senderName}${m.isHostSummary ? '（主持人总结）' : ''}：${m.content}')
      .join('\n\n');
  return [
    {
      'role': 'system',
      'content':
          '你是「${host.displayName}」，担任 Model Office 群聊「${conversation.title}」的主持人，'
              '负责汇总讨论。只汇总已有发言，不编造任何人没说过的内容；'
              '有分歧就如实保留分歧，不要替任何人改口。'
    },
    {
      'role': 'user',
      'content': '以下是群聊记录，请做主持人总结：\n\n$transcript\n\n'
          '请按四部分输出：\n1. 共识\n2. 分歧（注明各自立场）\n3. 结论\n4. 下一步行动',
    },
  ];
}

class ChatPage extends StatefulWidget {
  const ChatPage({super.key, required this.conversationId, this.replyFn});
  final String conversationId;
  final ChatReplyFn? replyFn;

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final _conversations = ConversationRepository();
  final _membersRepository = ModelMemberRepository();
  final _input = TextEditingController();
  final _scroll = ScrollController();
  Conversation? _conversation;
  List<ModelMemberConfig> _allMembers = [];
  bool _loading = true;
  final Set<String> _pendingIds = {};
  final List<ChatAttachment> _pendingAttachments = [];
  ChatMessage? _pendingQuote;

  bool get _busy => _pendingIds.isNotEmpty;

  ChatReplyFn get _reply =>
      widget.replyFn ??
      (member, messages) =>
          ChatMemberInvoker().call(member: member, messages: messages);

  /// Roster members that still exist, in conversation order.
  List<ModelMemberConfig> get _roster {
    final conversation = _conversation;
    if (conversation == null) return const [];
    final byId = {for (final m in _allMembers) m.id: m};
    return conversation.memberIds
        .map((id) => byId[id])
        .whereType<ModelMemberConfig>()
        .toList();
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final members = await _membersRepository.loadMembers();
    final healed = await _conversations
        .syncMemberNames({for (final m in members) m.id: m.displayName});
    if (!mounted) return;
    setState(() {
      _conversation = healed
          .where((c) => c.id == widget.conversationId)
          .firstOrNull;
      _allMembers = members;
      _loading = false;
    });
    _scrollToBottom(jump: true);
  }

  void _scrollToBottom({bool jump = false}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      final target = _scroll.position.maxScrollExtent;
      if (jump) {
        _scroll.jumpTo(target);
      } else {
        _scroll.animateTo(target,
            duration: const Duration(milliseconds: 260), curve: Curves.easeOut);
      }
    });
  }

  Future<void> _append(ChatMessage message) async {
    final updated =
        await _conversations.appendMessage(widget.conversationId, message);
    if (!mounted || updated == null) return;
    setState(() => _conversation = updated);
    _scrollToBottom();
  }

  ChatMessage _message({
    required String senderId,
    required String senderName,
    required String content,
    bool isError = false,
    bool isHostSummary = false,
    List<ChatAttachment> attachments = const [],
    ChatMessage? quote,
  }) =>
      ChatMessage(
        id: ConversationRepository.newId('msg'),
        senderId: senderId,
        senderName: senderName,
        content: content,
        createdAtMillis: DateTime.now().millisecondsSinceEpoch,
        isError: isError,
        isHostSummary: isHostSummary,
        attachments: attachments,
        quotedMessageId: quote?.id,
        quotedSenderId: quote?.senderId,
        quotedSenderName: quote == null
            ? null
            : quote.isHostSummary
                ? '主持人总结 · ${quote.senderName}'
                : quote.senderName,
        quotedContent: quote?.content,
      );

  Future<void> _send() async {
    final conversation = _conversation;
    final text = _input.text.trim();
    if (conversation == null ||
        (text.isEmpty &&
            _pendingAttachments.isEmpty &&
            _pendingQuote == null) ||
        _busy) {
      return;
    }
    final attachments = List<ChatAttachment>.of(_pendingAttachments);
    final quote = _pendingQuote;
    _input.clear();
    setState(() {
      _pendingAttachments.clear();
      _pendingQuote = null;
    });
    await _append(_message(
        senderId: ChatMessage.userSenderId,
        senderName: '我',
        content: text,
        attachments: attachments,
        quote: quote));
    if (!mounted || _conversation == null) return;

    final roster = _roster;
    final mentioned =
        mentionedMembers(text, roster, roles: conversation.memberRoles);
    // @ someone: only they reply. No @: every group member replies in
    // parallel. Single chat roster has exactly the one member.
    final targets = mentioned.isNotEmpty ? mentioned : roster;
    if (targets.isEmpty) {
      await _append(_message(
        senderId: 'system',
        senderName: '系统',
        content: conversation.isGroup
            ? '群聊成员已全部被删除，无法回复。历史记录保留，可在会话列表长按删除本群。'
            : '该成员已被删除，无法回复。历史记录保留。',
        isError: true,
      ));
      return;
    }

    // Build every target's context from the same history snapshot, before
    // parallel replies start landing.
    final snapshot = _conversation!;
    final contexts = {
      for (final member in targets)
        member.id: buildChatContext(
            conversation: snapshot, member: member, roster: roster),
    };
    setState(() => _pendingIds.addAll(targets.map((m) => m.id)));
    _scrollToBottom();
    await Future.wait(targets.map((member) async {
      try {
        final reply = await _reply(member, contexts[member.id]!);
        await _append(_message(
            senderId: member.id,
            senderName: conversationDisplayName(_conversation!, member),
            content: reply.trim().isEmpty ? '（模型返回了空内容）' : reply.trim(),
            isError: reply.trim().isEmpty));
      } catch (error) {
        await _append(_message(
          senderId: member.id,
          senderName: conversationDisplayName(_conversation!, member),
          content: '回复失败：$error',
          isError: true,
        ));
      } finally {
        if (mounted) setState(() => _pendingIds.remove(member.id));
      }
    }));
  }

  /// Long-press menu on any message, Muse style: 回复 (quote), 复制,
  /// 选择 (text-selection sheet), 分享 (system share panel). Works on
  /// own, member and host-summary messages, single and group alike.
  Future<void> _messageMenu(ChatMessage message) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => SafeArea(
        top: false,
        child: Container(
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(24),
            boxShadow: const [
              BoxShadow(
                  color: Color(0x1F000000),
                  blurRadius: 24,
                  offset: Offset(0, 8)),
            ],
          ),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            _menuRow(sheetContext, CupertinoIcons.arrowshape_turn_up_left,
                '回复', 'quote'),
            _menuRow(
                sheetContext, CupertinoIcons.doc_on_doc, '复制', 'copy'),
            _menuRow(sheetContext, CupertinoIcons.text_cursor, '选择',
                'select'),
            _menuRow(
                sheetContext, CupertinoIcons.share, '分享', 'share'),
          ]),
        ),
      ),
    );
    if (!mounted || action == null) return;
    switch (action) {
      case 'copy':
        await Clipboard.setData(ClipboardData(text: message.content));
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(const SnackBar(content: Text('已复制到剪切板')));
        }
      case 'quote':
        setState(() => _pendingQuote = message);
      case 'select':
        await showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          backgroundColor: Colors.transparent,
          builder: (sheetContext) => SafeArea(
            top: false,
            child: Container(
              constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(sheetContext).height * .8),
              margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(24),
                boxShadow: const [
                  BoxShadow(
                      color: Color(0x1F000000),
                      blurRadius: 24,
                      offset: Offset(0, 8)),
                ],
              ),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Text('长按框选要复制的文字',
                    style: TextStyle(fontSize: 12, color: muted)),
                const SizedBox(height: 12),
                Flexible(
                  child: SingleChildScrollView(
                    child: SelectableText(message.content,
                        style: const TextStyle(
                            fontSize: 15, height: 1.55, color: ink)),
                  ),
                ),
              ]),
            ),
          ),
        );
      case 'share':
        try {
          await const MethodChannel('modeloffice/files')
              .invokeMethod('shareText', {'text': message.content});
        } catch (_) {
          // No native share panel (tests/desktop): fall back to copy.
          await Clipboard.setData(ClipboardData(text: message.content));
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('分享不可用，已复制到剪切板')));
          }
        }
    }
  }

  Widget _menuRow(
          BuildContext sheetContext, IconData icon, String label, String value) =>
      InkWell(
        onTap: () => Navigator.pop(sheetContext, value),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
          child: Row(children: [
            Icon(icon, size: 20, color: ink),
            const SizedBox(width: 14),
            Text(label,
                style: const TextStyle(
                    fontSize: 15, fontWeight: FontWeight.w500, color: ink)),
          ]),
        ),
      );

  Future<void> _addAttachments() async {
    if (_pendingAttachments.length >= maxChatAttachments) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('一次最多添加 6 个附件。')));
      return;
    }
    final picked = await pickChatAttachments(context);
    if (!mounted || picked.isEmpty) return;
    setState(() {
      _pendingAttachments.addAll(
          picked.take(maxChatAttachments - _pendingAttachments.length));
    });
  }

  /// Group settings: per-member role names for this group only.
  Future<void> _editGroupRoles() async {
    final conversation = _conversation;
    final roster = _roster;
    if (conversation == null || roster.isEmpty) return;
    final controllers = {
      for (final m in roster)
        m.id: TextEditingController(text: conversation.memberRoles[m.id] ?? '')
    };
    final definitionControllers = {
      for (final m in roster)
        m.id: TextEditingController(
            text: conversation.memberRoleDefinitions[m.id] ?? '')
    };
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => SafeArea(
        top: false,
        child: Container(
          padding: EdgeInsets.fromLTRB(20, 14, 20,
              MediaQuery.viewInsetsOf(sheetContext).bottom + 24),
          decoration: const BoxDecoration(
              color: canvas,
              borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
          child: SingleChildScrollView(
            child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('群设置 · 角色',
                      style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: ink)),
                  const SizedBox(height: 6),
                  const Text('角色名与角色定义只在本群生效；定义留空用成员默认角色定义，不影响单聊。',
                      style: TextStyle(fontSize: 12, color: muted)),
                  const SizedBox(height: 16),
                  ...roster.map((member) => Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              TextField(
                                controller: controllers[member.id],
                                keyboardType: TextInputType.text,
                                decoration: appInputDecoration(
                                    '${member.displayName}（${member.modelId}）的角色名，如：主持人'),
                              ),
                              const SizedBox(height: 8),
                              TextField(
                                controller: definitionControllers[member.id],
                                keyboardType: TextInputType.multiline,
                                minLines: 2,
                                maxLines: 4,
                                decoration: appInputDecoration(
                                    '角色定义（一段话人设/职责，留空用成员默认）'),
                              ),
                            ]),
                      )),
                  const SizedBox(height: 8),
                  SizedBox(
                      width: double.infinity,
                      height: buttonHeight,
                      child: FilledButton(
                        onPressed: () => Navigator.pop(sheetContext, true),
                        style: FilledButton.styleFrom(
                            backgroundColor: ink,
                            shape: RoundedRectangleBorder(
                                borderRadius:
                                    BorderRadius.circular(buttonRadius))),
                        child: const Text('保存角色'),
                      )),
                ]),
          ),
        ),
      ),
    );
    if (saved != true || !mounted) return;
    await _conversations.updateGroupRoles(
        conversation.id,
        {for (final e in controllers.entries) e.key: e.value.text},
        definitions: {
          for (final e in definitionControllers.entries) e.key: e.value.text
        });
    // Reload through sync so history sender names follow the roles.
    await _load();
  }

  Future<void> _pickHost() async {
    final conversation = _conversation;
    if (conversation == null || _busy) return;
    final hasReplies = conversation.messages
        .any((m) => !m.isUser && !m.isError && !m.isHostSummary);
    if (!hasReplies) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('还没有成员回复，先发一条消息让大家讨论。')));
      return;
    }
    final roster = _roster;
    if (roster.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('群聊成员已全部被删除，无法主持总结。')));
      return;
    }
    final host = await showModalBottomSheet<ModelMemberConfig>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
          decoration: const BoxDecoration(
              color: canvas,
              borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
          child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                    child: Container(
                        width: 42,
                        height: 4,
                        decoration: BoxDecoration(
                            color: const Color(0xFFD7DDE7),
                            borderRadius: BorderRadius.circular(4)))),
                const SizedBox(height: 20),
                const Text('选择主持人',
                    style: TextStyle(
                        fontSize: 20, fontWeight: FontWeight.w700, color: ink)),
                const SizedBox(height: 6),
                const Text('主持人汇总共识、分歧、结论与下一步；成员原始回复保留不动。',
                    style: TextStyle(fontSize: 12, color: muted)),
                const SizedBox(height: 16),
                ...roster.map((member) => Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Surface(
                        padding: EdgeInsets.zero,
                        child: ListTile(
                          leading: MemberAvatar(
                              name: conversationDisplayName(
                                  _conversation!, member),
                              size: 36),
                          title: Text(
                              conversationDisplayName(_conversation!, member),
                              style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: ink)),
                          subtitle: Text(member.modelId,
                              style:
                                  const TextStyle(fontSize: 11, color: muted)),
                          onTap: () => Navigator.pop(sheetContext, member),
                        ),
                      ),
                    )),
              ]),
        ),
      ),
    );
    if (host == null || !mounted) return;
    await _summarize(host);
  }

  Future<void> _summarize(ModelMemberConfig host) async {
    final conversation = _conversation;
    if (conversation == null) return;
    setState(() => _pendingIds.add(host.id));
    _scrollToBottom();
    try {
      final summary = await _reply(
          host, buildHostSummaryPrompt(conversation: conversation, host: host));
      await _append(_message(
        senderId: host.id,
        senderName: conversationDisplayName(_conversation!, host),
        content: summary.trim().isEmpty ? '（主持人返回了空内容）' : summary.trim(),
        isError: summary.trim().isEmpty,
        isHostSummary: true,
      ));
    } catch (error) {
      await _append(_message(
        senderId: host.id,
        senderName: conversationDisplayName(_conversation!, host),
        content: '主持人总结失败：$error',
        isError: true,
        isHostSummary: true,
      ));
    } finally {
      if (mounted) setState(() => _pendingIds.remove(host.id));
    }
  }

  Future<void> _pickMention() async {
    final roster = _roster;
    if (roster.isEmpty) return;
    final member = await showModalBottomSheet<ModelMemberConfig>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
          decoration: const BoxDecoration(
              color: canvas,
              borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
          child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('@ 指定成员回复',
                    style: TextStyle(
                        fontSize: 18, fontWeight: FontWeight.w700, color: ink)),
                const SizedBox(height: 6),
                const Text('只被 @ 的成员会回复；不 @ 则全员并行回复。',
                    style: TextStyle(fontSize: 12, color: muted)),
                const SizedBox(height: 14),
                ...roster.map((m) => ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: MemberAvatar(
                          name: conversationDisplayName(_conversation!, m),
                          size: 34),
                      title: Text(conversationDisplayName(_conversation!, m),
                          style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: ink)),
                      subtitle: Text(m.modelId,
                          style: const TextStyle(fontSize: 11, color: muted)),
                      onTap: () => Navigator.pop(sheetContext, m),
                    )),
              ]),
        ),
      ),
    );
    if (member == null || !mounted) return;
    final insertion =
        '@${conversationDisplayName(_conversation!, member)} ';
    final text = _input.text;
    final selection = _input.selection;
    final start = selection.start < 0 ? text.length : selection.start;
    final end = selection.end < 0 ? text.length : selection.end;
    _input.value = TextEditingValue(
      text: text.replaceRange(start, end, insertion),
      selection: TextSelection.collapsed(offset: start + insertion.length),
    );
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final conversation = _conversation;
    final roster = _roster;
    final title = conversation?.title ?? '会话';
    final subtitle = conversation == null
        ? ''
        : conversation.isGroup
            ? roster.isEmpty
                ? '成员已全部删除'
                : '${roster.length} 位成员 · ${roster.map((m) => conversationDisplayName(conversation, m)).join('、')}'
            : roster.isEmpty
                ? '成员已删除'
                : '${roster.single.modelId} · ${roster.single.apiProfileName}';
    final canSend = conversation != null && roster.isNotEmpty;

    return Scaffold(
      backgroundColor: _chatBackground,
      appBar: AppBar(
        backgroundColor: _chatBackground,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        shape: const Border(bottom: BorderSide(color: Color(0xFFF0F1F4))),
        foregroundColor: ink,
        elevation: 0,
        titleSpacing: 0,
        title: Row(children: [
          if (conversation != null)
            MemberAvatar(
              name: title,
              size: 36,
              busy: _busy,
              available: roster.isNotEmpty,
            ),
          const SizedBox(width: 10),
          Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w700, color: ink)),
              if (subtitle.isNotEmpty)
                Text(subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11, color: muted)),
            ]),
          ),
        ]),
        actions: [
          if (conversation?.isGroup == true)
            IconButton(
              tooltip: '群设置（角色名）',
              onPressed: _busy ? null : _editGroupRoles,
              style: IconButton.styleFrom(
                  backgroundColor: _inputFill, shape: const CircleBorder()),
              icon: const Icon(CupertinoIcons.person_2, size: 18),
            ),
          if (conversation?.isGroup == true)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: IconButton(
                tooltip: '主持人总结',
                onPressed: _busy ? null : _pickHost,
                style: IconButton.styleFrom(
                    backgroundColor: _inputFill,
                    shape: const CircleBorder()),
                icon: const Icon(CupertinoIcons.doc_text, size: 19),
              ),
            ),
          const SizedBox(width: 4),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : conversation == null
              ? const Padding(
                  padding: EdgeInsets.all(pageHorizontalPadding),
                  child: EmptyState(
                      icon: CupertinoIcons.chat_bubble_2,
                      title: '会话不存在',
                      detail: '该会话可能已被删除。返回会话列表重新进入。'),
                )
              : Column(children: [
                  Expanded(child: _messageList(conversation, roster)),
                  _inputBar(conversation, canSend),
                ]),
    );
  }

  Widget _messageList(
      Conversation conversation, List<ModelMemberConfig> roster) {
    final pending = roster.where((m) => _pendingIds.contains(m.id)).toList();
    if (conversation.messages.isEmpty && pending.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 40),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(
              conversation.isGroup
                  ? '开始群聊讨论'
                  : '开始和 ${conversation.title} 对话',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, color: muted),
            ),
            const SizedBox(height: 6),
            Text(
              conversation.isGroup
                  ? '@ 成员指定回复，不 @ 全员并行回复'
                  : '历史保存在本机 · 长按消息可复制或引用',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 11, color: Color(0xFFB4BCC8)),
            ),
          ]),
        ),
      );
    }
    return ListView.builder(
      controller: _scroll,
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 20),
      itemCount: conversation.messages.length + pending.length,
      itemBuilder: (context, index) {
        if (index >= conversation.messages.length) {
          final member = pending[index - conversation.messages.length];
          return _TypingBubble(member: member);
        }
        final message = conversation.messages[index];
        return _MessageBubble(
            message: message,
            showSender: conversation.isGroup,
            onLongPress: () => _messageMenu(message));
      },
    );
  }

  Widget _inputBar(Conversation conversation, bool canSend) {
    final hasText = _input.text.trim().isNotEmpty;
    final sendEnabled = canSend &&
        !_busy &&
        (hasText || _pendingAttachments.isNotEmpty || _pendingQuote != null);
    return SafeArea(
      top: false,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        if (_pendingQuote != null)
          Container(
            margin: const EdgeInsets.fromLTRB(12, 6, 12, 0),
            padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
            decoration: BoxDecoration(
              color: _inputFill,
              borderRadius: BorderRadius.circular(14),
              border: const Border(
                  left: BorderSide(color: blue, width: 3)),
            ),
            child: Row(children: [
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                          '引用 ${_pendingQuote!.isHostSummary ? '主持人总结 · ' : ''}${_pendingQuote!.senderName}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: blue)),
                      const SizedBox(height: 2),
                      Text(_pendingQuote!.content,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 13, color: muted)),
                    ]),
              ),
              IconButton(
                tooltip: '取消引用',
                visualDensity: VisualDensity.compact,
                onPressed: () => setState(() => _pendingQuote = null),
                icon: const Icon(CupertinoIcons.xmark_circle_fill,
                    size: 18, color: muted),
              ),
            ]),
          ),
        if (_pendingAttachments.isNotEmpty)
          PendingAttachmentsRow(
            attachments: _pendingAttachments,
            onRemove: (index) =>
                setState(() => _pendingAttachments.removeAt(index)),
          ),
        Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(28),
            border: Border.all(color: const Color(0xFFE7EAF0)),
            boxShadow: const [
              BoxShadow(
                  color: Color(0x0D17243A),
                  blurRadius: 16,
                  offset: Offset(0, 4)),
            ],
          ),
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Padding(
              padding: const EdgeInsets.only(left: 6, bottom: 4),
              child: IconButton(
                tooltip: '添加附件',
                onPressed: canSend ? _addAttachments : null,
                visualDensity: VisualDensity.compact,
                icon: const Icon(CupertinoIcons.plus, size: 22, color: muted),
              ),
            ),
            if (conversation.isGroup)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: IconButton(
                  tooltip: '@ 指定成员',
                  onPressed: canSend ? _pickMention : null,
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(CupertinoIcons.at, size: 20, color: muted),
                ),
              ),
            Expanded(
              child: TextField(
                controller: _input,
                enabled: canSend,
                keyboardType: TextInputType.multiline,
                textInputAction: TextInputAction.newline,
                minLines: 1,
                maxLines: 5,
                onChanged: (_) => setState(() {}),
                style: const TextStyle(fontSize: 15, height: 1.4, color: ink),
                decoration: InputDecoration(
                  hintText: !canSend
                      ? '成员已删除，无法发送'
                      : conversation.isGroup
                          ? '发消息，@成员 指定回复'
                          : '发消息给 ${conversation.title}',
                  hintStyle:
                      const TextStyle(fontSize: 14, color: Color(0xFFA7B0BE)),
                  border: InputBorder.none,
                  contentPadding: EdgeInsets.fromLTRB(
                      2, 13, 6, 13),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(right: 5, bottom: 5),
              child: GestureDetector(
                onTap: sendEnabled ? _send : null,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: sendEnabled ? blue : const Color(0xFFD8DEE8),
                    shape: BoxShape.circle,
                  ),
                  child: _busy
                      ? const Padding(
                          padding: EdgeInsets.all(11),
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white))
                      : const Icon(CupertinoIcons.arrow_up,
                          size: 18, color: Colors.white),
                ),
              ),
            ),
          ]),
        ),
        ),
      ]),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble(
      {required this.message, this.showSender = false, this.onLongPress});
  final ChatMessage message;
  final bool showSender;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final maxWidth = MediaQuery.sizeOf(context).width * .82;
    if (message.isUser) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxWidth),
            child: GestureDetector(
              onLongPress: onLongPress,
              child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
              decoration: BoxDecoration(
                color: _ownBubble,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (message.hasQuote) _QuoteBlock(message: message),
                    if (message.attachments.isNotEmpty)
                      AttachmentViews(attachments: message.attachments),
                    if (message.content.trim().isNotEmpty) ...[
                      if (message.attachments.isNotEmpty)
                        const SizedBox(height: 8),
                      // Plain Text: CopyableText's own long-press would
                      // win the gesture arena over the bubble menu.
                      Text(message.content,
                          style: const TextStyle(
                              fontSize: 15, height: 1.5, color: ink)),
                    ],
                  ]),
              ),
            ),
          ),
        ]),
      );
    }

    final showLabel = showSender || message.isHostSummary || message.isError;
    final label = message.isHostSummary
        ? '主持人总结 · ${message.senderName}'
        : message.isError
            ? '${message.senderName} · 回复失败'
            : message.senderName;
    final bubbleColor = message.isError
        ? const Color(0xFFFFF0EF)
        : message.isHostSummary
            ? iconTint
            : _memberBubble;
    final textColor = message.isError ? const Color(0xFFB34A4A) : ink;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(children: [
        ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (showLabel) ...[
              Padding(
                padding: const EdgeInsets.only(left: 6, bottom: 5),
                child: Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: message.isHostSummary ? blue : muted)),
              ),
            ],
            GestureDetector(
              onLongPress: onLongPress,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                decoration: BoxDecoration(
                  color: bubbleColor,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (message.hasQuote) _QuoteBlock(message: message),
                      _MarkdownText(message.content,
                          style: TextStyle(
                              fontSize: 15, height: 1.55, color: textColor)),
                    ]),
              ),
            ),
            if (message.isError)
              const Padding(
                padding: EdgeInsets.only(left: 6, top: 5),
                child: Text('长按可复制或引用',
                    style: TextStyle(fontSize: 10, color: muted)),
              ),
          ]),
        ),
      ]),
    );
  }
}

/// Embedded quote inside a bubble: original author + excerpt, truncated
/// to three lines; tap opens the full quoted text (long-press on the
/// bubble still copies the message itself).
class _QuoteBlock extends StatelessWidget {
  const _QuoteBlock({required this.message});
  final ChatMessage message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: GestureDetector(
        onTap: () => showDialog<void>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: Text('引用 ${message.quotedSenderName ?? ''}',
                style: const TextStyle(fontSize: 15)),
            content: SingleChildScrollView(
                child: SelectableText(message.quotedContent ?? '')),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('关闭')),
            ],
          ),
        ),
        child: Container(
          padding: const EdgeInsets.fromLTRB(10, 7, 10, 7),
          decoration: BoxDecoration(
            color: const Color(0x14000000),
            borderRadius: BorderRadius.circular(10),
            border:
                const Border(left: BorderSide(color: blue, width: 3)),
          ),
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(message.quotedSenderName ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: blue)),
                const SizedBox(height: 2),
                Text(message.quotedContent ?? '',
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13, color: muted)),
              ]),
        ),
      ),
    );
  }
}

/// Lightweight Markdown for long member replies: headings, bold, inline
/// code, fenced code blocks and lists. Plain text renders as a single
/// [CopyableText]; formatted text keeps long-press-to-copy on the whole
/// raw message.
class _MarkdownText extends StatelessWidget {
  const _MarkdownText(this.text, {required this.style});
  final String text;
  final TextStyle style;

  static final _marker = RegExp(r'(^|\n)\s*(#{1,6}\s|[-*+]\s|\d+[.)]\s|```|>)|\*\*|`');

  @override
  Widget build(BuildContext context) {
    if (!_marker.hasMatch(text)) return Text(text, style: style);
    final blocks = <Widget>[];
    final lines = text.split('\n');
    var i = 0;
    while (i < lines.length) {
      final line = lines[i];
      if (line.trim().startsWith('```')) {
        final code = <String>[];
        i++;
        while (i < lines.length && !lines[i].trim().startsWith('```')) {
          code.add(lines[i]);
          i++;
        }
        i++;
        blocks.add(Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
              color: const Color(0xFF232B3A),
              borderRadius: BorderRadius.circular(14)),
          child: Text(code.join('\n'),
              style: const TextStyle(
                  fontSize: 13,
                  height: 1.5,
                  color: Color(0xFFE8EDF5),
                  fontFamily: 'monospace')),
        ));
        continue;
      }
      if (line.trim().isEmpty) {
        i++;
        continue;
      }
      final heading = RegExp(r'^(#{1,6})\s+(.*)$').firstMatch(line.trim());
      final bullet = RegExp(r'^[-*+]\s+(.*)$').firstMatch(line.trim());
      final numbered = RegExp(r'^(\d+)[.)]\s+(.*)$').firstMatch(line.trim());
      if (heading != null) {
        blocks.add(Text.rich(_inline(heading.group(2)!),
            style: style.copyWith(
                fontSize: heading.group(1)!.length <= 2 ? 17 : 15.5,
                fontWeight: FontWeight.w700)));
      } else if (bullet != null || numbered != null) {
        blocks.add(Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(bullet != null ? '•  ' : '${numbered!.group(1)}.  ',
              style: style),
          Expanded(child: Text.rich(_inline((bullet ?? numbered)!.group(bullet != null ? 1 : 2)!), style: style)),
        ]));
      } else {
        blocks.add(Text.rich(_inline(line.trim()), style: style));
      }
      i++;
    }
    // No own long-press here: the bubble's menu (copy + quote) owns it.
    return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
        for (var b = 0; b < blocks.length; b++) ...[
          if (b > 0) const SizedBox(height: 8),
          blocks[b],
        ],
      ]);
  }

  TextSpan _inline(String source) {
    final spans = <TextSpan>[];
    final pattern = RegExp(r'\*\*(.+?)\*\*|`([^`]+)`');
    var last = 0;
    for (final match in pattern.allMatches(source)) {
      if (match.start > last) {
        spans.add(TextSpan(text: source.substring(last, match.start)));
      }
      if (match.group(1) != null) {
        spans.add(TextSpan(
            text: match.group(1),
            style: const TextStyle(fontWeight: FontWeight.w700)));
      } else {
        spans.add(TextSpan(
            text: match.group(2),
            style: const TextStyle(
                fontFamily: 'monospace',
                backgroundColor: Color(0xFFE2E7EF))));
      }
      last = match.end;
    }
    if (last < source.length) spans.add(TextSpan(text: source.substring(last)));
    return TextSpan(children: spans);
  }
}

class _TypingBubble extends StatefulWidget {
  const _TypingBubble({required this.member});
  final ModelMemberConfig member;
  @override
  State<_TypingBubble> createState() => _TypingBubbleState();
}

class _TypingBubbleState extends State<_TypingBubble>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1100))
    ..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Row(children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: _memberBubble,
              borderRadius: BorderRadius.circular(20),
            ),
            child: AnimatedBuilder(
              animation: _controller,
              builder: (context, _) => Row(
                  mainAxisSize: MainAxisSize.min,
                  children: List.generate(3, (index) {
                    final phase = (_controller.value * 3 - index) % 3;
                    final lift = phase < 1 ? phase : (phase < 2 ? 2 - phase : 0.0);
                    return Padding(
                      padding: EdgeInsets.only(left: index == 0 ? 0 : 5),
                      child: Opacity(
                        opacity: .35 + .65 * lift,
                        child: Container(
                          width: 7,
                          height: 7,
                          decoration: const BoxDecoration(
                              color: muted, shape: BoxShape.circle),
                        ),
                      ),
                    );
                  })),
            ),
          ),
          const SizedBox(width: 10),
          Text('${widget.member.displayName} 正在回复',
              style: const TextStyle(fontSize: 11, color: muted)),
        ]),
      );
}
