from pathlib import Path


def replace(path: str, old: str, new: str) -> None:
    p = Path(path)
    text = p.read_text()
    if old not in text:
        raise SystemExit(f"Expected text not found in {path}")
    p.write_text(text.replace(old, new, 1))


replace(
    "lib/screens/chats.dart",
    "if(widget.chat.kind=='direct'){\n"
    "    await c.callMember(widget.chat,members.first,onChunk:(chunk){if(mounted)setState(()=>streaming+=chunk);});\n"
    "   }else{\n",
    "if(widget.chat.kind=='direct'){\n"
    "    final member=members.first;\n"
    "    if(!member.enabled) throw Exception('该成员已停用，请先在成员页面启用');\n"
    "    await c.callMember(widget.chat,member,onChunk:(chunk){if(mounted)setState(()=>streaming+=chunk);});\n"
    "   }else{\n",
)

replace(
    "lib/screens/chats.dart",
    "await Future.wait(targets.map((member)=>c.callMember(widget.chat,member,onChunk:(_){ })));",
    "for(final member in targets) {\n"
    "     await c.callMember(widget.chat,member,onChunk:(_){ });\n"
    "    }",
)

replace(
    "lib/state/app_controller.dart",
    "Future<void> executeTask(WorkTask task,List<ModelMember> selected) async {\n"
    "    await db.update('tasks',{'status':'正在执行'},'id=?',[task.id]); await refresh();\n"
    "    final futures=selected.map((m) async {",
    "Future<void> executeTask(WorkTask task,List<ModelMember> selected) async {\n"
    "    final executable=selected.where((m)=>m.enabled&&!m.deleted).toList();\n"
    "    if(executable.isEmpty) throw Exception('没有可用的已启用成员');\n"
    "    await db.update('tasks',{'status':'正在执行'},'id=?',[task.id]); await refresh();\n"
    "    await db.remove('task_results','task_id=?',[task.id]);\n"
    "    final futures=executable.map((m) async {",
)

replace(
    "lib/services/model_api.dart",
    "    await for(final bytes in response.stream.transform(utf8.decoder)) {\n"
    "      pending+=bytes;\n"
    "      while(pending.contains('\\n')) {\n"
    "        final cut=pending.indexOf('\\n');\n"
    "        final line=pending.substring(0,cut).trim();\n"
    "        pending=pending.substring(cut+1);\n"
    "        if(!line.startsWith('data:')) continue;\n"
    "        final data=line.substring(5).trim();\n"
    "        if(data=='[DONE]') continue;\n"
    "        try {\n"
    "          final json=jsonDecode(data) as Map<String,dynamic>;\n"
    "          final delta=json['choices']?[0]?['delta']?['content'];\n"
    "          if(delta is String && delta.isNotEmpty) { buffer.write(delta); onChunk(delta); }\n"
    "        } catch (_) {}\n"
    "      }\n"
    "    }\n",
    "    void consumeLine(String rawLine) {\n"
    "      final line=rawLine.trim();\n"
    "      if(!line.startsWith('data:')) return;\n"
    "      final data=line.substring(5).trim();\n"
    "      if(data.isEmpty || data=='[DONE]') return;\n"
    "      try {\n"
    "        final json=jsonDecode(data);\n"
    "        if(json is! Map) return;\n"
    "        final choices=json['choices'];\n"
    "        if(choices is! List || choices.isEmpty) return;\n"
    "        final choice=choices.first;\n"
    "        if(choice is! Map) return;\n"
    "        final delta=choice['delta'];\n"
    "        final content=delta is Map ? delta['content'] : null;\n"
    "        if(content is String && content.isNotEmpty) { buffer.write(content); onChunk(content); }\n"
    "      } catch (_) {}\n"
    "    }\n"
    "    await for(final bytes in response.stream.transform(utf8.decoder)) {\n"
    "      pending+=bytes;\n"
    "      while(pending.contains('\\n')) {\n"
    "        final cut=pending.indexOf('\\n');\n"
    "        consumeLine(pending.substring(0,cut));\n"
    "        pending=pending.substring(cut+1);\n"
    "      }\n"
    "    }\n"
    "    consumeLine(pending);\n",
)

replace(
    "lib/services/model_api.dart",
    "  Uri _uri(String base,String suffix) {\n"
    "    final normalized=base.trim().replaceAll(RegExp(r'/+$'),'');\n",
    "  Uri _uri(String base,String suffix) {\n"
    "    final normalized=base.trim().replaceAll(RegExp(r'/+$'),'');\n"
    "    final parsed=Uri.tryParse(normalized);\n"
    "    if(parsed==null || (!parsed.hasScheme) || (parsed.scheme!='http' && parsed.scheme!='https') || parsed.host.isEmpty) {\n"
    "      throw Exception('Base URL 无效，请填写以 http:// 或 https:// 开头的完整地址');\n"
    "    }\n",
)

replace(
    "lib/screens/archive.dart",
    " Future<void> search(String q)async{final r=await context.read<AppController>().searchArchive(q);if(mounted)setState(()=>rows=r);}\n",
    " Future<void> search(String q)async{\n"
    "  final r=await context.read<AppController>().searchArchive(q);\n"
    "  if(mounted && controller.text==q)setState(()=>rows=r);\n"
    " }\n"
    " @override void initState(){super.initState();search('');}\n",
)
replace(
    "lib/screens/archive.dart",
    "  Expanded(child:FutureBuilder<List<Map<String,Object?>>>(future:context.read<AppController>().searchArchive(''),builder:(ctx,snapshot){\n"
    "   if(rows.isEmpty&&snapshot.hasData)rows=snapshot.data!;\n"
    "   return ListView(padding:const EdgeInsets.fromLTRB(18,4,18,18),children:rows.map((r)=>Card(margin:const EdgeInsets.only(bottom:9),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(17),side:const BorderSide(color:Color(0xFFE9EDF2))),child:ListTile(contentPadding:const EdgeInsets.symmetric(horizontal:14,vertical:4),\n"
    "    leading:Icon(r['type']=='task'?Icons.task_alt:Icons.chat_outlined),title:Text(r['title'] as String),\n"
    "    subtitle:Text(r['type']=='task'?'任务':'聊天'),trailing:Text(r['type'] as String)))).toList());\n"
    "  }))",
    "  Expanded(child:ListView(padding:const EdgeInsets.fromLTRB(18,4,18,18),children:rows.map((r)=>Card(margin:const EdgeInsets.only(bottom:9),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(17),side:const BorderSide(color:Color(0xFFE9EDF2))),child:ListTile(contentPadding:const EdgeInsets.symmetric(horizontal:14,vertical:4),\n"
    "    leading:Icon(r['type']=='task'?Icons.task_alt:Icons.chat_outlined),title:Text(r['title'] as String),\n"
    "    subtitle:Text(r['type']=='task'?'任务':'聊天'),trailing:Text(r['type'] as String)))).toList()))",
)

print("Applied runtime safety and response parsing fixes.")
