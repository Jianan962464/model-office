from pathlib import Path

def replace_once(path, old, new, label):
    p=Path(path); s=p.read_text()
    if new in s: return
    if old not in s: raise SystemExit(label + ': source anchor missing')
    p.write_text(s.replace(old,new,1))

# Schema v3: retain the pre-delete enabled state.
replace_once('lib/data/app_database.dart',
"openDatabase(path, version: 2, onUpgrade: (d, oldVersion, newVersion) async { if (oldVersion < 2) { await d.execute('ALTER TABLE members ADD COLUMN use_own_credentials INTEGER NOT NULL DEFAULT 0'); await d.execute('ALTER TABLE members ADD COLUMN base_url_override TEXT'); } }, onCreate:",
"openDatabase(path, version: 3, onUpgrade: (d, oldVersion, newVersion) async { if (oldVersion < 2) { await d.execute('ALTER TABLE members ADD COLUMN use_own_credentials INTEGER NOT NULL DEFAULT 0'); await d.execute('ALTER TABLE members ADD COLUMN base_url_override TEXT'); } if (oldVersion < 3) { await d.execute('ALTER TABLE members ADD COLUMN deleted_was_enabled INTEGER NOT NULL DEFAULT 1'); } }, onCreate:",
"database migration")
p=Path('lib/data/app_database.dart'); s=p.read_text()
s=s.replace('use_own_credentials INTEGER NOT NULL DEFAULT 0,base_url_override TEXT)', 'use_own_credentials INTEGER NOT NULL DEFAULT 0,base_url_override TEXT,deleted_was_enabled INTEGER NOT NULL DEFAULT 1)')
p.write_text(s)

# Resolve model catalog with either shared or member-specific credentials.
p=Path('lib/services/model_api.dart'); s=p.read_text()
if 'fetchModelsWithCredentials' not in s:
    anchor='  Future<List<String>> fetchModels(ApiProfile api) async {'
    methods="""  Future<List<String>> fetchModelsWithCredentials({required String baseUrl,required String key}) async {
    if(key.trim().isEmpty) throw Exception('API Key 不能为空');
    final r=await _client.get(_uri(baseUrl,'/models'),headers:{'Authorization':'Bearer '+key.trim(),'Accept':'application/json'}).timeout(const Duration(seconds:20));
    if(r.statusCode<200||r.statusCode>=300) throw Exception('模型列表请求失败（'+r.statusCode.toString()+'）：'+r.body);
    final data=(jsonDecode(r.body) as Map)['data'];
    if(data is! List) throw Exception('模型列表响应格式不正确');
    return data.whereType<Map>().map((e)=>e['id']?.toString()??'').where((e)=>e.isNotEmpty).toSet().toList()..sort();
  }
  Future<List<String>> fetchModelsForMember(ApiProfile api,ModelMember member) async {
    final key=await _effectiveKey(api,member);
    return fetchModelsWithCredentials(baseUrl:_effectiveBaseUrl(api,member),key:key);
  }

"""
    if anchor not in s: raise SystemExit('ModelApi model-list anchor missing')
    s=s.replace(anchor,methods+anchor,1)
s=s.replace('final response=await _client.send(request);','final response=await _client.send(request).timeout(const Duration(seconds:90));')
p.write_text(s)

# Controller operations.
p=Path('lib/state/app_controller.dart'); s=p.read_text()
anchor='  Future<void> updateApiKey(String apiId,String key)=>api.saveKey(apiId,key);'
if 'Future<void> updateApiProfile' not in s:
    add="""
  Future<void> updateApiProfile(ApiProfile a,{required String name,required String baseUrl}) async {
    await db.put('api_profiles',ApiProfile(id:a.id,name:name.trim(),baseUrl:baseUrl.trim(),provider:a.provider,createdAt:a.createdAt).toMap()); await refresh();
  }
  Future<void> deleteApiProfile(ApiProfile a) async {
    final linked=await db.all('members',where:'api_id=?',args:[a.id]);
    if(linked.isNotEmpty) throw Exception('该配置仍有关联模型成员，请先迁移或删除成员');
    await db.remove('api_profiles','id=?',[a.id]); await api.deleteKey(a.id); await refresh();
  }
  Future<void> replaceApiKey(String apiId,String key) async {
    if(key.trim().isEmpty) throw Exception('API Key 不能为空');
    await api.saveKey(apiId,key.trim());
  }
"""
    if anchor not in s: raise SystemExit('Controller API anchor missing')
    s=s.replace(anchor,anchor+add,1)
anchor='  Future<List<String>> modelsFor(ApiProfile a)=>api.fetchModels(a);'
if 'modelsForCredentials' not in s:
    s=s.replace(anchor,anchor+"""
  Future<List<String>> modelsForCredentials(String url,String key)=>api.fetchModelsWithCredentials(baseUrl:url,key:key);
  Future<List<String>> modelsForMember(ModelMember m) async { final a=apis.firstWhere((x)=>x.id==m.apiId); return api.fetchModelsForMember(a,m); }
""",1)
anchor='  Future<void> renameMember(ModelMember m,String name) async {'
if 'Future<void> updateMember(' not in s:
    add="""  Future<void> updateMember(ModelMember current,{required String name,required String modelId,required double temperature,required int maxTokens,required bool useOwnCredentials,String? memberApiKey,String? baseUrlOverride}) async {
    final supplied=memberApiKey?.trim()??'';
    if(useOwnCredentials&&!current.useOwnCredentials&&supplied.isEmpty) throw Exception('切换为独立凭证时必须填写 API Key');
    final profile=apis.firstWhere((a)=>a.id==current.apiId);
    final next=ModelMember(id:current.id,apiId:current.apiId,name:name.trim(),modelId:modelId.trim(),temperature:temperature,maxTokens:maxTokens,enabled:current.enabled,deleted:current.deleted,createdAt:current.createdAt,useOwnCredentials:useOwnCredentials,baseUrlOverride:(baseUrlOverride??'').trim().isEmpty?null:baseUrlOverride!.trim());
    await api.testMemberConnection(profile,next,keyOverride:supplied.isEmpty?null:supplied);
    if(useOwnCredentials&&supplied.isNotEmpty) await api.saveMemberKey(current.id,supplied);
    if(!useOwnCredentials) await api.deleteMemberKey(current.id);
    await db.put('members',next.toMap());
    await db.update('chats',{'title':next.name},'kind=? AND member_id=?',['direct',next.id]); await refresh();
  }
"""
    if anchor not in s: raise SystemExit('Controller member edit anchor missing')
    s=s.replace(anchor,add+anchor,1)
old="""  Future<void> softDeleteMember(ModelMember m) async {
    await db.update('members',{'deleted':1,'enabled':0},'id=?',[m.id]); await refresh();
  }
  Future<void> restoreMember(ModelMember m) async {
    await db.update('members',{'deleted':0,'enabled':1},'id=?',[m.id]);
    await _ensureDirectChat(ModelMember(id:m.id,apiId:m.apiId,name:m.name,modelId:m.modelId,
      temperature:m.temperature,maxTokens:m.maxTokens,enabled:true,deleted:false,createdAt:m.createdAt));
    await refresh();
  }"""
new="""  Future<void> softDeleteMember(ModelMember m) async {
    await db.update('members',{'deleted':1,'deleted_was_enabled':m.enabled?1:0,'enabled':0},'id=?',[m.id]); await refresh();
  }
  Future<void> restoreMember(ModelMember m) async {
    final rows=await db.all('members',where:'id=?',args:[m.id]);
    if(rows.isEmpty) throw Exception('成员记录不存在');
    final enabled=(rows.first['deleted_was_enabled'] as int? ?? 1)==1;
    await db.update('members',{'deleted':0,'enabled':enabled?1:0},'id=?',[m.id]);
    await _ensureDirectChat(ModelMember(id:m.id,apiId:m.apiId,name:m.name,modelId:m.modelId,temperature:m.temperature,maxTokens:m.maxTokens,enabled:enabled,deleted:false,createdAt:m.createdAt,useOwnCredentials:m.useOwnCredentials,baseUrlOverride:m.baseUrlOverride)); await refresh();
  }"""
if old in s: s=s.replace(old,new,1)
elif "'deleted_was_enabled':m.enabled?1:0" not in s: raise SystemExit('Controller delete/restore anchor missing')
p.write_text(s)

# Member page additions.
p=Path('lib/screens/members.dart'); s=p.read_text()
marker="""   Padding(padding:const EdgeInsets.fromLTRB(16,12,16,6),child:Row(children:[
    Expanded(child:Text(showDeleted?'已删除成员':'模型成员',style:const TextStyle(fontSize:17,fontWeight:FontWeight.w700))),"""
replacement="""   if(c.apis.isNotEmpty) Padding(padding:const EdgeInsets.fromLTRB(14,10,14,2),child:Card(elevation:0,child:ExpansionTile(title:Text('供应商 API 配置 ('+c.apis.length.toString()+')'),children:c.apis.map((a)=>ListTile(dense:true,title:Text(a.name),subtitle:Text(a.baseUrl,maxLines:1,overflow:TextOverflow.ellipsis),trailing:PopupMenuButton<String>(onSelected:(v)async{if(v=='edit')await _editApi(context,a);if(v=='delete')await _deleteApi(context,a);},itemBuilder:(_)=>const [PopupMenuItem(value:'edit',child:Text('编辑配置 / 更换 Key')),PopupMenuItem(value:'delete',child:Text('删除配置'))]))).toList()))),
   Padding(padding:const EdgeInsets.fromLTRB(16,12,16,6),child:Row(children:[
    Expanded(child:Text(showDeleted?'已删除成员':'模型成员',style:const TextStyle(fontSize:17,fontWeight:FontWeight.w700))),"""
if marker in s: s=s.replace(marker,replacement,1)
elif '供应商 API 配置 (' not in s: raise SystemExit('Members API section anchor missing')
s=s.replace("if(v=='rename')await _rename(context,m);","if(v=='rename')await _rename(context,m); if(v=='edit')await _editMember(context,m);",1)
s=s.replace("const PopupMenuItem(value:'rename',child:Text('重命名')),","const PopupMenuItem(value:'edit',child:Text('编辑成员 / 凭证')),const PopupMenuItem(value:'rename',child:Text('重命名')),",1)
s=s.replace("found=await c.modelsFor(api);if(found.isNotEmpty)model.text=found.first;","found=useOwn?await c.modelsForCredentials(ownBase.text.trim().isEmpty?api.baseUrl:ownBase.text.trim(),ownKey.text.trim()):await c.modelsFor(api);if(found.isNotEmpty)model.text=found.first;",1)
anchor=' Future<void> _rename(BuildContext context,ModelMember m)async{'
if '_editMember(BuildContext context' not in s:
    methods=r''' Future<void> _editMember(BuildContext context,ModelMember m) async {
  final c=context.read<AppController>(); final name=TextEditingController(text:m.name),model=TextEditingController(text:m.modelId),key=TextEditingController(),base=TextEditingController(text:m.baseUrlOverride??''),temp=TextEditingController(text:m.temperature.toString()),tokens=TextEditingController(text:m.maxTokens.toString());
  bool own=m.useOwnCredentials,busy=false; String? error; List<String> found=[];
  await showDialog(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,set)=>AlertDialog(title:const Text('编辑模型成员'),content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
   TextField(controller:name,decoration:const InputDecoration(labelText:'显示名称')),TextField(controller:model,decoration:const InputDecoration(labelText:'模型 ID')),
   TextField(controller:temp,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:const InputDecoration(labelText:'Temperature')),TextField(controller:tokens,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'Max tokens')),
   SwitchListTile(contentPadding:EdgeInsets.zero,title:const Text('使用成员独立凭证'),subtitle:Text(own?'独立 API Key；关闭后切回共享 Key':'继承供应商共享 Key'),value:own,onChanged:(v)=>set(()=>own=v)),
   if(own)TextField(controller:key,obscureText:false,autocorrect:false,enableSuggestions:true,decoration:InputDecoration(labelText:m.useOwnCredentials?'新 API Key（留空保留现有）':'成员独立 API Key')),
   if(own)TextField(controller:base,keyboardType:TextInputType.url,decoration:const InputDecoration(labelText:'独立 Base URL（留空继承）')),
   Align(alignment:Alignment.centerLeft,child:TextButton.icon(onPressed:busy?null:()async{set(()=>busy=true);try{if(own){final saved=key.text.trim().isEmpty?(await c.api.readMemberKey(m.id)??''):key.text.trim();found=await c.modelsForCredentials(base.text.trim().isEmpty?c.apis.firstWhere((a)=>a.id==m.apiId).baseUrl:base.text.trim(),saved);}else{found=await c.modelsForMember(m);}if(found.isNotEmpty&&!found.contains(model.text))model.text=found.first;}catch(e){set(()=>error=e.toString());}finally{if(ctx.mounted)set(()=>busy=false);}},icon:const Icon(Icons.refresh),label:const Text('按当前凭证拉取模型'))),
   if(found.isNotEmpty)DropdownButtonFormField<String>(value:found.contains(model.text)?model.text:found.first,isExpanded:true,items:found.map((x)=>DropdownMenuItem(value:x,child:Text(x,overflow:TextOverflow.ellipsis))).toList(),onChanged:(v){if(v!=null)model.text=v;},decoration:const InputDecoration(labelText:'模型目录')),
   if(error!=null)Text(error!,style:const TextStyle(color:Colors.red)),
  ])),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('取消')),FilledButton(onPressed:busy?null:()async{final t=double.tryParse(temp.text),n=int.tryParse(tokens.text);if(name.text.trim().isEmpty||model.text.trim().isEmpty||t==null||n==null||n<1){set(()=>error='请检查名称、模型 ID 和参数');return;}set(()=>busy=true);try{await c.updateMember(m,name:name.text,modelId:model.text,temperature:t,maxTokens:n,useOwnCredentials:own,memberApiKey:key.text,baseUrlOverride:own?base.text:null);if(ctx.mounted)Navigator.pop(ctx);}catch(e){if(ctx.mounted)set(()=>error=e.toString().replaceFirst('Exception: ',''));}finally{if(ctx.mounted)set(()=>busy=false);}},child:Text(busy?'测试中…':'测试实际调用并保存'))])));
 }
 Future<void> _editApi(BuildContext context,ApiProfile a) async {
  final c=context.read<AppController>();final name=TextEditingController(text:a.name),url=TextEditingController(text:a.baseUrl),key=TextEditingController();String? error;bool busy=false;
  await showDialog(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,set)=>AlertDialog(title:const Text('编辑供应商 API 配置'),content:Column(mainAxisSize:MainAxisSize.min,children:[TextField(controller:name,decoration:const InputDecoration(labelText:'配置名称')),TextField(controller:url,decoration:const InputDecoration(labelText:'Base URL')),TextField(controller:key,obscureText:false,autocorrect:false,enableSuggestions:true,decoration:const InputDecoration(labelText:'更换 API Key（留空保留）')),if(error!=null)Text(error!,style:const TextStyle(color:Colors.red))]),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('取消')),FilledButton(onPressed:busy?null:()async{if(name.text.trim().isEmpty||url.text.trim().isEmpty){set(()=>error='名称和 Base URL 不能为空');return;}set(()=>busy=true);try{final old=await c.api.readKey(a.id),candidate=key.text.trim().isEmpty?(old??''):key.text.trim();if(candidate.isEmpty)throw Exception('请填写 API Key');await c.api.testApiConnection(baseUrl:url.text.trim(),key:candidate);if(key.text.trim().isNotEmpty)await c.replaceApiKey(a.id,key.text);await c.updateApiProfile(a,name:name.text,baseUrl:url.text);if(ctx.mounted)Navigator.pop(ctx);}catch(e){if(ctx.mounted)set(()=>error=e.toString().replaceFirst('Exception: ',''));}finally{if(ctx.mounted)set(()=>busy=false);}},child:Text(busy?'测试中…':'测试连接并保存'))])));
 }
 Future<void> _deleteApi(BuildContext context,ApiProfile a) async {
  final yes=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('删除 API 配置？'),content:const Text('仅允许删除未关联成员的配置，并清除共享 API Key。'),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('取消')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('删除'))]));if(yes!=true||!context.mounted)return;try{await context.read<AppController>().deleteApiProfile(a);}catch(e){if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString().replaceFirst('Exception: ',''))));}
 }
'''
    if anchor not in s: raise SystemExit('Members edit method anchor missing')
    s=s.replace(anchor,methods+anchor,1)
p.write_text(s)

Path('test').mkdir(exist_ok=True)
Path('test/model_member_test.dart').write_text("""import 'package:flutter_test/flutter_test.dart';
import 'package:model_office/models/entities.dart';
void main() {
 group('ModelMember persistence contract', () {
  test('shared credential mode round-trips', () { const m=ModelMember(id:'shared',apiId:'api',name:'Shared',modelId:'model'); final r=ModelMember.fromMap(m.toMap()); expect(r.useOwnCredentials,isFalse); expect(r.baseUrlOverride,isNull); expect(r.enabled,isTrue); });
  test('independent credential mode and endpoint round-trip', () { const m=ModelMember(id:'own',apiId:'api',name:'Own',modelId:'model',useOwnCredentials:true,baseUrlOverride:'https://other.example/v1'); final r=ModelMember.fromMap(m.toMap()); expect(r.useOwnCredentials,isTrue); expect(r.baseUrlOverride,'https://other.example/v1'); });
  test('disabled and deleted flags remain independent', () { const m=ModelMember(id:'deleted',apiId:'api',name:'Deleted',modelId:'model',enabled:false,deleted:true); final r=ModelMember.fromMap(m.toMap()); expect(r.enabled,isFalse); expect(r.deleted,isTrue); });
 });
}
""")
print('Member lifecycle and credentials completion patch applied')
