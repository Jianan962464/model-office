from pathlib import Path

p = Path('lib/models/entities.dart')
s = p.read_text()
s = s.replace(
"""    this.enabled = true, this.deleted = false, this.createdAt = 0});""",
"""    this.enabled = true, this.deleted = false, this.createdAt = 0,
    this.useOwnCredentials = false, this.baseUrlOverride});""")
s = s.replace("""  final bool enabled, deleted;
  factory ModelMember.fromMap""",
"""  final bool enabled, deleted, useOwnCredentials;
  final String? baseUrlOverride;
  factory ModelMember.fromMap""")
s = s.replace(
"""    deleted:(m['deleted'] as int)==1, createdAt:(m['created_at'] as int?)??0);""",
"""    deleted:(m['deleted'] as int)==1, createdAt:(m['created_at'] as int?)??0,
    useOwnCredentials:((m['use_own_credentials'] as int?)??0)==1,
    baseUrlOverride:m['base_url_override'] as String?);""")
s = s.replace(
"""    'deleted':deleted?1:0,'created_at':createdAt};""",
"""    'deleted':deleted?1:0,'created_at':createdAt,
    'use_own_credentials':useOwnCredentials?1:0,'base_url_override':baseUrlOverride};""")
p.write_text(s)

p = Path('lib/data/app_database.dart')
s = p.read_text()
s = s.replace("openDatabase(path, version: 1, onCreate:",
"""openDatabase(path, version: 2, onUpgrade: (d, oldVersion, newVersion) async {
      if (oldVersion < 2) {
        await d.execute('ALTER TABLE members ADD COLUMN use_own_credentials INTEGER NOT NULL DEFAULT 0');
        await d.execute('ALTER TABLE members ADD COLUMN base_url_override TEXT');
      }
    }, onCreate:""")
s = s.replace("deleted INTEGER NOT NULL,created_at INTEGER NOT NULL)",
"deleted INTEGER NOT NULL,created_at INTEGER NOT NULL,use_own_credentials INTEGER NOT NULL DEFAULT 0,base_url_override TEXT)")
p.write_text(s)

p = Path('lib/services/model_api.dart')
s = p.read_text()
anchor = "  Future<void> deleteKey(String apiId)=>storage.delete(key:'api_key_$apiId');"
addition = """
  Future<void> saveMemberKey(String memberId,String key)=>storage.write(key:'member_api_key_$memberId',value:key);
  Future<String?> readMemberKey(String memberId)=>storage.read(key:'member_api_key_$memberId');
  Future<void> deleteMemberKey(String memberId)=>storage.delete(key:'member_api_key_$memberId');

  Future<String> _effectiveKey(ApiProfile api,ModelMember member,{String? keyOverride}) async {
    if (member.useOwnCredentials) {
      final own=(keyOverride??await readMemberKey(member.id))?.trim()??'';
      if (own.isEmpty) throw Exception('该成员启用了独立 API Key，但尚未配置密钥');
      return own;
    }
    final shared=(await readKey(api.id))?.trim()??'';
    if (shared.isEmpty) throw Exception('关联 API 配置尚未配置密钥');
    return shared;
  }

  String _effectiveBaseUrl(ApiProfile api,ModelMember member) {
    final own=member.baseUrlOverride?.trim()??'';
    return own.isEmpty?api.baseUrl:own;
  }

  Future<String> testMemberConnection(ApiProfile api,ModelMember member,{String? keyOverride}) async {
    final key=await _effectiveKey(api,member,keyOverride:keyOverride);
    final uri=_uri(_effectiveBaseUrl(api,member),'/chat/completions');
    final response=await _client.post(uri,
      headers:{'Authorization':'Bearer $key','Content-Type':'application/json'},
      body:jsonEncode({'model':member.modelId,'messages':[{'role':'user','content':'Reply with OK'}],'max_tokens':8}))
      .timeout(const Duration(seconds:30));
    if(response.statusCode<200||response.statusCode>=300) {
      throw Exception('成员模型调用测试失败（\${response.statusCode}）：\${response.body}');
    }
    return '实际调用成功：\${member.modelId}';
  }
"""
if 'Future<void> saveMemberKey' not in s:
    if anchor not in s: raise SystemExit('ModelApi secure-key anchor missing')
    s=s.replace(anchor,anchor+addition)
s=s.replace("""final key=await readKey(api.id);
    if(key==null || key.isEmpty) throw Exception('API Key 未配置');
    final request=http.Request('POST',_uri(api.baseUrl,'/chat/completions'));""",
"""final key=await _effectiveKey(api,member);
    final request=http.Request('POST',_uri(_effectiveBaseUrl(api,member),'/chat/completions'));""")
p.write_text(s)

p = Path('lib/state/app_controller.dart')
s = p.read_text()
old = """  Future<ModelMember> addMember({required String apiId,required String name,required String modelId}) async {
    final m=ModelMember(id:id(),apiId:apiId,name:name,modelId:modelId,createdAt:DateTime.now().millisecondsSinceEpoch);
    await db.put('members',m.toMap()); await _ensureDirectChat(m); await refresh(); return m;
  }"""
new = """  Future<ModelMember> addMember({required String apiId,required String name,required String modelId,
    bool useOwnCredentials=false,String? memberApiKey,String? baseUrlOverride}) async {
    final m=ModelMember(id:id(),apiId:apiId,name:name,modelId:modelId,
      useOwnCredentials:useOwnCredentials,baseUrlOverride:baseUrlOverride,
      createdAt:DateTime.now().millisecondsSinceEpoch);
    await db.put('members',m.toMap());
    if(useOwnCredentials && (memberApiKey??'').trim().isNotEmpty) {
      await api.saveMemberKey(m.id,memberApiKey!.trim());
    }
    await _ensureDirectChat(m); await refresh(); return m;
  }

  Future<String> testMemberCredentials(ApiProfile profile,String name,String modelId,
      {required bool useOwnCredentials,String? memberApiKey,String? baseUrlOverride}) async {
    final pending=ModelMember(id:'pending-test',apiId:profile.id,name:name,modelId:modelId,
      useOwnCredentials:useOwnCredentials,baseUrlOverride:baseUrlOverride);
    return api.testMemberConnection(profile,pending,keyOverride:memberApiKey);
  }"""
if old in s:
    s=s.replace(old,new)
elif 'bool useOwnCredentials=false,String? memberApiKey' not in s:
    raise SystemExit('AppController addMember anchor missing')
s=s.replace("deleted:m.deleted,createdAt:m.createdAt);",
            "deleted:m.deleted,createdAt:m.createdAt,useOwnCredentials:m.useOwnCredentials,baseUrlOverride:m.baseUrlOverride);")
p.write_text(s)
print('Shared API credential inheritance and secure member override core applied.')
