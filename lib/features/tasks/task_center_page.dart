import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../data/task_draft_repository.dart';

const _ink = Color(0xFF17243A);
const _muted = Color(0xFF8491A3);
const _blue = Color(0xFF477DE8);
const _line = Color(0xFFE9EDF3);
const _canvas = Color(0xFFF4F6FA);

class TaskCenterPage extends StatefulWidget {
  const TaskCenterPage({super.key});
  @override
  State<TaskCenterPage> createState() => _TaskCenterPageState();
}
class _TaskCenterPageState extends State<TaskCenterPage> {
  int _filter = 0;
  final _repository = TaskDraftRepository();
  final List<TaskDraftRecord> _drafts = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadDrafts();
  }

  Future<void> _loadDrafts() async {
    final drafts = await _repository.loadDrafts();
    if (!mounted) return;
    setState(() { _drafts..clear()..addAll(drafts); _loading = false; });
  }

  Future<void> _createDraft() async {
    final draft = await showModalBottomSheet<TaskDraftRecord>(
      context: context, isScrollControlled: true, backgroundColor: Colors.transparent,
      builder: (_) => const _TaskComposer(),
    );
    if (draft != null && mounted) {
      await _repository.saveDraft(draft);
      setState(() => _drafts.insert(0, draft));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: _canvas,
    body: SafeArea(bottom: false, child: CustomScrollView(slivers: [
      SliverToBoxAdapter(child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 22, 18, 20),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('任务', style: TextStyle(fontSize: 30, fontWeight: FontWeight.w700, letterSpacing: -.7, color: _ink)),
            SizedBox(height: 7),
            Text('明确目标、分配职责、追踪交付。', style: TextStyle(fontSize: 13, color: _muted)),
          ])),
          IconButton(onPressed: _createDraft, icon: const Icon(CupertinoIcons.plus, color: _ink)),
        ]),
      )),
      SliverToBoxAdapter(child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Row(children: [
          Expanded(child: _OverviewCard(value: _drafts.length.toString(), label: '任务草稿', icon: CupertinoIcons.doc_text)),
          const SizedBox(width: 10),
          const Expanded(child: _OverviewCard(value: '—', label: '执行中', icon: CupertinoIcons.arrow_2_circlepath)),
          const SizedBox(width: 10),
          const Expanded(child: _OverviewCard(value: '—', label: '已完成', icon: CupertinoIcons.checkmark_circle)),
        ]),
      )),
      SliverToBoxAdapter(child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 22, 20, 0),
        child: Container(
          padding: const EdgeInsets.all(5),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: _line)),
          child: Row(children: [
            _TaskFilter(label: '全部', selected: _filter == 0, onTap: () => setState(() => _filter = 0)),
            _TaskFilter(label: '草稿', selected: _filter == 1, onTap: () => setState(() => _filter = 1)),
            _TaskFilter(label: '执行中', selected: _filter == 2, onTap: () => setState(() => _filter = 2)),
            _TaskFilter(label: '已完成', selected: _filter == 3, onTap: () => setState(() => _filter = 3)),
          ]),
        ),
      )),
      SliverToBoxAdapter(child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 24, 22, 12),
        child: Row(children: [const Expanded(child: Text('任务列表', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: _ink))), Text('${_drafts.length} 项草稿', style: const TextStyle(fontSize: 11, color: _muted))]),
      )),
      if (_loading)
        const SliverFillRemaining(hasScrollBody: false, child: Center(child: CircularProgressIndicator()))
      else if (_drafts.isNotEmpty && (_filter == 0 || _filter == 1))
        SliverPadding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 110), sliver: SliverList(delegate: SliverChildBuilderDelegate(
          (context, index) => Padding(padding: const EdgeInsets.only(bottom: 10), child: _DraftCard(draft: _drafts[index])),
          childCount: _drafts.length,
        )))
      else
        SliverFillRemaining(hasScrollBody: false, child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 110),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 34),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22), border: Border.all(color: _line)),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Container(width: 62, height: 62, decoration: BoxDecoration(color: const Color(0xFFEAF0FF), borderRadius: BorderRadius.circular(20)), child: const Icon(CupertinoIcons.checkmark_circle, size: 27, color: _blue)),
              const SizedBox(height: 17),
              Text(_filter == 2 ? '暂无执行中的任务' : _filter == 3 ? '暂无已完成任务' : '从一个清晰目标开始', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: _ink)),
              const SizedBox(height: 7),
              const Text('创建任务草稿，描述目标与预期产出。成员配置完成后，再分配任务角色并启动执行。', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, height: 1.65, color: _muted)),
              const SizedBox(height: 20),
              OutlinedButton.icon(onPressed: _createDraft, icon: const Icon(CupertinoIcons.plus, size: 16), label: const Text('新建任务草稿'), style: OutlinedButton.styleFrom(foregroundColor: _blue, side: const BorderSide(color: Color(0xFFDCE6FA)), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)), padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12))),
            ]),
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
  @override
  void dispose() { _title.dispose(); _goal.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Container(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .9),
      padding: EdgeInsets.fromLTRB(22, 12, 22, MediaQuery.viewInsetsOf(context).bottom + 22),
      decoration: const BoxDecoration(color: _canvas, borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      child: SingleChildScrollView(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Center(child: Container(width: 38, height: 4, decoration: BoxDecoration(color: const Color(0xFFD7DDE7), borderRadius: BorderRadius.circular(4)))),
        const SizedBox(height: 22),
        const Text('新建任务草稿', style: TextStyle(fontSize: 23, fontWeight: FontWeight.w700, color: _ink)),
        const SizedBox(height: 6),
        const Text('先定义任务目标，成员与任务角色在下一步分配。', style: TextStyle(fontSize: 12, color: _muted)),
        const SizedBox(height: 22),
        const _Label('任务名称'),
        TextField(controller: _title, keyboardType: TextInputType.text, decoration: _decoration('例如：竞品研究与策略评估')),
        const SizedBox(height: 16),
        const _Label('任务目标与要求'),
        TextField(controller: _goal, keyboardType: TextInputType.multiline, minLines: 4, maxLines: 6, decoration: _decoration('描述背景、要解决的问题和期望交付物')),
        const SizedBox(height: 16),
        const _Label('执行方式'),
        DropdownButtonFormField<String>(value: _mode, decoration: _decoration('选择执行方式'), items: const ['并行协作', '顺序执行'].map((x) => DropdownMenuItem(value: x, child: Text(x))).toList(), onChanged: (v) => setState(() => _mode = v ?? _mode)),
        const SizedBox(height: 16),
        const _Label('首个任务角色模板'),
        DropdownButtonFormField<String>(value: _role, decoration: _decoration('选择任务内职责'), items: const ['研究分析', '事实核查', '方案设计', '风险审查', '代码实现', '自定义角色'].map((x) => DropdownMenuItem(value: x, child: Text(x))).toList(), onChanged: (v) => setState(() => _role = v ?? _role)),
        const SizedBox(height: 10),
        const Text('角色属于任务，不绑定模型成员。正式派发时可为每位成员单独设置职责、上下文范围与产出格式。', style: TextStyle(fontSize: 11, height: 1.55, color: _muted)),
        const SizedBox(height: 22),
        SizedBox(width: double.infinity, height: 50, child: FilledButton(
          onPressed: () {
            if (_title.text.trim().isEmpty || _goal.text.trim().isEmpty) return;
            Navigator.pop(context, TaskDraftRecord(id: DateTime.now().microsecondsSinceEpoch.toString(), title: _title.text.trim(), goal: _goal.text.trim(), mode: _mode, role: _role));
          },
          style: FilledButton.styleFrom(backgroundColor: _ink, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15))),
          child: const Text('保存草稿'),
        )),
      ])),
    ),
  );
}

class _OverviewCard extends StatelessWidget {
  const _OverviewCard({required this.value, required this.label, required this.icon});
  final String value, label; final IconData icon;
  @override
  Widget build(BuildContext context) => Container(height: 82, padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: _line)), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Row(children: [Icon(icon, size: 14, color: _muted), const Spacer(), Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: _ink))]),
    const Spacer(), Text(label, style: const TextStyle(fontSize: 10, color: _muted)),
  ]));
}
class _TaskFilter extends StatelessWidget {
  const _TaskFilter({required this.label, required this.selected, required this.onTap});
  final String label; final bool selected; final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Expanded(child: GestureDetector(onTap: onTap, child: AnimatedContainer(duration: const Duration(milliseconds: 180), padding: const EdgeInsets.symmetric(vertical: 10), decoration: BoxDecoration(color: selected ? const Color(0xFFEAF0FF) : Colors.transparent, borderRadius: BorderRadius.circular(11)), child: Center(child: Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: selected ? _blue : _muted))))));
}
class _DraftCard extends StatelessWidget {
  const _DraftCard({required this.draft});
  final TaskDraftRecord draft;
  @override
  Widget build(BuildContext context) => Container(padding: const EdgeInsets.all(16), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: _line)), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Row(children: [Expanded(child: Text(draft.title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: _ink))), Container(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5), decoration: BoxDecoration(color: const Color(0xFFF0F3F8), borderRadius: BorderRadius.circular(8)), child: const Text('草稿', style: TextStyle(fontSize: 10, color: _muted)))]),
    const SizedBox(height: 8), Text(draft.goal, maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, height: 1.5, color: _muted)),
    const SizedBox(height: 12), Row(children: [const Icon(CupertinoIcons.arrow_2_circlepath, size: 13, color: _muted), const SizedBox(width: 5), Text(draft.mode, style: const TextStyle(fontSize: 10, color: _muted)), const SizedBox(width: 14), const Icon(CupertinoIcons.person_crop_circle, size: 13, color: _muted), const SizedBox(width: 5), Text('角色模板：${draft.role}', style: const TextStyle(fontSize: 10, color: _muted))]),
  ]));
}
class _Label extends StatelessWidget {
  const _Label(this.value); final String value;
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(value, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: _ink)));
}
InputDecoration _decoration(String hint) => InputDecoration(hintText: hint, hintStyle: const TextStyle(fontSize: 12, color: Color(0xFFAAB3C0)), filled: true, fillColor: Colors.white, contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15), border: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: const BorderSide(color: _line)), enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: const BorderSide(color: _line)), focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: const BorderSide(color: _blue, width: 1.3)));
