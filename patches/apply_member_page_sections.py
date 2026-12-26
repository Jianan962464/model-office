from pathlib import Path
p=Path('lib/screens/members.dart'); s=p.read_text()
s=s.replace("import 'chats.dart';\\n", '')
s=s.replace(' Future<void> _rename(', ' // ignore: unused_element\\n Future<void> _rename(', 1)
start=s.index(' @override Widget build(BuildContext context){'); end=s.index(' Widget _metric(',start)
new=r'''
 @override Widget build(BuildContext context){
  final c=context.watch<AppController>();
  return Column(children:[
   pageTitle('成员',action:IconButton(onPressed:()=>section==1?_addApi(context):_addMember(context),icon:const Icon(Icons.add_circle_outline))),
   Padding(padding:const EdgeInsets.fromLTRB(18,0,18,12),child:CupertinoSlidingSegmentedControl<int>(
    groupValue:section,backgroundColor:const Color(0xFFE5E5EA),thumbColor:Colors.white,padding:const EdgeInsets.all(3),
    children:const {0:Padding(padding:EdgeInsets.symmetric(horizontal:7,vertical:9),child:Text('全部成员')),
     1:Padding(padding:EdgeInsets.symmetric(horizontal:7,vertical:9),child:Text('API 配置')),
     2:Padding(padding:EdgeInsets.symmetric(horizontal:7,vertical:9),child:Text('模型管理'))},
    onValueChanged:(v){if(v!=null)setState(()=>section=v);})),
   Expanded(child:section==0?_memberPanel(c):section==1?_apiPanel(c):_modelPanel(c)),
   SafeArea(top:false,child:Padding(padding:const EdgeInsets.fromLTRB(18,8,18,12),child:SizedBox(width:double.infinity,
    child:FilledButton.icon(onPressed:()=>section==1?_addApi(context):_addMember(context),
     icon:Icon(section==1?Icons.cloud_upload_outlined:Icons.person_add_alt_1),
     label:Text(section==1?'添加 API 配置':'添加模型成员'),
     style:FilledButton.styleFrom(minimumSize:const Size(0,50),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(14))))))),
  ]);
 }
 Widget _memberPanel(AppController c){
  final source=showDeleted?c.deletedMembers:c.members;
  final rows=source.where((m)=>query.isEmpty||m.name.toLowerCase().contains(query.toLowerCase())||m.modelId.toLowerCase().contains(query.toLowerCase())).toList();
  return Column(children:[
   Padding(padding:const EdgeInsets.fromLTRB(18,0,18,12),child:TextField(onChanged:(v)=>setState(()=>query=v),
    decoration:InputDecoration(hintText:'搜索成员名称或模型 ID',prefixIcon:const Icon(Icons.search),filled:true,fillColor:const Color(0xFFF1F4F8),border:OutlineInputBorder(borderRadius:BorderRadius.circular(14),borderSide:BorderSide.none)))),
   Padding(padding:const EdgeInsets.symmetric(horizontal:18),child:Row(children:[
    Expanded(child:SizedBox(height:70,child:_metric('模型成员',c.members.length,Icons.groups_outlined))),const SizedBox(width:10),
    Expanded(child:SizedBox(height:70,child:_metric('在线成员',c.members.where((m)=>m.enabled).length,Icons.check_circle_outline)))])),
   Padding(padding:const EdgeInsets.fromLTRB(18,10,18,6),child:Row(children:[
    const Expanded(child:Text('成员列表',style:TextStyle(fontSize:16,fontWeight:FontWeight.w700))),
    CupertinoSlidingSegmentedControl<bool>(groupValue:showDeleted,backgroundColor:const Color(0xFFE5E5EA),thumbColor:Colors.white,
     children:const {false:Padding(padding:EdgeInsets.symmetric(horizontal:9,vertical:6),child:Text('正常')),true:Padding(padding:EdgeInsets.symmetric(horizontal:9,vertical:6),child:Text('回收站'))},
     onValueChanged:(v){if(v!=null)setState(()=>showDeleted=v);})])),
   Expanded(child:rows.isEmpty?const Center(child:Text('暂无成员记录')):ListView.builder(padding:const EdgeInsets.fromLTRB(18,0,18,12),itemCount:rows.length,itemBuilder:(ctx,i){
    final m=rows[i];return Card(elevation:0,margin:const EdgeInsets.only(bottom:8),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(16),side:const BorderSide(color:Color(0xFFE5E5EA))),
     child:ListTile(leading:CircleAvatar(backgroundColor:const Color(0xFFEAF2FF),child:const Icon(Icons.smart_toy_outlined,color:Color(0xFF1677F9))),
      title:Text(m.name,style:const TextStyle(fontWeight:FontWeight.w600)),subtitle:Text(m.modelId+' · '+_apiName(c,m.apiId)),
      trailing:PopupMenuButton<String>(onSelected:(v)async{if(v=='edit')await _editMember(context,m);if(v=='restore')await c.restoreMember(m);if(v=='delete')await c.softDeleteMember(m);if(v=='enable')await c.setMemberEnabled(m,true);if(v=='disable')await c.setMemberEnabled(m,false);},
       itemBuilder:(_)=>showDeleted?const [PopupMenuItem(value:'restore',child:Text('恢复'))]:[
        const PopupMenuItem(value:'edit',child:Text('编辑成员 / 凭证')),
        if(m.enabled)const PopupMenuItem(value:'disable',child:Text('停用')) else const PopupMenuItem(value:'enable',child:Text('启用')),
        const PopupMenuItem(value:'delete',child:Text('移入回收站'))]),
      onTap:showDeleted?null:()=>_editMember(context,m)));
   }))
  ]);
 }
 Widget _apiPanel(AppController c)=>Column(children:[
  Padding(padding:const EdgeInsets.fromLTRB(18,0,18,12),child:Row(children:[
   Expanded(child:_metric('API 配置',c.apis.length,Icons.cloud_outlined)),const SizedBox(width:10),
   Expanded(child:_metric('关联成员',c.members.length,Icons.link_rounded))])),
  Expanded(child:c.apis.isEmpty?const Center(child:Text('尚未添加 API 配置')):ListView(padding:const EdgeInsets.fromLTRB(18,0,18,12),children:c.apis.map((a){
   final linked=c.members.where((m)=>m.apiId==a.id).toList();
   return Container(margin:const EdgeInsets.only(bottom:10),padding:const EdgeInsets.all(15),
    decoration:BoxDecoration(color:Colors.white,borderRadius:BorderRadius.circular(17),border:Border.all(color:const Color(0xFFE5E5EA))),
    child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
     Row(children:[const CircleAvatar(backgroundColor:Color(0xFFEAF2FF),child:Icon(Icons.cloud_outlined,color:Color(0xFF1677F9))),
      const SizedBox(width:10),Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
       Text(a.name,style:const TextStyle(fontWeight:FontWeight.w700,fontSize:15)),Text(a.provider,style:const TextStyle(color:Color(0xFF8E8E93),fontSize:12))])),
      PopupMenuButton<String>(onSelected:(v){if(v=='edit')_editApi(context,a);if(v=='delete')_deleteApi(context,a);},
       itemBuilder:(_)=>const [PopupMenuItem(value:'edit',child:Text('编辑配置 / 更换 Key')),PopupMenuItem(value:'delete',child:Text('删除配置'))])]),
     const SizedBox(height:10),Text(a.baseUrl,maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(fontSize:12,color:Color(0xFF687582))),
     const SizedBox(height:8),Text('共享凭证保存在本机安全存储 · '+linked.length.toString()+' 个关联成员',style:const TextStyle(fontSize:12,color:Color(0xFF8E8E93))),
     if(linked.isNotEmpty)Padding(padding:const EdgeInsets.only(top:8),child:Wrap(spacing:6,children:linked.map((m)=>Chip(label:Text(m.name),visualDensity:VisualDensity.compact)).toList())),
     const SizedBox(height:8),Row(children:[
      Expanded(child:OutlinedButton(onPressed:()=>_editApi(context,a),child:const Text('管理配置'))),
      const SizedBox(width:8),Expanded(child:FilledButton.tonal(onPressed:()=>_addMember(context,initialApi:a),child:const Text('添加成员')))])
    ]));
  }).toList()))
 ]);
 Widget _modelPanel(AppController c){
  final rows=c.members.where((m)=>query.isEmpty||m.modelId.toLowerCase().contains(query.toLowerCase())||m.name.toLowerCase().contains(query.toLowerCase())).toList();
  return Column(children:[
   Padding(padding:const EdgeInsets.fromLTRB(18,0,18,12),child:TextField(onChanged:(v)=>setState(()=>query=v),decoration:InputDecoration(hintText:'搜索模型 ID 或成员名称',prefixIcon:const Icon(Icons.search),filled:true,fillColor:const Color(0xFFF1F4F8),border:OutlineInputBorder(borderRadius:BorderRadius.circular(14),borderSide:BorderSide.none)))),
   Padding(padding:const EdgeInsets.symmetric(horizontal:18),child:Row(children:[
    Expanded(child:_metric('模型总数',c.members.length,Icons.memory)),const SizedBox(width:8),
    Expanded(child:_metric('已启用',c.members.where((m)=>m.enabled).length,Icons.check_circle_outline)),const SizedBox(width:8),
    Expanded(child:_metric('已停用',c.members.where((m)=>!m.enabled).length,Icons.pause_circle_outline))])),
   Expanded(child:rows.isEmpty?const Center(child:Text('暂无模型')):ListView(padding:const EdgeInsets.fromLTRB(18,12,18,12),children:[
    for(final api in c.apis)...[
     Padding(padding:const EdgeInsets.fromLTRB(2,8,2,8),child:Text(api.name,style:const TextStyle(fontWeight:FontWeight.w700))),
     for(final m in rows.where((m)=>m.apiId==api.id))Container(margin:const EdgeInsets.only(bottom:8),decoration:BoxDecoration(color:Colors.white,borderRadius:BorderRadius.circular(15),border:Border.all(color:const Color(0xFFE5E5EA))),
      child:ListTile(leading:const CircleAvatar(backgroundColor:Color(0xFFEAF2FF),child:Icon(Icons.memory,color:Color(0xFF1677F9))),
       title:Text(m.modelId,maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(fontWeight:FontWeight.w600)),
       subtitle:Text(m.name+' · '+(m.useOwnCredentials?'独立凭证':'共享凭证')),
       trailing:Switch.adaptive(value:m.enabled,onChanged:(v)=>c.setMemberEnabled(m,v)),onTap:()=>_editMember(context,m)))
    ]
   ]))
  ]);
 }
'''
s=s[:start]+new+'\n'+s[end:]
old_fields=" bool showDeleted=false;\n String query='';"
if old_fields not in s:
    raise SystemExit('MembersPage state fields anchor not found')
s=s.replace(old_fields," bool showDeleted=false;\n int section=0;\n String query='';",1)
s=s.replace(' Future<void> _addMember(BuildContext context) async {',' Future<void> _addMember(BuildContext context,{ApiProfile? initialApi}) async {',1)
s=s.replace('  ApiProfile api = c.apis.first;','  ApiProfile api = initialApi ?? c.apis.first;',1)
if 'int section=0;' not in s:
    raise SystemExit('Section state was not inserted')
p.write_text(s)
print('Member page three sections applied.')

# Trigger CI after wiring this patch into the build workflow.
