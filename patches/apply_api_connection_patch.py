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
