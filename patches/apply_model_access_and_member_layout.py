from pathlib import Path
import re

p = Path("lib/services/model_api.dart")
s = p.read_text()
start = s.index("  Future<List<String>> fetchModelsWithCredentials(")
end = s.index("  Future<List<String>> fetchModelsForMember(", start)
new = """  Future<List<String>> fetchModelsWithCredentials({required String baseUrl,required String key}) async {
    final token = key.trim();
    if (token.isEmpty) throw Exception('API Key 不能为空');
    final headers = {'Authorization':'Bearer $token','Accept':'application/json'};
    final response = await _client.get(_uri(baseUrl,'/models'),headers:headers)
        .timeout(const Duration(seconds:20));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception('模型目录请求失败（${response.statusCode}）：${response.body}');
    }
    final decoded = jsonDecode(response.body);
    if (decoded is! Map || decoded['data'] is! List) {
      throw Exception('模型目录响应格式不正确');
    }
    final entries = (decoded['data'] as List).whereType<Map>().toList();
    final ids = entries.map((e) => e['id']?.toString() ?? '')
        .where((id) => id.isNotEmpty).toSet().toList();
    // A number of OpenAI-compatible gateways return a public catalogue from
    // /models. Verify each entry with the authenticated, non-billable model
    // detail endpoint before exposing it as usable by this API key.
    final allowed = <String>[];
    final rejected = <String>[];
    for (final id in ids) {
      try {
        final check = await _client.get(
          _uri(baseUrl, '/models/${Uri.encodeComponent(id)}'),
          headers: headers,
        ).timeout(const Duration(seconds:12));
        if (check.statusCode >= 200 && check.statusCode < 300) {
          allowed.add(id);
        } else if (check.statusCode == 401 || check.statusCode == 403 ||
                   check.statusCode == 404) {
          rejected.add(id);
        } else {
          // Do not claim an unverified model is available.
          rejected.add(id);
        }
      } catch (_) {
        rejected.add(id);
      }
    }
    if (allowed.isEmpty && ids.isNotEmpty) {
      throw Exception('服务商返回了${ids.length} 个目录模型，但无法通过当前 API Key 的模型权限核验。为避免展示无权限模型，请检查服务商接口是否支持 GET /models/{model}。');
    }
    // Free-tier model IDs (for example OpenRouter's :free variants) appear
    // first, so the user can select them without being forced onto paid models.
    allowed.sort((a,b) {
      bool free(String id) => id.toLowerCase().contains('free');
      if (free(a) != free(b)) return free(a) ? -1 : 1;
      return a.compareTo(b);
    });
    return allowed;
  }
"""
s = s[:start] + new + s[end:]
p.write_text(s)

# Make the member metrics use identical flex and align their internal content.
p = Path("lib/screens/members.dart")
s = p.read_text()
s = s.replace(
    "Expanded(child:_metric('模型成员',c.members.length,Icons.groups_outlined)),",
    "Expanded(flex:1,child:SizedBox(height:76,child:_metric('模型成员',c.members.length,Icons.groups_outlined))),"
)
s = s.replace(
    "Expanded(child:_metric('API 配置',c.apis.length,Icons.cloud_outlined)),",
    "Expanded(flex:1,child:SizedBox(height:76,child:_metric('API 配置',c.apis.length,Icons.cloud_outlined))),"
)
s = s.replace(
    "Widget _metric(String label,int count,IconData icon)=>Container(padding:const EdgeInsets.all(12),",
    "Widget _metric(String label,int count,IconData icon)=>SizedBox.expand(child:Container(padding:const EdgeInsets.symmetric(horizontal:14,vertical:12),"
)
# Close SizedBox.expand around the metric container without changing its child tree.
needle = "Text(label,style:const TextStyle(fontSize:12,color:Colors.black54))])]));"
if needle in s:
    s = s.replace(needle, "Text(label,style:const TextStyle(fontSize:12,color:Colors.black54))])])));", 1)
p.write_text(s)
print("Model permission verification and member metric sizing applied.")

# Rebuild trigger: execute refinements after the unified design-system patch.
