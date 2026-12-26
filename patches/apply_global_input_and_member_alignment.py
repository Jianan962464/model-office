from pathlib import Path

# Model Office-wide input policy: use ordinary system keyboard layouts.
for p in Path("lib").rglob("*.dart"):
    s = p.read_text()
    original = s
    s = s.replace("TextInputType.visiblePassword", "TextInputType.text")
    s = s.replace("TextInputType.url", "TextInputType.text")
    s = s.replace("obscureText: true", "obscureText: false")
    s = s.replace("enableSuggestions: false", "enableSuggestions: true")
    if s != original:
        p.write_text(s)

# Put all three member sections inside one shared horizontal content frame.
p = Path("lib/screens/members.dart")
s = p.read_text()
old = "Expanded(child:section==0?_memberPanel(c):section==1?_apiPanel(c):_modelPanel(c)),"
new = """Expanded(child:Padding(
    padding:const EdgeInsets.symmetric(horizontal:18),
    child:section==0?_memberPanel(c):section==1?_apiPanel(c):_modelPanel(c))),"""
if old in s:
    s = s.replace(old, new, 1)
elif new not in s:
    raise SystemExit("Shared member-section frame anchor missing")

start = s.index(" Widget _memberPanel(AppController c){")
end = s.index(" Future<void> _addApi(BuildContext context)", start)
panel = s[start:end]
panel = panel.replace("EdgeInsets.fromLTRB(18,", "EdgeInsets.fromLTRB(0,")
panel = panel.replace("EdgeInsets.symmetric(horizontal:18)", "EdgeInsets.symmetric(horizontal:0)")
panel = panel.replace("Expanded(child:_metric('API 配置',c.apis.length,Icons.cloud_outlined))",
                      "Expanded(child:SizedBox(height:76,child:_metric('API 配置',c.apis.length,Icons.cloud_outlined)))")
panel = panel.replace("Expanded(child:_metric('关联成员',c.members.length,Icons.link_rounded))",
                      "Expanded(child:SizedBox(height:76,child:_metric('关联成员',c.members.length,Icons.link_rounded)))")
panel = panel.replace("Expanded(child:_metric('模型总数',c.members.length,Icons.memory))",
                      "Expanded(child:SizedBox(height:76,child:_metric('模型总数',c.members.length,Icons.memory)))")
panel = panel.replace("Expanded(child:_metric('已启用',c.members.where((m)=>m.enabled).length,Icons.check_circle_outline))",
                      "Expanded(child:SizedBox(height:76,child:_metric('已启用',c.members.where((m)=>m.enabled).length,Icons.check_circle_outline)))")
panel = panel.replace("Expanded(child:_metric('已停用',c.members.where((m)=>!m.enabled).length,Icons.pause_circle_outline))",
                      "Expanded(child:SizedBox(height:76,child:_metric('已停用',c.members.where((m)=>!m.enabled).length,Icons.pause_circle_outline)))")
s = s[:start] + panel + s[end:]
p.write_text(s)

# CI guard: no password/URL-specific IME variants or hidden text entry.
forbidden = []
for p in Path("lib").rglob("*.dart"):
    t = p.read_text()
    for token in ("TextInputType.visiblePassword", "TextInputType.url", "obscureText: true"):
        if token in t:
            forbidden.append(str(p) + ": " + token)
if forbidden:
    raise SystemExit("Forbidden keyboard configuration remains:\n" + "\n".join(forbidden))
print("Applied ordinary system keyboard policy and unified member-section frame.")
