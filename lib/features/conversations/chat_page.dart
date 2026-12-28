import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../data/conversation_repository.dart';
import '../../data/model_member_repository.dart';
import 'chat_member_invoker.dart';

/// Sends one turn to a member and returns the reply text. Injectable so
/// widget tests can drive the page without a network.
typedef ChatReplyFn = Future<String> Function(
    ModelMemberConfig member, List<Map<String, String>> messages);

/// Members explicitly @-mentioned in [text], in roster order.
List<ModelMemberConfig> mentionedMembers(
        String text, List<ModelMemberConfig> members) =>
    members.where((member) => text.contains('@${member.name}')).toList();

/// Model context for [member]: a system identity line plus recent history.
/// The member's own past replies are assistant turns; the user and other
/// members are user turns, other members prefixed with their name so the
/// model can tell speakers apart. Error entries never enter context.
List<Map<String, String>> buildChatContext({
  required Conversation conversation,
  required ModelMemberConfig member,
  required List<ModelMemberConfig> roster,
}) {
  final others = roster
      .where((item) => item.id != member.id)
      .map((item) => item.name)
      .join('、');
  final system = conversation.isGroup
      ? '你是「${member.name}」，Model Office 群聊「${conversation.title}」的成员，'
          '底层模型 ${member.modelId}。群里还有：$others。'
          '只以你自己的身份回复，不要冒充其他成员，不要替别人发言。'
          '区分事实、推断与未知项，不要编造来源。'
      : '你是「${member.name}」，Model Office 的模型成员，底层模型 ${member.modelId}。'
          '直接、清楚地回答，区分事实、推断与未知项，不要编造来源。';
  final history = conversation.messages.where((m) => !m.isError).toList();
  final recent =
      history.length > 30 ? history.sublist(history.length - 30) : history;
  return [
    {'role': 'system', 'content': system},
    for (final message in recent)
      if (message.isUser)
        {'role': 'user', 'content': message.content}
      else if (message.senderId == member.id && !message.isHostSummary)
        {'role': 'assistant', 'content': message.content}
      else
        {
          'role': 'user',
          'content':
              '【${message.isHostSummary ? '主持人总结·' : ''}${message.senderName}】${message.content}'
        },
  ];
}

/// Prompt asking [host] to summarize the group transcript. The summary is
/// appended as a new message; original member replies stay untouched.
List<Map<String, String>> buildHostSummaryPrompt({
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
          '你是「${host.name}」，担任 Model Office 群聊「${conversation.title}」的主持人，'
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
    final results = await Future.wait([
      _conversations.loadConversation(widget.conversationId),
      _membersRepository.loadMembers(),
    ]);
    if (!mounted) return;
    setState(() {
      _conversation = results[0] as Conversation?;
      _allMembers = results[1] as List<ModelMemberConfig>;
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
  }) =>
      ChatMessage(
        id: ConversationRepository.newId('msg'),
        senderId: senderId,
        senderName: senderName,
        content: content,
        createdAtMillis: DateTime.now().millisecondsSinceEpoch,
        isError: isError,
        isHostSummary: isHostSummary,
      );

  Future<void> _send() async {
    final conversation = _conversation;
    final text = _input.text.trim();
    if (conversation == null || text.isEmpty || _busy) return;
    _input.clear();
    await _append(_message(
        senderId: ChatMessage.userSenderId, senderName: '我', content: text));
    if (!mounted || _conversation == null) return;

    final roster = _roster;
    final mentioned = mentionedMembers(text, roster);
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
            senderName: member.name,
            content: reply.trim().isEmpty ? '（模型返回了空内容）' : reply.trim(),
            isError: reply.trim().isEmpty));
      } catch (error) {
        await _append(_message(
          senderId: member.id,
          senderName: member.name,
          content: '回复失败：$error',
          isError: true,
        ));
      } finally {
        if (mounted) setState(() => _pendingIds.remove(member.id));
      }
    }));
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
                          leading: MemberAvatar(name: member.name, size: 36),
                          title: Text(member.name,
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
        senderName: host.name,
        content: summary.trim().isEmpty ? '（主持人返回了空内容）' : summary.trim(),
        isError: summary.trim().isEmpty,
        isHostSummary: true,
      ));
    } catch (error) {
      await _append(_message(
        senderId: host.id,
        senderName: host.name,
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
                      leading: MemberAvatar(name: m.name, size: 34),
                      title: Text(m.name,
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
    final insertion = '@${member.name} ';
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
                : '${roster.length} 位成员 · ${roster.map((m) => m.name).join('、')}'
            : roster.isEmpty
                ? '成员已删除'
                : '${roster.single.modelId} · ${roster.single.apiProfileName}';
    final canSend = conversation != null && roster.isNotEmpty;

    return Scaffold(
      backgroundColor: canvas,
      appBar: AppBar(
        backgroundColor: canvas,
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
              tooltip: '主持人总结',
              onPressed: _busy ? null : _pickHost,
              icon: const Icon(CupertinoIcons.doc_text, size: 21),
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
      return Padding(
        padding: const EdgeInsets.all(pageHorizontalPadding),
        child: EmptyState(
          icon: CupertinoIcons.chat_bubble_2,
          title:
              conversation.isGroup ? '开始群聊讨论' : '开始和 ${conversation.title} 对话',
          detail: conversation.isGroup
              ? '发一条消息，@ 成员指定回复；不 @ 则全员并行回复。讨论后可用右上角主持人总结。'
              : '历史记录会保存在本机，下次进入继续聊。长按任意消息可复制。',
        ),
      );
    }
    return ListView.builder(
      controller: _scroll,
      padding: const EdgeInsets.fromLTRB(
          pageHorizontalPadding, 12, pageHorizontalPadding, 16),
      itemCount: conversation.messages.length + pending.length,
      itemBuilder: (context, index) {
        if (index >= conversation.messages.length) {
          final member = pending[index - conversation.messages.length];
          return _TypingBubble(member: member);
        }
        return _MessageBubble(message: conversation.messages[index]);
      },
    );
  }

  Widget _inputBar(Conversation conversation, bool canSend) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: line)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              if (conversation.isGroup)
                IconButton(
                  tooltip: '@ 指定成员',
                  onPressed: canSend ? _pickMention : null,
                  icon: const Icon(CupertinoIcons.at, size: 21, color: ink),
                ),
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    color: canvas,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: line),
                  ),
                  child: TextField(
                    controller: _input,
                    enabled: canSend,
                    keyboardType: TextInputType.multiline,
                    textInputAction: TextInputAction.newline,
                    minLines: 1,
                    maxLines: 5,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      hintText: !canSend
                          ? '成员已删除，无法发送'
                          : conversation.isGroup
                              ? '发消息，@成员 指定回复，不@全员回复'
                              : '发消息给 ${conversation.title}',
                      hintStyle: const TextStyle(fontSize: 13, color: muted),
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 12),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: canSend && !_busy && _input.text.trim().isNotEmpty
                    ? _send
                    : null,
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: canSend && !_busy && _input.text.trim().isNotEmpty
                        ? ink
                        : const Color(0xFFC9D2E0),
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
            ]),
          ),
        ),
      );
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({required this.message});
  final ChatMessage message;

  @override
  Widget build(BuildContext context) {
    final maxWidth = MediaQuery.sizeOf(context).width * .78;
    if (message.isUser) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxWidth),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: ink,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: CopyableText(message.content,
                    style: const TextStyle(
                        fontSize: 14, height: 1.5, color: Colors.white)),
              ),
              const SizedBox(height: 4),
              Text(formatChatTime(message.createdAtMillis),
                  style: const TextStyle(fontSize: 10, color: muted)),
            ]),
          ),
        ]),
      );
    }

    final label = message.isHostSummary
        ? '主持人总结 · ${message.senderName}'
        : message.isError
            ? '${message.senderName} · 回复失败'
            : message.senderName;
    final bubbleColor = message.isError
        ? const Color(0xFFFFF1F0)
        : message.isHostSummary
            ? iconTint
            : Colors.white;
    final textColor = message.isError ? const Color(0xFF9E3D38) : ink;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        MemberAvatar(
            name: message.senderName, size: 32, available: !message.isError),
        const SizedBox(width: 9),
        ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(mainAxisSize: MainAxisSize.min, children: [
              Flexible(
                child: Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: message.isHostSummary ? blue : muted)),
              ),
              const SizedBox(width: 7),
              Text(formatChatTime(message.createdAtMillis),
                  style: const TextStyle(fontSize: 10, color: muted)),
            ]),
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: bubbleColor,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                    color: message.isError ? const Color(0xFFF3D2CF) : line),
              ),
              child: CopyableText(message.content,
                  style:
                      TextStyle(fontSize: 14, height: 1.55, color: textColor)),
            ),
            if (message.isError)
              const Padding(
                padding: EdgeInsets.only(top: 4),
                child: Text('长按可复制完整错误',
                    style: TextStyle(fontSize: 10, color: muted)),
              ),
          ]),
        ),
      ]),
    );
  }
}

class _TypingBubble extends StatelessWidget {
  const _TypingBubble({required this.member});
  final ModelMemberConfig member;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          MemberAvatar(name: member.name, size: 32, busy: true),
          const SizedBox(width: 9),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(member.name,
                style: const TextStyle(
                    fontSize: 11, fontWeight: FontWeight.w700, color: muted)),
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: line),
              ),
              child: const Row(mainAxisSize: MainAxisSize.min, children: [
                SizedBox(
                    width: 13,
                    height: 13,
                    child: CircularProgressIndicator(strokeWidth: 2)),
                SizedBox(width: 9),
                Text('正在思考…', style: TextStyle(fontSize: 13, color: muted)),
              ]),
            ),
          ]),
        ]),
      );
}
