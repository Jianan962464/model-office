from pathlib import Path
p=Path('lib/services/model_api.dart')
s=p.read_text()
needle='  Future<List<String>> fetchModels(ApiProfile api) async {'
method="""  Future<String> testApiConnection({required String baseUrl, required String key}) async {
    if (key.trim().isEmpty) throw Exception('API Key 不能为空');
    final uri = _uri(baseUrl, '/models');
    late http.Response response;
    try {
      response = await _client.get(uri, headers: {
        'Authorization': 'Bearer ${key.trim()}',
        'Accept': 'application/json',
      }).timeout(const Duration(seconds: 20));
    } on TimeoutException {
      throw Exception('连接超时：服务商在 20 秒内没有响应');
    } catch (e) {
      final message = e.toString();
      if (message.contains('Failed host lookup') || message.contains('SocketException')) {
        throw Exception('域名解析或网络连接失败：$message');
      }
      throw Exception('无法连接 API 服务：$message');
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final detail = response.body.length > 500 ? '${response.body.substring(0, 500)}…' : response.body;
      if (response.statusCode == 401) throw Exception('API Key 无效或未获授权（401）：$detail');
      if (response.statusCode == 403) throw Exception('服务商拒绝访问，请检查权限或账户状态（403）：$detail');
      if (response.statusCode == 404) throw Exception('模型接口不存在（404），请检查 Base URL：$detail');
      if (response.statusCode == 429) throw Exception('请求频率或账户额度受限（429）：$detail');
      throw Exception('连接测试失败（${response.statusCode}）：$detail');
    }
    final decoded = jsonDecode(response.body);
    if (decoded is! Map || decoded['data'] is! List) {
      throw Exception('接口已响应，但返回格式不符合 OpenAI 兼容模型列表格式');
    }
    return '连接成功，鉴权通过，模型接口正常（${(decoded['data'] as List).length} 个模型）';
  }

"""
if 'Future<String> testApiConnection' not in s:
    assert needle in s
    s=s.replace(needle,method+needle)
p.write_text(s)

p=Path('lib/screens/members.dart')
s=p.read_text()
needle="  final ok=await showDialog<bool>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,set)=>AlertDialog(\n   title:const Text('添加 API 配置'),"
replacement="  bool testing=false, tested=false; String? testMessage; bool? testPassed;\n  final ok=await showDialog<bool>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,set)=>AlertDialog(\n   title:const Text('添加 API 配置'),"
assert needle in s
s=s.replace(needle,replacement,1)
needle="     helperText:'普通文本输入，可使用输入法工具栏剪贴板或长按粘贴')),\n   ])),"
replacement="""     helperText:'普通文本输入，可使用输入法工具栏剪贴板或长按粘贴')),
    const SizedBox(height:12),
    SizedBox(width:double.infinity,child:OutlinedButton.icon(
     onPressed:testing?null:()async{
      if(url.text.trim().isEmpty||key.text.trim().isEmpty){set(() {testPassed=false;testMessage='请先填写 Base URL 和 API Key';}); return;}
      set(()=>{testing=true;tested=false;testMessage='正在验证地址、鉴权和模型接口…';});
      try{final result=await context.read<AppController>().api.testApiConnection(baseUrl:url.text.trim(),key:key.text.trim());if(ctx.mounted)set(()=>{tested=true;testPassed=true;testMessage=result;});}
      catch(e){if(ctx.mounted)set(()=>{tested=false;testPassed=false;testMessage=e.toString().replaceFirst('Exception: ','');});}
      finally{if(ctx.mounted)set(()=>testing=false);}
     },
     icon:testing?const SizedBox(width:16,height:16,child:CircularProgressIndicator(strokeWidth:2)):const Icon(Icons.wifi_tethering),
     label:Text(testing?'测试中…':'测试连接'))),
    if(testMessage!=null)Padding(padding:const EdgeInsets.only(top:8),child:Text(testMessage!,style:TextStyle(color:testPassed==true?Colors.green:testPassed==false?Colors.red:null))),
   ])),"""
assert needle in s
s=s.replace(needle,replacement,1)
needle="    FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('保存'))],"
replacement="    FilledButton(onPressed:tested&&testPassed==true?()=>Navigator.pop(ctx,true):null,child:const Text('保存配置'))],"
assert needle in s
s=s.replace(needle,replacement,1)
s=s.replace('set(()=>{', 'set(() {')
p.write_text(s)
print('API connection-test patch applied')


# Restore deleted members and expose member lifecycle controls.
controller = Path('lib/state/app_controller.dart')
cs = controller.read_text()
if 'List<ModelMember> deletedMembers' not in cs:
    cs = cs.replace('  List<ModelMember> members=[];\\n', '  List<ModelMember> members=[];\\n  List<ModelMember> deletedMembers=[];\\n')
    lines = cs.splitlines()
    rebuilt = []
    for line in lines:
        rebuilt.append(line)
        if "members=(await db.all('members',where:'deleted=0'" in line and 'deletedMembers=' not in line:
            indent = line[:len(line)-len(line.lstrip())]
            rebuilt.append(indent + "deletedMembers=(await db.all('members',where:'deleted=1',order:'created_at DESC')).map(ModelMember.fromMap).toList();")
    cs = '\n'.join(rebuilt) + '\n'
    marker = "  Future<void> _ensureDirectChat(ModelMember m) async {"
    methods = """  Future<void> restoreMember(ModelMember m) async {
    await db.update('members',{'deleted':0,'enabled':1},'id=?',[m.id]);
    await _ensureDirectChat(ModelMember(id:m.id,apiId:m.apiId,name:m.name,modelId:m.modelId,
      temperature:m.temperature,maxTokens:m.maxTokens,enabled:true,deleted:false,createdAt:m.createdAt));
    await refresh();
  }
  Future<void> setMemberEnabled(ModelMember m,bool enabled) async {
    await db.update('members',{'enabled':enabled?1:0},'id=?',[m.id]);
    await refresh();
  }
"""
    if methods not in cs:
        assert marker in cs
        cs = cs.replace(marker, methods + marker)
    controller.write_text(cs)

members = Path('lib/screens/members.dart')
ms = members.read_text()
start = ms.index('class MembersPage extends StatelessWidget{')
end = ms.index(' Future<void> _addApi(BuildContext context)async{')
head = """class MembersPage extends StatefulWidget{
 const MembersPage({super.key});
 @override State<MembersPage> createState()=>_MembersPageState();
}
class _MembersPageState extends State<MembersPage>{
 bool showDeleted=false;
 String query='';
 @override Widget build(BuildContext context){
  final c=context.watch<AppController>();
  final source=showDeleted?c.deletedMembers:c.members;
  final visible=source.where((m)=>query.isEmpty||m.name.toLowerCase().contains(query.toLowerCase())||m.modelId.toLowerCase().contains(query.toLowerCase())).toList();
  return Column(children:[
   pageTitle('成员',action:IconButton(tooltip:'添加 API 配置',onPressed:()=>_addApi(context),icon:const Icon(Icons.add_circle_outline))),
   Padding(padding:const EdgeInsets.fromLTRB(16,0,16,10),child:TextField(onChanged:(v)=>setState(()=>query=v),decoration:InputDecoration(
    hintText:'搜索成员名称或模型 ID',prefixIcon:const Icon(Icons.search),filled:true,fillColor:const Color(0xFFF1F4F8),
    border:OutlineInputBorder(borderRadius:BorderRadius.circular(14),borderSide:BorderSide.none)))),
   Padding(padding:const EdgeInsets.symmetric(horizontal:16),child:Row(children:[
    Expanded(child:_metric('模型成员',c.members.length,Icons.groups_outlined)),
    const SizedBox(width:10),Expanded(child:_metric('API 配置',c.apis.length,Icons.cloud_outlined)),
   ])),
   Padding(padding:const EdgeInsets.fromLTRB(16,12,16,6),child:Row(children:[
    Expanded(child:Text(showDeleted?'已删除成员':'模型成员',style:const TextStyle(fontSize:17,fontWeight:FontWeight.w700))),
    SegmentedButton<bool>(segments:const [ButtonSegment(value:false,label:Text('正常')),ButtonSegment(value:true,label:Text('回收站'))],
     selected:{showDeleted},showSelectedIcon:false,onSelectionChanged:(v)=>setState(()=>showDeleted=v.first)),
   ])),
   Expanded(child:AnimatedSwitcher(duration:const Duration(milliseconds:260),switchInCurve:Curves.easeOutCubic,
    child:visible.isEmpty?Center(key:ValueKey('empty'+showDeleted.toString()),child:Column(mainAxisSize:MainAxisSize.min,children:[
      const Icon(Icons.smart_toy_outlined,size:46,color:Color(0xFF9AA9B8)),const SizedBox(height:10),
      Text(showDeleted?'回收站为空':'还没有模型成员',style:const TextStyle(fontWeight:FontWeight.w600)),
      const Text('添加 API 配置后，即可添加模型成员。',style:TextStyle(color:Colors.black54)),
    ])):ListView.builder(key:ValueKey('list'+showDeleted.toString()),padding:const EdgeInsets.fromLTRB(14,0,14,12),
     itemCount:visible.length,itemBuilder:(context,index){
      final m=visible[index];
      return TweenAnimationBuilder<double>(key:ValueKey(m.id),tween:Tween(begin:0,end:1),
       duration:Duration(milliseconds:220+(index.clamp(0,8)*30)),curve:Curves.easeOutCubic,
       builder:(context,v,child)=>Opacity(opacity:v,child:Transform.translate(offset:Offset(0,10*(1-v)),child:child)),
       child:Card(elevation:0,margin:const EdgeInsets.only(bottom:8),shape:RoundedRectangleBorder(
        borderRadius:BorderRadius.circular(15),side:const BorderSide(color:Color(0xFFE7ECF1))),
        child:ListTile(contentPadding:const EdgeInsets.symmetric(horizontal:13,vertical:4),
         leading:CircleAvatar(backgroundColor:m.enabled&&!showDeleted?const Color(0xFFE5EFF8):const Color(0xFFEDF0F3),
          child:Icon(Icons.smart_toy_outlined,color:m.enabled&&!showDeleted?const Color(0xFF376B98):Colors.grey)),
         title:Text(m.name,style:const TextStyle(fontWeight:FontWeight.w600)),
         subtitle:Text(m.modelId+' · '+_apiName(c,m.apiId),maxLines:2,overflow:TextOverflow.ellipsis),
         trailing:PopupMenuButton<String>(onSelected:(v)async{
          if(v=='rename')await _rename(context,m);
          if(v=='delete'){
           final ok=await showDialog<bool>(context:context,builder:(d)=>AlertDialog(title:const Text('删除模型成员？'),
            content:const Text('成员将移至回收站，历史单聊和消息会保留，可随时恢复。'),
            actions:[TextButton(onPressed:()=>Navigator.pop(d,false),child:const Text('取消')),
             FilledButton(onPressed:()=>Navigator.pop(d,true),child:const Text('删除成员'))]));
           if(ok==true)await c.softDeleteMember(m);
          }
          if(v=='restore')await c.restoreMember(m);
          if(v=='enable')await c.setMemberEnabled(m,true);
          if(v=='disable')await c.setMemberEnabled(m,false);
         },itemBuilder:(_)=>showDeleted?const [PopupMenuItem(value:'restore',child:Text('恢复成员'))]:[
          const PopupMenuItem(value:'rename',child:Text('重命名')),
          if(m.enabled)const PopupMenuItem(value:'disable',child:Text('停用成员')) else const PopupMenuItem(value:'enable',child:Text('启用成员')),
          const PopupMenuItem(value:'delete',child:Text('删除成员')),
         ]),
         onTap:showDeleted?null:()async{if(!m.enabled){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('成员已停用，请先启用')));return;}
          final chat=await c.directChat(m);if(!context.mounted)return;
          await Navigator.push(context,MaterialPageRoute(builder:(_)=>ChatDetailPage(chat:chat)));},
        )),
      );
     })),
   )),
   SafeArea(top:false,child:Padding(padding:const EdgeInsets.fromLTRB(14,7,14,10),child:Row(children:[
    Expanded(child:OutlinedButton.icon(onPressed:()=>_addApi(context),icon:const Icon(Icons.add_link),label:const Text('添加 API 配置'),
     style:OutlinedButton.styleFrom(minimumSize:const Size(0,48),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(13))))),
    const SizedBox(width:9),
    Expanded(child:FilledButton.icon(onPressed:()=>_addMember(context),icon:const Icon(Icons.person_add_alt_1),label:const Text('添加模型成员'),
     style:FilledButton.styleFrom(minimumSize:const Size(0,48),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(13))))),
   ]))),
  ]);
 }
 Widget _metric(String label,int count,IconData icon)=>Container(padding:const EdgeInsets.all(12),
  decoration:BoxDecoration(color:const Color(0xFFF1F5F9),borderRadius:BorderRadius.circular(14)),
  child:Row(children:[Icon(icon,color:const Color(0xFF376B98)),const SizedBox(width:9),
   Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(count.toString(),style:const TextStyle(fontSize:19,fontWeight:FontWeight.w700)),
    Text(label,style:const TextStyle(fontSize:12,color:Colors.black54))])]));\n"""
ms = ms[:start] + head + ms[end:]
ms = ms.replace('set(()=>{','set(() {')
ms = ms.replace('index.clamp(0,8)*30','index.clamp(0,8).toInt()*30')
members.write_text(ms)

# Consistent, smoother route transitions across the app.
main = Path('lib/main.dart')
mainText = main.read_text()
if 'pageTransitionsTheme:' not in mainText:
    mainText = mainText.replace(
        'scaffoldBackgroundColor:const Color(0xFFF3F5F8),',
        """pageTransitionsTheme: const PageTransitionsTheme(builders: {
        TargetPlatform.android: FadeUpwardsPageTransitionsBuilder(),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.linux: FadeUpwardsPageTransitionsBuilder(),
        TargetPlatform.windows: FadeUpwardsPageTransitionsBuilder(),
      }),
      scaffoldBackgroundColor:const Color(0xFFF3F5F8),""")
    main.write_text(mainText)
print('member management and motion enhancements applied')


# Repair line-ending corruption from earlier member-page patch generation.
controller = Path('lib/state/app_controller.dart')
controller_text = controller.read_text()
if controller_text.count(r'\n') > controller_text.count('\n'):
    controller_text = controller_text.replace(r'\n', '\n')
if 'List<ModelMember> deletedMembers=[];' not in controller_text:
    controller_text = controller_text.replace(
        '  List<ModelMember> members=[];\n',
        '  List<ModelMember> members=[];\n  List<ModelMember> deletedMembers=[];\n')
controller.write_text(controller_text)


# Correct generated members list nesting and use a platform-neutral transition builder.
members = Path('lib/screens/members.dart')
member_text = members.read_text()
member_text = member_text.replace("     })),\n   )),", "     }),\n   )),")
members.write_text(member_text)
main = Path('lib/main.dart')
main_text = main.read_text().replace(
    'TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),',
    'TargetPlatform.iOS: FadeUpwardsPageTransitionsBuilder(),')
main.write_text(main_text)
