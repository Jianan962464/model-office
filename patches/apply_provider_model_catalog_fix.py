from pathlib import Path
p=Path("lib/services/model_api.dart")
s=p.read_text()
start=s.index("  Future<List<String>> fetchModelsWithCredentials(")
end=s.index("  Future<List<String>> fetchModelsForMember(",start)
method=r'''  Future<List<String>> fetchModelsWithCredentials({required String baseUrl,required String key}) async {
    final token=key.trim();
    if(token.isEmpty) throw Exception('API Key 不能为空');
    final response=await _client.get(_uri(baseUrl,'/models'),headers:{
      'Authorization':'Bearer $token','Accept':'application/json',
    }).timeout(const Duration(seconds:20));
    if(response.statusCode<200||response.statusCode>=300) {
      throw Exception('模型目录请求失败（'+response.statusCode.toString()+'）：'+response.body);
    }
    final decoded=jsonDecode(response.body);
    if(decoded is! Map||decoded['data'] is! List) {
      throw Exception('模型目录响应格式不正确');
    }
    final entries=(decoded['data'] as List).whereType<Map>().toList();
    final unique=<String,Map>{};
    for(final entry in entries) {
      final id=entry['id']?.toString()??'';
      if(id.isNotEmpty) unique[id]=entry;
    }
    if(unique.isEmpty) return <String>[];
    // Use only authenticated /models results. OpenAI-compatible gateways do
    // not consistently implement GET /models/{id}; treating its 404 as a
    // permission denial incorrectly hides valid models on many providers.
    // Free status is inferred only from explicit zero pricing metadata, never
    // from a model name containing the word "free".
    bool explicitlyFree(Map entry) {
      final pricing=entry['pricing'];
      if(pricing is! Map) return false;
      double? amount(Object? value) {
        if(value is num) return value.toDouble();
        if(value is String) return double.tryParse(value);
        return null;
      }
      final prompt=amount(pricing['prompt']);
      final completion=amount(pricing['completion']);
      return prompt==0 && completion==0;
    }
    final ids=unique.keys.toList();
    ids.sort((a,b) {
      final af=explicitlyFree(unique[a]!);
      final bf=explicitlyFree(unique[b]!);
      if(af!=bf) return af?-1:1;
      return a.compareTo(b);
    });
    return ids;
  }
'''
s=s[:start]+method+s[end:]
p.write_text(s)
print("Use authenticated model catalogue; recognize free only from explicit zero pricing metadata.")
