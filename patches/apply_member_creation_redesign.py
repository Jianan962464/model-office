from pathlib import Path
p = Path("lib/screens/members.dart")
s = p.read_text()
start = s.index(" Future<void> _addMember(BuildContext context)async{")
end = s.index(" Future<void> _editMember(BuildContext context,ModelMember m)", start)
replacement = r'''
 Future<void> _addMember(BuildContext context) async {
  final c = context.read<AppController>();
  if (c.apis.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('请先添加 API 配置')));
    return;
  }
  ApiProfile api = c.apis.first;
  final name = TextEditingController();
  final model = TextEditingController();
  final search = TextEditingController();
  final ownKey = TextEditingController();
  final ownBase = TextEditingController();
  List<String> found = [];
  bool busy = false, saving = false, useOwn = false;
  String? error, status;

  try {
    await showDialog<void>(
      context: context,
      barrierDismissible: !busy && !saving,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setState) {
          final filtered = found.where((x) => search.text.trim().isEmpty ||
            x.toLowerCase().contains(search.text.trim().toLowerCase())).toList();

          Future<void> loadModels() async {
            setState(() { busy = true; error = null; status = null; });
            try {
              final base = useOwn && ownBase.text.trim().isNotEmpty ? ownBase.text.trim() : api.baseUrl;
              final models = useOwn
                ? await c.modelsForCredentials(base, ownKey.text.trim())
                : await c.modelsFor(api);
              if (models.isEmpty) throw Exception('服务商未返回模型，请检查凭证或手动填写模型 ID。');
              setState(() {
                found = models;
                if (!models.contains(model.text.trim())) model.text = models.first;
                status = '已获取 ' + models.length.toString() + ' 个模型';
              });
            } catch (e) {
              setState(() { found = []; status = null; error = '模型列表获取失败：$e'; });
            } finally { setState(() => busy = false); }
          }

          Future<void> testAndSave() async {
            if (name.text.trim().isEmpty) { setState(() => error = '请填写成员显示名称。'); return; }
            if (model.text.trim().isEmpty) { setState(() => error = '请选择或填写模型 ID。'); return; }
            if (useOwn && ownKey.text.trim().isEmpty) { setState(() => error = '请填写成员独立 API Key。'); return; }
            setState(() { saving = true; error = null; });
            try {
              await c.testMemberCredentials(api, name.text.trim(), model.text.trim(),
                useOwnCredentials: useOwn,
                memberApiKey: useOwn ? ownKey.text.trim() : null,
                baseUrlOverride: useOwn && ownBase.text.trim().isNotEmpty ? ownBase.text.trim() : null);
              await c.addMember(apiId: api.id, name: name.text.trim(), modelId: model.text.trim(),
                useOwnCredentials: useOwn,
                memberApiKey: useOwn ? ownKey.text.trim() : null,
                baseUrlOverride: useOwn && ownBase.text.trim().isNotEmpty ? ownBase.text.trim() : null);
              if (dialogContext.mounted) Navigator.pop(dialogContext);
              if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('模型成员“' + name.text.trim() + '”已添加')));
            } catch (e) {
              setState(() { saving = false; error = '模型实际调用测试失败，成员尚未保存：$e'; });
            }
          }

          Widget section(String title, String subtitle, Widget child) => Container(
            width: double.infinity, margin: const EdgeInsets.only(bottom: 15), padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18),
              border: Border.all(color: const Color(0xFFE5E5EA))),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Color(0xFF1C1C1E))),
              const SizedBox(height: 4),
              Text(subtitle, style: const TextStyle(fontSize: 12, height: 1.4, color: Color(0xFF8E8E93))),
              const SizedBox(height: 14), child,
            ]),
          );

          return Dialog(
            insetPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
            child: SafeArea(child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: 560, maxHeight: MediaQuery.sizeOf(dialogContext).height * .94),
              child: Column(children: [
                Padding(padding: const EdgeInsets.fromLTRB(22, 20, 14, 16), child: Row(children: [
                  const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('添加模型成员', style: TextStyle(fontSize: 23, fontWeight: FontWeight.w700, color: Color(0xFF1C1C1E))),
                    SizedBox(height: 5),
                    Text('按步骤配置成员，保存前会验证模型实际调用。',
                      style: TextStyle(fontSize: 13, color: Color(0xFF8E8E93))),
                  ])),
                  IconButton(onPressed: busy || saving ? null : () => Navigator.pop(dialogContext),
                    icon: const Icon(CupertinoIcons.xmark_circle_fill, color: Color(0xFFC7C7CC), size: 25)),
                ])),
                const Divider(height: 1),
                Expanded(child: ListView(
                  keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(18, 18, 18, 24),
                  children: [
                    section('01 关联 API 配置', '选择已保存的供应商配置；共享 API Key 默认由该配置统一管理。',
                      DropdownButtonFormField<ApiProfile>(value: api, isExpanded: true,
                        decoration: const InputDecoration(labelText: '供应商 / API 配置', prefixIcon: Icon(CupertinoIcons.link)),
                        items: c.apis.map((a) => DropdownMenuItem(value: a, child: Text(a.name, overflow: TextOverflow.ellipsis))).toList(),
                        onChanged: saving ? null : (v) { if (v != null) setState(() { api=v; found=[]; model.clear(); error=null; status=null; }); })),
                    section('02 成员基本信息', '显示名称用于成员列表、聊天列表和任务协作中识别该模型。',
                      Column(children: [
                        TextField(controller: name, textCapitalization: TextCapitalization.sentences,
                          decoration: const InputDecoration(labelText: '成员显示名称', hintText: '例如：DeepSeek 助手', prefixIcon: Icon(CupertinoIcons.person))),
                        const SizedBox(height: 12),
                        TextField(controller: model, autocorrect: false, enableSuggestions: false,
                          decoration: const InputDecoration(labelText: '模型 ID', hintText: '从模型列表选择，或输入自定义模型 ID', prefixIcon: Icon(CupertinoIcons.cube_box))),
                      ])),
                    section('03 凭证使用方式', '推荐继承共享凭证；只有需要独立权限或独立计费时才开启覆盖。',
                      Column(children: [
                        Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(color: const Color(0xFFF2F7FF), borderRadius: BorderRadius.circular(13)),
                          child: Row(children: [
                            const Icon(CupertinoIcons.lock_shield, color: Color(0xFF007AFF), size: 20),
                            const SizedBox(width: 10),
                            const Expanded(child: Text('继承 API 配置凭证', style: TextStyle(fontWeight: FontWeight.w600))),
                            Switch.adaptive(value: useOwn, onChanged: saving ? null : (v) => setState(() {
                              useOwn=v; found=[]; status=null; error=null;
                            })),
                          ])),
                        const SizedBox(height: 8),
                        Align(alignment: Alignment.centerLeft, child: Text(
                          useOwn ? '已开启独立凭证：此成员将使用自己的 API Key。' : '当前使用“' + api.name + '”的共享 API Key。',
                          style: const TextStyle(fontSize: 12, color: Color(0xFF8E8E93)))),
                        if (useOwn) ...[
                          const SizedBox(height: 12),
                          TextField(controller: ownKey, autocorrect: false, enableSuggestions: true,
                            enableInteractiveSelection: true, obscureText: false,
                            decoration: const InputDecoration(labelText: '成员独立 API Key', hintText: '粘贴该成员专用密钥', prefixIcon: Icon(CupertinoIcons.key)),
                            onChanged: (_) => setState(() { found=[]; status=null; })),
                          const SizedBox(height: 12),
                          TextField(controller: ownBase, keyboardType: TextInputType.url, autocorrect: false,
                            decoration: const InputDecoration(labelText: '独立 Base URL（可选）', hintText: '留空则继承 API 配置地址', prefixIcon: Icon(CupertinoIcons.globe)),
                            onChanged: (_) => setState(() { found=[]; status=null; })),
                        ],
                      ])),
                    section('04 拉取并选择模型', '按当前凭证获取模型目录；也可以手动填写服务商提供的模型 ID。',
                      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        OutlinedButton.icon(onPressed: busy || saving ? null : loadModels,
                          icon: busy ? const SizedBox(width: 17, height: 17, child: CircularProgressIndicator(strokeWidth: 2))
                            : const Icon(CupertinoIcons.arrow_down_to_line),
                          label: Text(busy ? '正在获取模型…' : '获取当前凭证可用模型')),
                        if (status != null) Padding(padding: const EdgeInsets.only(top: 8),
                          child: Text(status!, style: const TextStyle(fontSize: 12, color: Color(0xFF248A52)))),
                        if (found.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          TextField(controller: search, decoration: const InputDecoration(labelText: '搜索模型', prefixIcon: Icon(Icons.search)),
                            onChanged: (_) => setState(() {})),
                          const SizedBox(height: 8),
                          Container(height: 190, decoration: BoxDecoration(border: Border.all(color: const Color(0xFFE5E5EA)), borderRadius: BorderRadius.circular(12)),
                            child: ListView.separated(itemCount: filtered.length,
                              separatorBuilder: (_,__) => const Divider(height: 1, indent: 14),
                              itemBuilder: (_,i) { final item=filtered[i]; final selected=model.text.trim()==item;
                                return ListTile(selected:selected, selectedTileColor: const Color(0xFFF0F6FF),
                                  title: Text(item, maxLines: 1, overflow: TextOverflow.ellipsis),
                                  trailing: selected ? const Icon(Icons.check_circle, color: Color(0xFF007AFF)) : null,
                                  onTap: () => setState(() => model.text=item));
                              })),
                        ],
                      ])),
                    if (error != null) Container(margin: const EdgeInsets.only(bottom: 12), padding: const EdgeInsets.all(13),
                      decoration: BoxDecoration(color: const Color(0xFFFFF2F1), borderRadius: BorderRadius.circular(12)),
                      child: Text(error!, style: const TextStyle(color: Color(0xFFC62828), fontSize: 13, height: 1.4))),
                  ],
                )),
                const Divider(height: 1),
                Padding(padding: const EdgeInsets.fromLTRB(18, 12, 18, 16), child: Row(children: [
                  Expanded(child: OutlinedButton(onPressed: busy || saving ? null : () => Navigator.pop(dialogContext), child: const Text('取消'))),
                  const SizedBox(width: 12),
                  Expanded(flex: 2, child: FilledButton.icon(onPressed: busy || saving ? null : testAndSave,
                    icon: saving ? const SizedBox(width: 17, height: 17, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Icon(CupertinoIcons.checkmark_shield),
                    label: Text(saving ? '正在测试并保存…' : '测试模型并创建成员'))),
                ])),
              ]),
            )),
          );
        },
      ),
    );
  } finally {
    name.dispose(); model.dispose(); search.dispose(); ownKey.dispose(); ownBase.dispose();
  }
 }
'''
s = s[:start] + replacement + s[end:]
p.write_text(s)
print("Redesigned add-member flow.")
