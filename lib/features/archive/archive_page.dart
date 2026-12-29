import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../data/conversation_repository.dart';
import '../../data/model_member_repository.dart';
import '../../data/task_draft_repository.dart';
import '../../data/task_execution_repository.dart';
import '../conversations/attachment_picker.dart' show AttachmentViews;
import '../conversations/chat_page.dart';
import '../tasks/task_execution_engine.dart';

enum _ArchiveFilter { all, tasks, conversations }

/// Archive reads real records only: task execution snapshots (with each
/// member's original output) and conversations. Nothing here is seeded
/// or placeholder-counted.
class ArchiveView extends StatefulWidget {
  const ArchiveView({super.key, this.refreshTick = 0});
  final int refreshTick;
  @override
  State<ArchiveView> createState() => _ArchiveViewState();
}

class _ArchiveViewState extends State<ArchiveView> {
  _ArchiveFilter _filter = _ArchiveFilter.all;
  List<TaskExecutionSnapshot> _snapshots = [];
  List<TaskDraftRecord> _drafts = [];
  List<Conversation> _conversations = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(ArchiveView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshTick != widget.refreshTick) _load();
  }

  Future<void> _load() async {
    final members = await ModelMemberRepository().loadMembers();
    final List<Object?> results;
    try {
      results = await Future.wait([
        TaskExecutionRepository().loadAllSnapshots(),
        TaskDraftRepository().loadDrafts(),
        ConversationRepository()
            .syncMemberNames({for (final m in members) m.id: m.displayName}),
      ]);
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('$error')));
      return;
    }
    if (!mounted) return;
    setState(() {
      _snapshots = results[0] as List<TaskExecutionSnapshot>;
      _drafts = results[1] as List<TaskDraftRecord>;
      _conversations = (results[2] as List<Conversation>)
          .where((c) => c.messages.isNotEmpty)
          .toList();
      _loading = false;
    });
  }

  String _taskTitle(TaskExecutionSnapshot snapshot) {
    for (final draft in _drafts) {
      if (draft.id == snapshot.taskId) return draft.title;
    }
    return '已删除的任务草稿';
  }

  int get _outputCount => _snapshots.fold(
      0,
      (sum, s) =>
          sum +
          s.members
              .where((m) => m.status == TaskMemberRunStatus.completed)
              .length);

  String _statusLabel(TaskRunStatus status) => switch (status) {
        TaskRunStatus.completed => '已完成',
        TaskRunStatus.partial => '部分完成',
        TaskRunStatus.failed => '已失败',
        TaskRunStatus.cancelled => '已取消',
        TaskRunStatus.running => '执行中',
      };

  Future<void> _openSnapshot(TaskExecutionSnapshot snapshot) async {
    final attachments = _drafts
        .where((draft) => draft.id == snapshot.taskId)
        .expand((draft) => draft.attachments)
        .toList();
    await Navigator.of(context).push(CupertinoPageRoute(
        builder: (_) => _TaskArchivePage(
            title: _taskTitle(snapshot),
            snapshot: snapshot,
            attachments: attachments)));
    await _load();
  }

  Future<void> _openConversation(Conversation conversation) async {
    await Navigator.of(context).push(CupertinoPageRoute(
        builder: (_) => ChatPage(conversationId: conversation.id)));
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    AppearanceScope.of(context);
    final showTasks = _filter != _ArchiveFilter.conversations;
    final showConversations = _filter != _ArchiveFilter.tasks;
    final isEmpty = !_loading &&
        (!showTasks || _snapshots.isEmpty) &&
        (!showConversations || _conversations.isEmpty);
    return PageScaffold(
      title: '档案',
      children: [
        const GradientHeader(
          icon: CupertinoIcons.archivebox_fill,
          title: '你的知识与成果空间',
          detail: '任务执行记录、成员原始产出与会话历史，集中在这里回顾。',
        ),
        const SectionHeading('内容分类'),
        Surface(
          padding: EdgeInsets.zero,
          child: Column(children: [
            _ArchiveRow(
                icon: CupertinoIcons.doc_text,
                title: '任务执行记录',
                count: '${_snapshots.length} 项',
                selected: _filter == _ArchiveFilter.tasks,
                onTap: () => setState(() => _filter =
                    _filter == _ArchiveFilter.tasks
                        ? _ArchiveFilter.all
                        : _ArchiveFilter.tasks)),
            Divider(height: 1, indent: 68, color: line),
            _ArchiveRow(
                icon: CupertinoIcons.person_2,
                title: '成员产出',
                count: '$_outputCount 项',
                selected: false,
                onTap: () => setState(() => _filter = _ArchiveFilter.tasks)),
            Divider(height: 1, indent: 68, color: line),
            _ArchiveRow(
                icon: CupertinoIcons.chat_bubble_2,
                title: '会话记录',
                count: '${_conversations.length} 条',
                selected: _filter == _ArchiveFilter.conversations,
                onTap: () => setState(() => _filter =
                    _filter == _ArchiveFilter.conversations
                        ? _ArchiveFilter.all
                        : _ArchiveFilter.conversations)),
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
        if (_loading)
          const Padding(
              padding: EdgeInsets.all(28),
              child: Center(child: CircularProgressIndicator()))
        else if (isEmpty)
          const EmptyState(
            icon: CupertinoIcons.tray,
            title: '这里暂时还很安静',
            detail: '执行过的任务与聊过的会话会自动归档到这里，按时间呈现。',
          )
        else ...[
          if (showTasks)
            ..._snapshots.map((snapshot) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Surface(
                    padding: EdgeInsets.zero,
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 6),
                      leading: const IconBadge(
                          icon: CupertinoIcons.checkmark_seal, size: 38),
                      title: Text(_taskTitle(snapshot),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: ink)),
                      subtitle: Text(
                          '${_statusLabel(snapshot.status)} · 完成 ${snapshot.completedCount}/${snapshot.members.length}'
                          '${snapshot.failedCount > 0 ? ' · 失败 ${snapshot.failedCount}' : ''}'
                          '${snapshot.updatedAtMillis > 0 ? ' · ${formatChatTime(snapshot.updatedAtMillis)}' : ''}',
                          style: TextStyle(fontSize: 11, color: muted)),
                      trailing: Icon(CupertinoIcons.chevron_right,
                          size: 15, color: muted),
                      onTap: () => _openSnapshot(snapshot),
                    ),
                  ),
                )),
          if (showConversations)
            ..._conversations.map((conversation) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Surface(
                    padding: EdgeInsets.zero,
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 6),
                      leading: MemberAvatar(name: conversation.title, size: 38),
                      title: Text(
                          conversation.isGroup
                              ? '${conversation.title}（群聊）'
                              : conversation.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: ink)),
                      subtitle: Text(
                          '${conversation.messages.length} 条消息 · ${formatChatTime(conversation.updatedAtMillis)}',
                          style: TextStyle(fontSize: 11, color: muted)),
                      trailing: Icon(CupertinoIcons.chevron_right,
                          size: 15, color: muted),
                      onTap: () => _openConversation(conversation),
                    ),
                  ),
                )),
        ],
      ],
    );
  }
}

/// One task's archived record: every member's original output, unedited.
/// Long press copies any output or error in full.
class _TaskArchivePage extends StatelessWidget {
  const _TaskArchivePage(
      {required this.title,
      required this.snapshot,
      this.attachments = const []});
  final String title;
  final TaskExecutionSnapshot snapshot;
  final List<ChatAttachment> attachments;

  String _memberStatus(TaskMemberRunStatus status) => switch (status) {
        TaskMemberRunStatus.pending => '等待中',
        TaskMemberRunStatus.running => '执行中',
        TaskMemberRunStatus.completed => '已完成',
        TaskMemberRunStatus.failed => '失败',
        TaskMemberRunStatus.cancelled => '已取消',
      };

  @override
  Widget build(BuildContext context) {
    AppearanceScope.of(context);
    return Scaffold(
      backgroundColor: canvas,
      appBar: AppBar(
        backgroundColor: canvas,
        foregroundColor: ink,
        elevation: 0,
        title: Text(title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
            pageHorizontalPadding, 8, pageHorizontalPadding, pageBottomPadding),
        children: [
          Text(
              '完成 ${snapshot.completedCount}/${snapshot.members.length}'
              '${snapshot.failedCount > 0 ? ' · 失败 ${snapshot.failedCount}（可在任务页重试）' : ''}'
              '${snapshot.updatedAtMillis > 0 ? ' · ${formatChatTime(snapshot.updatedAtMillis)}' : ''}',
              style: TextStyle(fontSize: 12, color: muted)),
          if (attachments.isNotEmpty) ...[
            const SizedBox(height: 14),
            AttachmentViews(attachments: attachments),
          ],
          const SizedBox(height: 16),
          ...snapshot.members.map((member) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Surface(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          MemberAvatar(
                              name: member.assignment.memberName, size: 32),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                                '${member.assignment.memberName} · ${member.assignment.roleSnapshot.name}',
                                style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: ink)),
                          ),
                          Text(_memberStatus(member.status),
                              style: TextStyle(fontSize: 11, color: muted)),
                        ]),
                        const SizedBox(height: 10),
                        if (member.output != null)
                          CopyableText(member.output!,
                              style: TextStyle(
                                  fontSize: 13, height: 1.6, color: ink))
                        else if (member.error != null) ...[
                          CopyableText(member.error!,
                              style: const TextStyle(
                                  fontSize: 13,
                                  height: 1.6,
                                  color: Color(0xFFB34A4A))),
                          const SizedBox(height: 4),
                          Text('长按可复制完整错误',
                              style: TextStyle(fontSize: 10, color: muted)),
                        ] else
                          Text('暂无产出',
                              style: TextStyle(fontSize: 12, color: muted)),
                      ]),
                ),
              )),
        ],
      ),
    );
  }
}

class _ArchiveRow extends StatelessWidget {
  const _ArchiveRow(
      {required this.icon,
      required this.title,
      required this.count,
      required this.selected,
      required this.onTap});
  final IconData icon;
  final String title, count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    AppearanceScope.of(context);
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
      leading: IconBadge(
          icon: icon,
          size: 38,
          background: selected ? iconTint : quietTint,
          foreground: selected ? blue : muted),
      title: Text(title,
          style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: selected ? blue : ink)),
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        Text(count, style: TextStyle(fontSize: 12, color: muted)),
        const SizedBox(width: 6),
        Icon(CupertinoIcons.chevron_right, size: 14, color: muted),
      ]),
      onTap: onTap,
    );
  }
}
