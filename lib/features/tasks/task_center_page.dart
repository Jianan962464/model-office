import 'package:flutter/cupertino.dart';
import '../../core/api/openai_compatible_client.dart';
import '../../core/theme/app_theme.dart';
import '../../data/api_profile_repository.dart';
import '../../data/task_execution_repository.dart';
import 'task_execution_engine.dart';
import 'task_member_api_invoker.dart';
import 'package:flutter/material.dart';

import '../../core/api/keenable_client.dart';
import '../../data/conversation_repository.dart' show ChatAttachment;
import '../../data/keenable_connector_repository.dart';
import '../../data/task_draft_repository.dart';
import '../conversations/attachment_picker.dart';
import '../../data/model_member_repository.dart';
import 'task_context_resolver.dart';
import 'package:flutter/services.dart';
import '../settings/settings_page.dart' show showRolePresetPicker;

class TaskCenterPage extends StatefulWidget {
  const TaskCenterPage({super.key, this.refreshTick = 0});
  final int refreshTick;
  @override
  State<TaskCenterPage> createState() => _TaskCenterPageState();
}

class _TaskCenterPageState extends State<TaskCenterPage> {
  int _filter = 0;
  final _repository = TaskDraftRepository();
  final _executionRepository = TaskExecutionRepository();
  final List<TaskDraftRecord> _drafts = [];
  final Set<String> _runningTaskIds = {};
  final Map<String, TaskExecutionCancellationToken> _cancellationTokens = {};
  final Map<String, TaskExecutionSnapshot> _taskProgress = {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadDrafts();
  }

  @override
  void didUpdateWidget(TaskCenterPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshTick != widget.refreshTick) _loadDrafts();
  }

  Future<void> _loadDrafts() async {
    final results = await Future.wait(
        [_repository.loadDrafts(), _executionRepository.loadAllSnapshots()]);
    if (!mounted) return;
    final drafts = results[0] as List<TaskDraftRecord>;
    final snapshots = results[1] as List<TaskExecutionSnapshot>;
    setState(() {
      _drafts
        ..clear()
        ..addAll(drafts);
      // Restore last execution state so failed members can be retried
      // after leaving the page or restarting the app. A task running
      // right now keeps its live in-memory progress.
      for (final snapshot in snapshots) {
        if (!_runningTaskIds.contains(snapshot.taskId)) {
          _taskProgress[snapshot.taskId] = snapshot;
        }
      }
      _loading = false;
    });
  }

  bool _isFinished(TaskDraftRecord draft) {
    final progress = _taskProgress[draft.id];
    return progress != null && progress.status != TaskRunStatus.running;
  }

  bool _isRunning(TaskDraftRecord draft) =>
      _runningTaskIds.contains(draft.id) ||
      _taskProgress[draft.id]?.status == TaskRunStatus.running;

  List<TaskDraftRecord> get _visibleDrafts => _drafts.where((draft) {
        return switch (_filter) {
          1 => _taskProgress[draft.id] == null,
          2 => _isRunning(draft),
          3 => _isFinished(draft),
          _ => true,
        };
      }).toList();

  int _filterCount(int filter) => _drafts.where((draft) {
        return switch (filter) {
          1 => _taskProgress[draft.id] == null,
          2 => _isRunning(draft),
          3 => _isFinished(draft),
          _ => true,
        };
      }).length;

  Future<void> _openAssignment(TaskDraftRecord draft) async {
    await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) =>
            _TaskAssignmentPage(draft: draft, repository: _repository)));
    await _loadDrafts();
  }

  Future<void> _runTask(TaskDraftRecord draft,
      {String? retryMemberId, bool retryFailed = false}) async {
    final previous = _taskProgress[draft.id];
    final isRetry = retryFailed || retryMemberId != null;
    if (isRetry && previous == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('没有可重试的执行记录，请先启动任务。')),
      );
      return;
    }
    if (draft.assignments.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请先配置任务角色与成员，再启动执行。')),
      );
      return;
    }
    final token = TaskExecutionCancellationToken();
    final apiClient = OpenAICompatibleClient();
    final invoker = TaskMemberApiInvoker(
      profiles: ApiProfileRepository(),
      members: ModelMemberRepository(),
      client: apiClient,
    );
    setState(() {
      _runningTaskIds.add(draft.id);
      _cancellationTokens[draft.id] = token;
      if (!isRetry) _taskProgress.remove(draft.id);
    });
    try {
      final taskContext = [
        TaskContextItem(
            id: 'task_goal', kind: 'task_goal', content: draft.goal),
      ];
      if (draft.webSearchEnabled) {
        final query = '${draft.title} ${draft.goal}'.trim();
        try {
          final results = await KeenableConnectorRepository()
              .search(query.length > 300 ? query.substring(0, 300) : query);
          taskContext.add(TaskContextItem(
              id: 'web_search',
              kind: 'web_search',
              content: buildWebSearchContext(query, results)));
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                content: Text(results.isEmpty
                    ? '已联网搜索，无结果，成员将如实说明。'
                    : '已联网搜索，${results.length} 个来源已加入任务上下文：'
                        '${results.map((r) => r.url).join(' ')}')));
          }
        } on KeenableFailure catch (error) {
          taskContext.add(TaskContextItem(
              id: 'web_search',
              kind: 'web_search',
              content: '【联网搜索失败】${error.message}'
                  '基于已有知识完成任务，不要编造来源或链接。'));
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                content: Text('联网搜索失败：${error.message}任务继续，成员不编造来源。')));
          }
        } catch (_) {
          taskContext.add(const TaskContextItem(
              id: 'web_search',
              kind: 'web_search',
              content: '【联网搜索失败】未知错误。基于已有知识完成任务，不要编造来源或链接。'));
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('联网搜索失败：未知错误。任务继续，成员不编造来源。')));
          }
        }
      }
      Future<void> onUpdate(TaskExecutionSnapshot progress) async {
        // Persist every state transition, not only the final result. The
        // repository serializes concurrent member updates.
        await _executionRepository.saveSnapshot(progress);
        if (!mounted) return;
        setState(() => _taskProgress[draft.id] = progress);
      }

      final engine = TaskExecutionEngine();
      final snapshot = isRetry
          ? await engine.retryMembers(
              task: draft,
              previous: previous!,
              memberId: retryMemberId,
              availableContext: taskContext,
              invokeMember: invoker.call,
              cancellationToken: token,
              onUpdate: onUpdate,
            )
          : await engine.execute(
              task: draft,
              availableContext: taskContext,
              invokeMember: invoker.call,
              cancellationToken: token,
              onUpdate: onUpdate,
            );
      await _executionRepository.saveSnapshot(snapshot);
      try {
        await const MethodChannel('modeloffice/files').invokeMethod('notify', {
          'title': _taskStatusLabel(snapshot.status),
          'body': '「${draft.title}」完成 ${snapshot.completedCount}/${snapshot.members.length}'
              '${snapshot.failedCount > 0 ? '，失败 ${snapshot.failedCount}' : ''}',
        });
      } catch (_) {
        // Notification is best-effort; result dialog still shows.
      }
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(_taskStatusLabel(snapshot.status)),
          content: SizedBox(
            width: double.maxFinite,
            child: ListView(
              shrinkWrap: true,
              children: snapshot.members
                  .map((member) => Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(children: [
                              Expanded(
                                  child: Text(member.assignment.memberName,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w700))),
                              Text(_memberStatusLabel(member.status),
                                  style: TextStyle(fontSize: 11, color: muted)),
                            ]),
                            const SizedBox(height: 5),
                            if (member.output != null)
                              CopyableText(member.output!,
                                  style: const TextStyle(
                                      fontSize: 12, height: 1.5))
                            else if (member.error != null) ...[
                              CopyableText(member.error!,
                                  style: const TextStyle(
                                      fontSize: 12, color: Color(0xFFB34A4A))),
                              Text('长按可复制完整错误',
                                  style: TextStyle(fontSize: 10, color: muted)),
                            ],
                          ],
                        ),
                      ))
                  .toList(),
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('关闭'))
          ],
        ),
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('任务执行失败：$error')),
        );
      }
    } finally {
      apiClient.close();
      if (mounted) {
        setState(() {
          _runningTaskIds.remove(draft.id);
          _cancellationTokens.remove(draft.id);
        });
      }
    }
  }

  void _cancelTask(String taskId) {
    _cancellationTokens[taskId]?.cancel();
  }

  String _taskStatusLabel(TaskRunStatus status) => switch (status) {
        TaskRunStatus.completed => '任务已完成',
        TaskRunStatus.partial => '任务部分完成',
        TaskRunStatus.failed => '任务失败',
        TaskRunStatus.cancelled => '任务已取消',
        TaskRunStatus.running => '任务执行中',
      };

  String _memberStatusLabel(TaskMemberRunStatus status) => switch (status) {
        TaskMemberRunStatus.pending => '等待中',
        TaskMemberRunStatus.running => '执行中',
        TaskMemberRunStatus.completed => '已完成',
        TaskMemberRunStatus.failed => '失败',
        TaskMemberRunStatus.cancelled => '已取消',
      };

  Future<void> _createDraft() async {
    final draft = await showModalBottomSheet<TaskDraftRecord>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const _TaskComposer(),
    );
    if (draft != null && mounted) {
      await _repository.saveDraft(draft);
      setState(() => _drafts.insert(0, draft));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: canvas,
        body: SafeArea(
            bottom: false,
            child: CustomScrollView(slivers: [
              SliverToBoxAdapter(
                  child: Padding(
                padding: const EdgeInsets.fromLTRB(
                    pageHorizontalPadding, 24, pageHorizontalPadding, 22),
                child: PageHeader(
                  title: '任务',
                  subtitle: '明确目标、分配职责、追踪交付。',
                  action: IconButton(
                      onPressed: _createDraft,
                      icon: Icon(CupertinoIcons.plus, color: ink)),
                ),
              )),
              SliverToBoxAdapter(
                  child: Padding(
                padding: const EdgeInsets.fromLTRB(
                    pageHorizontalPadding, 0, pageHorizontalPadding, 0),
                child: SegmentedControl(children: [
                  SegmentedTab(
                      label: '全部 ${_filterCount(0)}',
                      selected: _filter == 0,
                      onTap: () => setState(() => _filter = 0)),
                  SegmentedTab(
                      label: '草稿 ${_filterCount(1)}',
                      selected: _filter == 1,
                      onTap: () => setState(() => _filter = 1)),
                  SegmentedTab(
                      label: '执行中 ${_filterCount(2)}',
                      selected: _filter == 2,
                      onTap: () => setState(() => _filter = 2)),
                  SegmentedTab(
                      label: '已完成 ${_filterCount(3)}',
                      selected: _filter == 3,
                      onTap: () => setState(() => _filter = 3)),
                ]),
              )),
              SliverToBoxAdapter(
                  child: Padding(
                padding: const EdgeInsets.symmetric(
                    horizontal: pageHorizontalPadding),
                child: SectionHeading('任务列表',
                    trailing: Text('${_visibleDrafts.length} 项',
                        style: TextStyle(fontSize: 11, color: muted))),
              )),
              if (_loading)
                const SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(child: CircularProgressIndicator()))
              else if (_visibleDrafts.isNotEmpty)
                SliverPadding(
                    padding: const EdgeInsets.fromLTRB(pageHorizontalPadding, 0,
                        pageHorizontalPadding, pageBottomPadding),
                    sliver: SliverList(
                        delegate: SliverChildBuilderDelegate(
                      (context, index) {
                        final draft = _visibleDrafts[index];
                        return Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: _DraftCard(
                                draft: draft,
                                onConfigure: () => _openAssignment(draft),
                                onRun: () => _runTask(draft),
                                onCancel: () => _cancelTask(draft.id),
                                onRetryFailed: () =>
                                    _runTask(draft, retryFailed: true),
                                onRetryMember: (memberId) =>
                                    _runTask(draft, retryMemberId: memberId),
                                running: _runningTaskIds.contains(draft.id),
                                progress: _taskProgress[draft.id]));
                      },
                      childCount: _visibleDrafts.length,
                    )))
              else
                SliverFillRemaining(
                    hasScrollBody: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(pageHorizontalPadding,
                          0, pageHorizontalPadding, pageBottomPadding),
                      child: EmptyState(
                        icon: CupertinoIcons.checkmark_circle,
                        title: _filter == 2
                            ? '暂无执行中的任务'
                            : _filter == 3
                                ? '暂无已完成任务'
                                : '从一个清晰目标开始',
                        detail: _filter == 2
                            ? '当前没有正在执行的任务。新建任务草稿并完成成员分配后，即可启动协作。'
                            : _filter == 3
                                ? '执行结束的任务（完成、部分完成、失败或取消）会显示在这里，失败成员可直接重试。'
                                : _filter == 1
                                    ? '还没有未执行的草稿。新建任务草稿并完成成员分配后，即可启动协作。'
                                    : '先描述目标与预期产出，再配置成员职责。确认分工后即可启动协作。',
                        action: _filter < 2
                            ? OutlinedButton.icon(
                                onPressed: _createDraft,
                                icon: const Icon(CupertinoIcons.plus, size: 16),
                                label: const Text('新建任务草稿'),
                                style: OutlinedButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 18)),
                              )
                            : null,
                      ),
                    )),
            ])),
      );
}

class _TaskComposer extends StatefulWidget {
  const _TaskComposer();
  @override
  State<_TaskComposer> createState() => _TaskComposerState();
}

class _TaskComposerState extends State<_TaskComposer> {
  final _title = TextEditingController();
  final _goal = TextEditingController();
  String _mode = '并行协作';
  String _role = '研究分析';
  final _customResponsibilities = TextEditingController();
  String _customScopeValue = 'task_and_shared_sources';
  final _customOutput = TextEditingController(text: '结构化报告');
  final _customProhibitions = TextEditingController();
  final _customCollaboration = TextEditingController();
  final List<ChatAttachment> _attachments = [];
  bool _webSearch = false;

  Future<void> _addAttachments() async {
    if (_attachments.length >= maxChatAttachments) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('一次最多添加 6 个附件。')));
      return;
    }
    final picked = await pickChatAttachments(context);
    if (!mounted || picked.isEmpty) return;
    setState(() => _attachments
        .addAll(picked.take(maxChatAttachments - _attachments.length)));
  }

  @override
  void dispose() {
    _title.dispose();
    _goal.dispose();
    _customResponsibilities.dispose();
    _customOutput.dispose();
    _customProhibitions.dispose();
    _customCollaboration.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SafeArea(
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
                Text('新建任务草稿',
                    style: TextStyle(
                        fontSize: 24, fontWeight: FontWeight.w700, color: ink)),
                const SizedBox(height: 6),
                Text('先定义任务目标，成员与任务角色在下一步分配。',
                    style: TextStyle(fontSize: 12, color: muted)),
                const SizedBox(height: 22),
                const FieldLabel('任务名称'),
                TextField(
                    controller: _title,
                    keyboardType: TextInputType.text,
                    decoration: appInputDecoration('例如：竞品研究与策略评估')),
                const SizedBox(height: 20),
                const FieldLabel('任务目标与要求'),
                TextField(
                    controller: _goal,
                    keyboardType: TextInputType.multiline,
                    minLines: 4,
                    maxLines: 6,
                    decoration: appInputDecoration('描述背景、要解决的问题和期望交付物')),
                const SizedBox(height: 20),
                const FieldLabel('任务附件（可选，最多 6 个）'),
                if (_attachments.isNotEmpty) ...[
                  PendingAttachmentsRow(
                    attachments: _attachments,
                    onRemove: (index) =>
                        setState(() => _attachments.removeAt(index)),
                  ),
                  const SizedBox(height: 10),
                ],
                OutlinedButton.icon(
                  onPressed: _addAttachments,
                  icon: const Icon(CupertinoIcons.plus, size: 16),
                  label: Text(_attachments.isEmpty
                      ? '添加图片或文件'
                      : '继续添加（${_attachments.length}/6）'),
                ),
                const SizedBox(height: 6),
                Text('派活时附件随任务发给每位成员：图片按多模态发送，文本文件内容附带并标注文件名。',
                    style: TextStyle(fontSize: 11, color: muted)),
                const SizedBox(height: 20),
                Material(
                  color: Colors.transparent,
                  child: SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('联网搜索',
                        style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: ink)),
                    subtitle: Text('派活前搜 Keenable，来源链接进上下文。查询会被服务商记录，私密问题慎开。',
                        style: TextStyle(fontSize: 11, color: muted)),
                    value: _webSearch,
                    onChanged: (v) => setState(() => _webSearch = v),
                  ),
                ),
                const SizedBox(height: 8),
                const FieldLabel('执行方式'),
                DropdownButtonFormField<String>(
                    initialValue: _mode,
                    decoration: appInputDecoration('选择执行方式'),
                    items: const ['并行协作', '顺序执行']
                        .map((x) => DropdownMenuItem(value: x, child: Text(x)))
                        .toList(),
                    onChanged: (v) => setState(() => _mode = v ?? _mode)),
                const SizedBox(height: 20),
                const FieldLabel('首个任务角色模板'),
                DropdownButtonFormField<String>(
                    initialValue: _role,
                    decoration: appInputDecoration('选择任务内职责'),
                    items: [
                      ...TaskRolePresets.all.map((item) => item.name),
                      '自定义角色'
                    ]
                        .map((x) => DropdownMenuItem(value: x, child: Text(x)))
                        .toList(),
                    onChanged: (v) => setState(() => _role = v ?? _role)),
                if (_role == '自定义角色') ...[
                  const SizedBox(height: 14),
                  const FieldLabel('角色职责'),
                  TextField(
                      controller: _customResponsibilities,
                      keyboardType: TextInputType.multiline,
                      minLines: 2,
                      maxLines: 4,
                      decoration: appInputDecoration('说明该角色负责完成什么')),
                  const SizedBox(height: 12),
                  const FieldLabel('可查看的上下文范围'),
                  DropdownButtonFormField<String>(
                      initialValue: _customScopeValue,
                      decoration: appInputDecoration('选择允许读取的上下文'),
                      items: TaskContextResolver.scopes.entries
                          .map((entry) => DropdownMenuItem(
                              value: entry.key, child: Text(entry.value)))
                          .toList(),
                      onChanged: (value) => setState(() =>
                          _customScopeValue = value ?? _customScopeValue)),
                  const SizedBox(height: 12),
                  const FieldLabel('产出格式'),
                  TextField(
                      controller: _customOutput,
                      keyboardType: TextInputType.text,
                      decoration: appInputDecoration('例如：结论、证据、风险清单')),
                  const SizedBox(height: 12),
                  const FieldLabel('禁止事项'),
                  TextField(
                      controller: _customProhibitions,
                      keyboardType: TextInputType.multiline,
                      minLines: 2,
                      maxLines: 3,
                      decoration: appInputDecoration('明确不能做什么')),
                  const SizedBox(height: 12),
                  const FieldLabel('协作规则'),
                  TextField(
                      controller: _customCollaboration,
                      keyboardType: TextInputType.multiline,
                      minLines: 2,
                      maxLines: 3,
                      decoration: appInputDecoration('说明与其他角色如何交接')),
                ],
                const SizedBox(height: 10),
                Text('角色属于任务，不绑定模型成员。角色定义会保存版本快照；成员分配在保存草稿后进行。',
                    style: TextStyle(fontSize: 11, height: 1.55, color: muted)),
                const SizedBox(height: 22),
                SizedBox(
                    width: double.infinity,
                    height: buttonHeight,
                    child: FilledButton(
                      onPressed: () {
                        if (_title.text.trim().isEmpty ||
                            _goal.text.trim().isEmpty) {
                          return;
                        }
                        final roleDefinition = _role == '自定义角色'
                            ? TaskRoleDefinition(
                                id: 'custom_${DateTime.now().microsecondsSinceEpoch}',
                                name: '自定义角色',
                                responsibilities:
                                    _customResponsibilities.text.trim(),
                                contextScope: _customScopeValue,
                                outputFormat: _customOutput.text.trim(),
                                prohibitions: _customProhibitions.text.trim(),
                                collaborationRules:
                                    _customCollaboration.text.trim(),
                              )
                            : TaskRolePresets.all
                                .firstWhere((item) => item.name == _role);
                        Navigator.pop(
                            context,
                            TaskDraftRecord(
                              id: DateTime.now()
                                  .microsecondsSinceEpoch
                                  .toString(),
                              title: _title.text.trim(),
                              goal: _goal.text.trim(),
                              mode: _mode,
                              role: _role,
                              roles: [roleDefinition],
                              attachments: List.of(_attachments),
                              webSearchEnabled: _webSearch,
                            ));
                      },
                      style: FilledButton.styleFrom(
                          backgroundColor: ink,
                          shape: RoundedRectangleBorder(
                              borderRadius:
                                  BorderRadius.circular(buttonRadius))),
                      child: const Text('保存草稿'),
                    )),
              ])),
        ),
      );
}

class _TaskAssignmentPage extends StatefulWidget {
  const _TaskAssignmentPage({required this.draft, required this.repository});
  final TaskDraftRecord draft;
  final TaskDraftRepository repository;
  @override
  State<_TaskAssignmentPage> createState() => _TaskAssignmentPageState();
}

class _TaskAssignmentPageState extends State<_TaskAssignmentPage> {
  final _membersRepository = ModelMemberRepository();
  List<ModelMemberConfig> _members = [];
  late List<TaskRoleDefinition> _roles;
  final Map<String, String> _selectedRoles = {};
  bool _loading = true;
  bool _saving = false;
  late bool _webSearch = widget.draft.webSearchEnabled;

  @override
  void initState() {
    super.initState();
    _roles = widget.draft.roles.isEmpty
        ? [
            TaskRolePresets.all.firstWhere(
                (role) => role.name == widget.draft.role,
                orElse: () => TaskRolePresets.all.first)
          ]
        : List.of(widget.draft.roles);
    for (final assignment in widget.draft.assignments) {
      _selectedRoles[assignment.memberId] = assignment.roleId;
    }
    _loadMembers();
  }

  Future<void> _loadMembers() async {
    final members = await _membersRepository.loadMembers();
    if (!mounted) return;
    setState(() {
      _members = members.where((m) => m.enabled).toList();
      _loading = false;
    });
  }

  Future<void> _addCustomRole() async {
    final name = TextEditingController();
    final responsibilities = TextEditingController();
    String scope = 'task_and_shared_sources';
    final output = TextEditingController(text: '结构化报告');
    final prohibitions = TextEditingController();
    final collaboration = TextEditingController();
    final result = await showDialog<TaskRoleDefinition>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('添加自定义任务角色'),
        content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
              controller: name,
              decoration: const InputDecoration(labelText: '角色名称')),
          TextField(
              controller: responsibilities,
              minLines: 2,
              maxLines: 3,
              decoration: const InputDecoration(labelText: '职责')),
          DropdownButtonFormField<String>(
              initialValue: scope,
              decoration: const InputDecoration(labelText: '上下文范围'),
              items: TaskContextResolver.scopes.entries
                  .map((entry) => DropdownMenuItem(
                      value: entry.key, child: Text(entry.value)))
                  .toList(),
              onChanged: (value) => scope = value ?? scope),
          TextField(
              controller: output,
              decoration: const InputDecoration(labelText: '产出格式')),
          TextField(
              controller: prohibitions,
              minLines: 2,
              maxLines: 3,
              decoration: const InputDecoration(labelText: '禁止事项')),
          TextField(
              controller: collaboration,
              minLines: 2,
              maxLines: 3,
              decoration: const InputDecoration(labelText: '协作规则')),
        ])),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('取消')),
          FilledButton(
              onPressed: () {
                if (name.text.trim().isEmpty ||
                    responsibilities.text.trim().isEmpty) {
                  return;
                }
                Navigator.pop(
                    dialogContext,
                    TaskRoleDefinition(
                      id: 'custom_${DateTime.now().microsecondsSinceEpoch}',
                      name: name.text.trim(),
                      responsibilities: responsibilities.text.trim(),
                      contextScope: scope,
                      outputFormat: output.text.trim(),
                      prohibitions: prohibitions.text.trim(),
                      collaborationRules: collaboration.text.trim(),
                    ));
              },
              child: const Text('添加角色')),
        ],
      ),
    );
    name.dispose();
    responsibilities.dispose();
    output.dispose();
    prohibitions.dispose();
    collaboration.dispose();
    if (result != null && mounted) setState(() => _roles.add(result));
  }

  Future<void> _saveAssignments() async {
    setState(() => _saving = true);
    final byId = {for (final member in _members) member.id: member};
    final assignments = _selectedRoles.entries
        .where((entry) => byId.containsKey(entry.key))
        .map((entry) {
      final member = byId[entry.key]!;
      final role = _roles.firstWhere((item) => item.id == entry.value,
          orElse: () => _roles.first);
      return TaskRoleAssignment(
          memberId: member.id,
          memberName: member.displayName,
          roleId: role.id,
          roleSnapshot: role);
    }).toList();
    final updated = TaskDraftRecord(
      id: widget.draft.id,
      title: widget.draft.title,
      goal: widget.draft.goal,
      mode: widget.draft.mode,
      role: widget.draft.role,
      roles: List.unmodifiable(_roles),
      assignments: assignments,
      attachments: widget.draft.attachments,
      webSearchEnabled: _webSearch,
      status: 'draft',
      schemaVersion: 2,
    );
    await widget.repository.saveDraft(updated);
    if (!mounted) return;
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: canvas,
        appBar: AppBar(
          backgroundColor: canvas,
          foregroundColor: ink,
          elevation: 0,
          title: const Text('任务角色与成员',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.fromLTRB(pageHorizontalPadding, 8,
                    pageHorizontalPadding, pageBottomPadding),
                children: [
                    Surface(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(widget.draft.title,
                                style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                    color: ink)),
                            const SizedBox(height: 6),
                            Text(widget.draft.goal,
                                style: TextStyle(
                                    fontSize: 12, height: 1.55, color: muted)),
                            Material(
                              color: Colors.transparent,
                              child: SwitchListTile(
                                contentPadding: EdgeInsets.zero,
                                title: Text('联网搜索',
                                    style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                        color: ink)),
                                subtitle: Text(
                                    '派活前搜 Keenable，来源进上下文。查询会被记录，私密问题慎开。',
                                    style:
                                        TextStyle(fontSize: 11, color: muted)),
                                value: _webSearch,
                                onChanged: (v) =>
                                    setState(() => _webSearch = v),
                              ),
                            ),
                          ]),
                    ),
                    const SizedBox(height: 20),
                    Row(children: [
                      Expanded(
                          child: Text('任务内角色定义',
                              style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                  color: ink))),
                      TextButton.icon(
                          onPressed: () async {
                            final preset = await showRolePresetPicker(context);
                            if (preset != null && mounted) {
                              setState(() => _roles.add(TaskRoleDefinition(
                                    id: 'preset_${preset.id}_${DateTime.now().microsecondsSinceEpoch}',
                                    name: preset.name,
                                    responsibilities: preset.definition,
                                    contextScope: 'task_and_shared_sources',
                                    outputFormat: '按角色定义产出',
                                    prohibitions: '',
                                    collaborationRules: '',
                                  )));
                            }
                          },
                          icon: const Icon(CupertinoIcons.book, size: 14),
                          label: const Text('从预置库选')),
                      TextButton.icon(
                          onPressed: _addCustomRole,
                          icon: const Icon(CupertinoIcons.plus, size: 14),
                          label: const Text('自定义角色')),
                    ]),
                    ..._roles.map((role) => Padding(
                          padding: const EdgeInsets.only(bottom: 9),
                          child: Surface(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(role.name,
                                      style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w700,
                                          color: ink)),
                                  const SizedBox(height: 6),
                                  Text(role.responsibilities,
                                      style: TextStyle(
                                          fontSize: 11,
                                          height: 1.5,
                                          color: muted)),
                                  const SizedBox(height: 8),
                                  Text(
                                      '上下文：${role.contextScope}  ·  产出：${role.outputFormat}',
                                      style: TextStyle(
                                          fontSize: 10, color: muted)),
                                  if (role.prohibitions.isNotEmpty)
                                    Text('禁止：${role.prohibitions}',
                                        style: TextStyle(
                                            fontSize: 10, color: muted)),
                                  if (role.collaborationRules.isNotEmpty)
                                    Text('协作：${role.collaborationRules}',
                                        style: TextStyle(
                                            fontSize: 10, color: muted)),
                                ]),
                          ),
                        )),
                    const SizedBox(height: 14),
                    Text('成员分配',
                        style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: ink)),
                    const SizedBox(height: 6),
                    Text('同一成员在不同任务中可以承担不同角色；保存时会冻结角色定义快照。',
                        style: TextStyle(fontSize: 11, color: muted)),
                    const SizedBox(height: 10),
                    if (_members.isEmpty)
                      Surface(
                        padding: EdgeInsets.all(20),
                        child: Text('尚未添加模型成员。请先前往「设置 → 成员管理」添加成员。',
                            style: TextStyle(fontSize: 12, color: muted)),
                      )
                    else
                      ..._members.map((member) {
                        final selectedRole = _selectedRoles[member.id];
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Surface(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 8),
                            child: Column(children: [
                              CheckboxListTile(
                                contentPadding: EdgeInsets.zero,
                                value: selectedRole != null,
                                onChanged: (checked) => setState(() {
                                  if (checked == true) {
                                    _selectedRoles[member.id] = _roles.first.id;
                                  } else {
                                    _selectedRoles.remove(member.id);
                                  }
                                }),
                                title: Text(member.displayName,
                                    style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: ink)),
                                subtitle: Text(
                                    '${member.modelId} · ${member.apiProfileName}',
                                    style:
                                        TextStyle(fontSize: 10, color: muted)),
                                activeColor: blue,
                              ),
                              if (selectedRole != null)
                                Padding(
                                  padding: const EdgeInsets.only(
                                      left: 42, right: 8, bottom: 8),
                                  child: DropdownButtonFormField<String>(
                                    initialValue: _roles.any(
                                            (role) => role.id == selectedRole)
                                        ? selectedRole
                                        : _roles.first.id,
                                    decoration: appInputDecoration('分配任务角色'),
                                    items: _roles
                                        .map((role) => DropdownMenuItem(
                                            value: role.id,
                                            child: Text(role.name)))
                                        .toList(),
                                    onChanged: (value) => setState(() =>
                                        _selectedRoles[member.id] =
                                            value ?? _roles.first.id),
                                  ),
                                ),
                            ]),
                          ),
                        );
                      }),
                  ]),
        bottomNavigationBar: SafeArea(
            child: Padding(
          padding: const EdgeInsets.fromLTRB(
              pageHorizontalPadding, 8, pageHorizontalPadding, 14),
          child: SizedBox(
              height: buttonHeight,
              child: FilledButton(
                onPressed: _saving ? null : _saveAssignments,
                style: FilledButton.styleFrom(
                    backgroundColor: ink,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(buttonRadius))),
                child: Text(_saving ? '保存中…' : '保存角色与成员分配'),
              )),
        )),
      );
}

class _DraftCard extends StatefulWidget {
  const _DraftCard({
    required this.draft,
    required this.onConfigure,
    required this.onRun,
    required this.onCancel,
    required this.onRetryFailed,
    required this.onRetryMember,
    required this.running,
    this.progress,
  });
  final TaskDraftRecord draft;
  final VoidCallback onConfigure;
  final VoidCallback onRun;
  final VoidCallback onCancel;
  final VoidCallback onRetryFailed;
  final ValueChanged<String> onRetryMember;
  final bool running;
  final TaskExecutionSnapshot? progress;

  @override
  State<_DraftCard> createState() => _DraftCardState();
}

class _DraftCardState extends State<_DraftCard> {
  bool _expanded = false;
  TaskDraftRecord get draft => widget.draft;
  VoidCallback get onConfigure => widget.onConfigure;
  VoidCallback get onRun => widget.onRun;
  VoidCallback get onCancel => widget.onCancel;
  VoidCallback get onRetryFailed => widget.onRetryFailed;
  ValueChanged<String> get onRetryMember => widget.onRetryMember;
  bool get running => widget.running;
  TaskExecutionSnapshot? get progress => widget.progress;

  String get _badge {
    if (running) return '执行中';
    return switch (progress?.status) {
      TaskRunStatus.completed => '已完成',
      TaskRunStatus.partial => '部分完成',
      TaskRunStatus.failed => '已失败',
      TaskRunStatus.cancelled => '已取消',
      TaskRunStatus.running => '执行中',
      null => '草稿',
    };
  }

  String _memberStatus(TaskMemberRunStatus status) => switch (status) {
        TaskMemberRunStatus.pending => '等待中',
        TaskMemberRunStatus.running => '执行中',
        TaskMemberRunStatus.completed => '已完成',
        TaskMemberRunStatus.failed => '失败',
        TaskMemberRunStatus.cancelled => '已取消',
      };

  @override
  Widget build(BuildContext context) => Surface(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
                child: Text(draft.title,
                    style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: ink))),
            Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                    color: quietTint, borderRadius: BorderRadius.circular(10)),
                child:
                    Text(_badge, style: TextStyle(fontSize: 10, color: muted))),
          ]),
          const SizedBox(height: 8),
          Text(draft.goal,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, height: 1.5, color: muted)),
          if (draft.attachments.isNotEmpty) ...[
            const SizedBox(height: 10),
            AttachmentViews(attachments: draft.attachments),
          ],
          const SizedBox(height: 12),
          Row(children: [
            Icon(CupertinoIcons.arrow_2_circlepath, size: 13, color: muted),
            const SizedBox(width: 5),
            Text(draft.mode, style: TextStyle(fontSize: 10, color: muted)),
            const SizedBox(width: 14),
            Icon(CupertinoIcons.person_crop_circle, size: 13, color: muted),
            const SizedBox(width: 5),
            Text('成员：${draft.assignments.length} 位',
                style: TextStyle(fontSize: 10, color: muted)),
            if (draft.webSearchEnabled) ...[
              const SizedBox(width: 14),
              const Icon(CupertinoIcons.globe, size: 13, color: blue),
              const SizedBox(width: 5),
              const Text('联网搜索', style: TextStyle(fontSize: 10, color: blue)),
            ],
          ]),
          if (progress != null) ...[
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: Text(
                  '已完成 ${progress!.completedCount} / ${progress!.members.length}',
                  style: TextStyle(
                      fontSize: 11, fontWeight: FontWeight.w600, color: ink),
                ),
              ),
              Text('失败 ${progress!.failedCount}',
                  style: TextStyle(fontSize: 10, color: muted)),
            ]),
            const SizedBox(height: 7),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: progress!.members.isEmpty
                    ? 0
                    : (progress!.completedCount + progress!.failedCount) /
                        progress!.members.length,
                minHeight: 5,
                backgroundColor: quietTint,
                valueColor: const AlwaysStoppedAnimation<Color>(blue),
              ),
            ),
          ],
          if (progress != null && _expanded) ...[
            const SizedBox(height: 10),
            ...progress!.members.map((member) => Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: switch (member.status) {
                                TaskMemberRunStatus.completed =>
                                  const Color(0xFF3FAE6A),
                                TaskMemberRunStatus.failed =>
                                  const Color(0xFFD95D55),
                                TaskMemberRunStatus.running =>
                                  const Color(0xFFE8A13D),
                                _ => const Color(0xFFC3CBD8),
                              },
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                    '${member.assignment.memberName} · ${_memberStatus(member.status)}',
                                    style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: ink)),
                                if (member.error != null)
                                  CopyableText(member.error!,
                                      style: const TextStyle(
                                          fontSize: 11,
                                          height: 1.45,
                                          color: Color(0xFFB34A4A))),
                              ]),
                        ),
                        if (!running &&
                            member.status == TaskMemberRunStatus.failed)
                          IconButton(
                            tooltip: '重试 ${member.assignment.memberName}',
                            onPressed: () =>
                                onRetryMember(member.assignment.memberId),
                            icon: const Icon(CupertinoIcons.arrow_clockwise,
                                size: 17, color: blue),
                          ),
                      ]),
                )),
          ],
          const SizedBox(height: 8),
          Row(children: [
            if (progress != null)
              OutlinedButton(
                  onPressed: () => setState(() => _expanded = !_expanded),
                  style:
                      OutlinedButton.styleFrom(minimumSize: const Size(0, 40)),
                  child: Text(_expanded ? '收起' : '查看')),
            TextButton(onPressed: onConfigure, child: const Text('配置角色与成员')),
            const Spacer(),
            if (running)
              OutlinedButton(
                  onPressed: onCancel,
                  style:
                      OutlinedButton.styleFrom(minimumSize: const Size(0, 40)),
                  child: const Text('取消任务'))
            else ...[
              if ((progress?.failedCount ?? 0) > 0) ...[
                OutlinedButton(
                    onPressed: onRetryFailed,
                    style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 40)),
                    child: Text('重试失败成员 (${progress!.failedCount})')),
                const SizedBox(width: 8),
              ],
              FilledButton(
                  onPressed: onRun,
                  style: FilledButton.styleFrom(
                      backgroundColor: ink, minimumSize: const Size(0, 40)),
                  child: Text(progress == null ? '启动任务' : '重新执行')),
            ],
          ]),
        ]),
      );
}
