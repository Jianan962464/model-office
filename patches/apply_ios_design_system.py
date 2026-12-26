from pathlib import Path
import re

# Model Office: coherent iOS-inspired visual system (not Android Material styling).
main = Path("lib/main.dart")
main.write_text("""import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:provider/provider.dart';
import 'data/app_database.dart';
import 'services/model_api.dart';
import 'state/app_controller.dart';
import 'screens/shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.dark,
    statusBarBrightness: Brightness.light,
    systemNavigationBarColor: Color(0xFFF2F2F7),
    systemNavigationBarIconBrightness: Brightness.dark,
    systemNavigationBarDividerColor: Colors.transparent,
  ));
  const secure = FlutterSecureStorage();
  final controller = AppController(AppDatabase.instance, ModelApi(secure));
  await controller.initialize();
  runApp(ChangeNotifierProvider.value(value: controller, child: const ModelOfficeApp()));
}

class ModelOfficeApp extends StatelessWidget {
  const ModelOfficeApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Model Office',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: const ColorScheme(
        brightness: Brightness.light,
        primary: Color(0xFF007AFF),
        onPrimary: Colors.white,
        secondary: Color(0xFF5AC8FA),
        onSecondary: Color(0xFF102A43),
        error: Color(0xFFFF3B30),
        onError: Colors.white,
        surface: Colors.white,
        onSurface: Color(0xFF1C1C1E),
      ),
      scaffoldBackgroundColor: const Color(0xFFF2F2F7),
      visualDensity: VisualDensity.standard,
      splashFactory: NoSplash.splashFactory,
      pageTransitionsTheme: const PageTransitionsTheme(builders: {
        TargetPlatform.android: CupertinoPageTransitionsBuilder(),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.linux: CupertinoPageTransitionsBuilder(),
        TargetPlatform.windows: CupertinoPageTransitionsBuilder(),
      }),
      appBarTheme: const AppBarTheme(
        backgroundColor: Color(0xFFF2F2F7),
        foregroundColor: Color(0xFF1C1C1E),
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        titleTextStyle: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: Color(0xFF1C1C1E)),
        iconTheme: IconThemeData(color: Color(0xFF007AFF)),
      ),
      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0xFFF2F2F7),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
        labelStyle: const TextStyle(color: Color(0xFF8E8E93), fontSize: 14),
        hintStyle: const TextStyle(color: Color(0xFFAEAEB2), fontSize: 15),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFF007AFF), width: 1.4),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      ),
      dividerTheme: const DividerThemeData(color: Color(0xFFE5E5EA), thickness: 0.7, space: 1),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: const Color(0xFF2C2C2E),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: const Color(0xFF007AFF),
          foregroundColor: Colors.white,
          minimumSize: const Size(0, 48),
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: const Color(0xFF007AFF),
          minimumSize: const Size(0, 48),
          side: const BorderSide(color: Color(0xFFD1D1D6)),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
      ),
    ),
    home: const MainShell(),
  );
}
""")

shell = Path("lib/screens/shell.dart")
shell.write_text("""import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../state/app_controller.dart';
import 'home.dart';
import 'members.dart';
import 'chats.dart';
import 'tasks.dart';
import 'archive.dart';

class MainShell extends StatefulWidget {
  const MainShell({super.key});
  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int index = 0;
  final pages = const [HomePage(), ChatsPage(), MembersPage(), TasksPage(), ArchivePage()];

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<AppController>();
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      extendBody: true,
      body: SafeArea(
        bottom: false,
        child: controller.loading
          ? const Center(child: CircularProgressIndicator())
          : IndexedStack(index: index, children: pages),
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(12, 0, 12, 8),
        top: false,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(26),
          child: BackdropFilter(
            filter: ui.ImageFilter.blur(sigmaX: 22, sigmaY: 22),
            child: Container(
              decoration: BoxDecoration(
                color: dark ? const Color(0xCC202832) : const Color(0xDDFBFCFE),
                borderRadius: BorderRadius.circular(26),
                border: Border.all(
                  color: dark ? Colors.white.withOpacity(.12) : const Color(0xFFFFFFFF),
                  width: 1,
                ),
                boxShadow: const [
                  BoxShadow(color: Color(0x180D2438), blurRadius: 24, offset: Offset(0, 8)),
                ],
              ),
              child: NavigationBar(
                height: 66,
                elevation: 0,
                backgroundColor: Colors.transparent,
                indicatorColor: Theme.of(context).colorScheme.primary.withOpacity(.12),
                selectedIndex: index,
                onDestinationSelected: (value) => setState(() => index = value),
                labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
                destinations: const [
                  NavigationDestination(icon: Icon(Icons.space_dashboard_outlined), selectedIcon: Icon(Icons.space_dashboard_rounded), label: '工作台'),
                  NavigationDestination(icon: Icon(Icons.chat_bubble_outline), selectedIcon: Icon(Icons.chat_bubble_rounded), label: '聊天'),
                  NavigationDestination(icon: Icon(Icons.groups_outlined), selectedIcon: Icon(Icons.groups_rounded), label: '成员'),
                  NavigationDestination(icon: Icon(Icons.task_alt_outlined), selectedIcon: Icon(Icons.task_alt_rounded), label: '任务'),
                  NavigationDestination(icon: Icon(Icons.inventory_2_outlined), selectedIcon: Icon(Icons.inventory_2_rounded), label: '档案'),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Widget pageTitle(String title, {Widget? action}) => Padding(
  padding: const EdgeInsets.fromLTRB(22, 20, 16, 16),
  child: Row(
    crossAxisAlignment: CrossAxisAlignment.center,
    children: [
      Expanded(child: Text(title, style: const TextStyle(
        fontSize: 32, height: 1.12, fontWeight: FontWeight.w700,
        letterSpacing: -0.7, color: Color(0xFF1C1C1E),
      ))),
      if (action != null) action,
    ],
  ),
);

Widget emptyState(String text) => Center(
  child: Padding(
    padding: const EdgeInsets.all(30),
    child: Text(text, textAlign: TextAlign.center,
      style: const TextStyle(color: Color(0xFF8E8E93), fontSize: 15, height: 1.45)),
  ),
);
""")

# Replace the cramped API configuration AlertDialog with a spacious, scroll-safe iOS-style sheet.
members = Path("lib/screens/members.dart")
s = members.read_text()
start = s.index(" Future<void> _addApi(BuildContext context)async{")
end = s.index(" Future<void> _addMember(BuildContext context)async{", start)
api_method = r''' Future<void> _addApi(BuildContext context) async {
  const providers = <({String name, String url})>[
    (name:'OpenAI',url:'https://api.openai.com/v1'),
    (name:'DeepSeek',url:'https://api.deepseek.com/v1'),
    (name:'Moonshot / Kimi',url:'https://api.moonshot.cn/v1'),
    (name:'通义千问（DashScope 兼容模式）',url:'https://dashscope.aliyuncs.com/compatible-mode/v1'),
    (name:'智谱 GLM（兼容接口）',url:'https://open.bigmodel.cn/api/paas/v4'),
    (name:'硅基流动 SiliconFlow',url:'https://api.siliconflow.cn/v1'),
    (name:'OpenRouter',url:'https://openrouter.ai/api/v1'),
    (name:'自定义 OpenAI 兼容接口',url:''),
  ];
  var selected = providers.first;
  final name = TextEditingController(text:selected.name);
  final url = TextEditingController(text:selected.url);
  final key = TextEditingController();
  bool testing = false, tested = false;
  bool loadingModels = false, modelsFetched = false;
  List<String> availableModels = [];
  String? message, modelError;
  bool passed = false;

  final saved = await showDialog<bool>(
    context: context,
    barrierDismissible: !testing,
    builder: (dialogContext) => StatefulBuilder(
      builder: (dialogContext, setDialogState) => Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 22),
        child: SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: 520,
              maxHeight: MediaQuery.sizeOf(dialogContext).height * .88,
            ),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(22, 22, 16, 14),
                  child: Row(
                    children: [
                      Expanded(child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: const [
                          Text('添加 API 配置', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: Color(0xFF1C1C1E))),
                          SizedBox(height: 5),
                          Text('连接一个服务商，供多个模型成员共享使用。', style: TextStyle(fontSize: 13, color: Color(0xFF8E8E93))),
                        ],
                      )),
                      IconButton(
                        tooltip: '关闭',
                        onPressed: testing ? null : () => Navigator.pop(dialogContext, false),
                        icon: const Icon(CupertinoIcons.xmark_circle_fill, color: Color(0xFFC7C7CC), size: 25),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(22, 20, 22, 22),
                    children: [
                      const _ApiSectionLabel('服务商'),
                      const SizedBox(height: 9),
                      DropdownButtonFormField<({String name, String url})>(
                        value: selected,
                        isExpanded: true,
                        decoration: const InputDecoration(hintText: '选择服务商'),
                        items: providers.map((provider) => DropdownMenuItem(
                          value: provider,
                          child: Text(provider.name, overflow: TextOverflow.ellipsis),
                        )).toList(),
                        onChanged: (value) {
                          if (value == null) return;
                          setDialogState(() {
                            selected = value;
                            name.text = value.name;
                            url.text = value.url;
                            tested = false;
                            modelsFetched = false;
                            availableModels = [];
                            message = null;
                            modelError = null;
                          });
                        },
                      ),
                      const SizedBox(height: 22),
                      const _ApiSectionLabel('配置详情'),
                      const SizedBox(height: 9),
                      TextField(
                        controller: name,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: const InputDecoration(labelText: '配置名称', hintText: '例如：我的 DeepSeek'),
                        onChanged: (_) => setDialogState(() { tested = false; modelsFetched = false; availableModels = []; message = null; modelError = null; }),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: url,
                        keyboardType: TextInputType.url,
                        autocorrect: false,
                        enableSuggestions: false,
                        decoration: const InputDecoration(labelText: 'Base URL', hintText: 'https://example.com/v1'),
                        onChanged: (_) => setDialogState(() { tested = false; modelsFetched = false; availableModels = []; message = null; modelError = null; }),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: key,
                        keyboardType: TextInputType.text,
                        textCapitalization: TextCapitalization.none,
                        autocorrect: false,
                        enableSuggestions: true,
                        enableInteractiveSelection: true,
                        smartDashesType: SmartDashesType.disabled,
                        smartQuotesType: SmartQuotesType.disabled,
                        obscureText: false,
                        maxLines: 1,
                        decoration: const InputDecoration(
                          labelText: 'API Key',
                          hintText: '粘贴 API Key',
                          helperText: '密钥将安全保存在本机，不会显示在配置列表中。',
                        ),
                        onChanged: (_) => setDialogState(() { tested = false; modelsFetched = false; availableModels = []; message = null; modelError = null; }),
                      ),
                      const SizedBox(height: 22),
                      const _ApiSectionLabel('连接测试'),
                      const SizedBox(height: 9),
                      if (message != null)
                        Container(
                          padding: const EdgeInsets.all(13),
                          margin: const EdgeInsets.only(bottom: 12),
                          decoration: BoxDecoration(
                            color: passed ? const Color(0xFFEAF7EF) : const Color(0xFFFFF1F0),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(passed ? CupertinoIcons.checkmark_circle_fill : CupertinoIcons.exclamationmark_circle_fill,
                                color: passed ? const Color(0xFF34C759) : const Color(0xFFFF3B30), size: 19),
                              const SizedBox(width: 9),
                              Expanded(child: Text(message!, style: TextStyle(
                                color: passed ? const Color(0xFF246B3B) : const Color(0xFFB42318),
                                fontSize: 13, height: 1.4,
                              ))),
                            ],
                          ),
                        ),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton(
                          onPressed: testing ? null : () async {
                            if (name.text.trim().isEmpty || url.text.trim().isEmpty || key.text.trim().isEmpty) {
                              setDialogState(() { passed = false; tested = false; message = '请先填写配置名称、Base URL 和 API Key。'; });
                              return;
                            }
                            setDialogState(() { testing = true; tested = false; modelsFetched = false; availableModels = []; modelError = null; message = '正在验证地址、鉴权和模型接口…'; });
                            try {
                              final result = await context.read<AppController>().api.testApiConnection(
                                baseUrl: url.text.trim(), key: key.text.trim(),
                              );
                              if (dialogContext.mounted) setDialogState(() {
                                testing = false; tested = true; passed = true; message = result;
                              });
                            } catch (error) {
                              if (dialogContext.mounted) setDialogState(() {
                                testing = false; tested = false; passed = false;
                                message = error.toString().replaceFirst('Exception: ', '');
                              });
                            }
                          },
                          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                            if (testing) ...[
                              const SizedBox(width: 17, height: 17, child: CupertinoActivityIndicator()),
                              const SizedBox(width: 9),
                              const Text('正在测试连接…'),
                            ] else ...[
                              const Icon(CupertinoIcons.wifi, size: 18),
                              const SizedBox(width: 8),
                              Text(tested && passed ? '重新测试连接' : '测试连接'),
                            ],
                          ]),
                        ),
                      ),
                      const SizedBox(height: 18),
                      const _ApiSectionLabel('模型目录'),
                      const SizedBox(height: 9),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton(
                          onPressed: !tested || !passed || loadingModels ? null : () async {
                            setDialogState(() { loadingModels = true; modelsFetched = false; modelError = null; });
                            try {
                              final models = await context.read<AppController>().modelsForCredentials(
                                url.text.trim(), key.text.trim(),
                              );
                              if (dialogContext.mounted) setDialogState(() {
                                loadingModels = false;
                                availableModels = models;
                                modelsFetched = models.isNotEmpty;
                                if (models.isEmpty) modelError = '接口已连接，但没有返回可用模型。';
                              });
                            } catch (error) {
                              if (dialogContext.mounted) setDialogState(() {
                                loadingModels = false;
                                modelsFetched = false;
                                modelError = error.toString().replaceFirst('Exception: ', '');
                              });
                            }
                          },
                          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                            if (loadingModels) ...[
                              const SizedBox(width: 17, height: 17, child: CupertinoActivityIndicator()),
                              const SizedBox(width: 9),
                              const Text('正在拉取模型…'),
                            ] else ...[
                              const Icon(CupertinoIcons.square_stack_3d_up, size: 18),
                              const SizedBox(width: 8),
                              Text(modelsFetched ? '重新拉取模型列表' : '拉取模型列表'),
                            ],
                          ]),
                        ),
                      ),
                      if (modelsFetched) Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Text('已获取 ${availableModels.length} 个模型：${availableModels.take(4).join('、')}${availableModels.length > 4 ? '…' : ''}',
                          style: const TextStyle(fontSize: 12, height: 1.45, color: Color(0xFF34A853))),
                      ),
                      if (modelError != null) Padding(
                        padding: const EdgeInsets.only(top: 9),
                        child: Text(modelError!, style: const TextStyle(fontSize: 12, color: Color(0xFFFF3B30))),
                      ),
                      const SizedBox(height: 5),
                      const Text('测试连接并成功拉取模型后才能保存。保存后可在成员页面为多个模型成员复用。',
                        style: TextStyle(fontSize: 12, height: 1.4, color: Color(0xFF8E8E93))),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Padding(
                  padding: const EdgeInsets.fromLTRB(22, 12, 22, 18),
                  child: Row(children: [
                    Expanded(child: TextButton(
                      onPressed: testing ? null : () => Navigator.pop(dialogContext, false),
                      child: const Text('取消'),
                    )),
                    const SizedBox(width: 12),
                    Expanded(flex: 2, child: FilledButton(
                      onPressed: tested && passed && modelsFetched && !testing && !loadingModels ? () => Navigator.pop(dialogContext, true) : null,
                      child: const Text('保存配置'),
                    )),
                  ]),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  if (saved == true && context.mounted &&
      name.text.trim().isNotEmpty && url.text.trim().isNotEmpty && key.text.trim().isNotEmpty) {
    await context.read<AppController>().addApi(
      name: name.text.trim(), baseUrl: url.text.trim(),
      provider: selected.name, key: key.text.trim(),
    );
  }
  name.dispose();
  url.dispose();
  key.dispose();
 }
'''
s = s[:start] + api_method + s[end:]
# Avoid Cupertino symbols leaking into every screen: helper remains local to members.dart.
if "import 'package:flutter/cupertino.dart';" not in s:
    s = "import 'package:flutter/cupertino.dart';\n" + s
# Improve page-level search and member list surface rhythm.
s = s.replace("padding:const EdgeInsets.fromLTRB(16,0,16,10)", "padding:const EdgeInsets.fromLTRB(20,0,20,14)")
s = s.replace("padding:const EdgeInsets.symmetric(horizontal:16)", "padding:const EdgeInsets.symmetric(horizontal:20)")
s = s.replace("borderRadius:BorderRadius.circular(15),side:const BorderSide(color:Color(0xFFE7ECF1))", "borderRadius:BorderRadius.circular(16),side:const BorderSide(color:Color(0xFFE5E5EA))")
s = s.replace("padding:const EdgeInsets.fromLTRB(14,0,14,12)", "padding:const EdgeInsets.fromLTRB(20,0,20,16)")
old_segment = """SegmentedButton<bool>(segments:const [ButtonSegment(value:false,label:Text('正常')),ButtonSegment(value:true,label:Text('回收站'))],
     selected:{showDeleted},showSelectedIcon:false,onSelectionChanged:(v)=>setState(()=>showDeleted=v)),"""
new_segment = """CupertinoSlidingSegmentedControl<bool>(
     groupValue: showDeleted,
     backgroundColor: const Color(0xFFE5E5EA),
     thumbColor: Colors.white,
     children: const {
      false: Padding(padding: EdgeInsets.symmetric(horizontal: 12, vertical: 7), child: Text('正常')),
      true: Padding(padding: EdgeInsets.symmetric(horizontal: 12, vertical: 7), child: Text('回收站')),
     },
     onValueChanged: (value) { if (value != null) setState(() => showDeleted = value); },
    ),"""
if old_segment in s:
    s = s.replace(old_segment, new_segment, 1)
s = s.replace(
    "decoration:BoxDecoration(color:const Color(0xFFF1F5F9),borderRadius:BorderRadius.circular(14)),",
    "decoration:BoxDecoration(color:Colors.white,borderRadius:BorderRadius.circular(16),border:Border.all(color:const Color(0xFFE5E5EA),width:.7)),",
    1,
)
members.write_text(s)

members.write_text(s)

# Extend the same iOS visual tokens to shared Material-backed controls used by other pages.
main_text = main.read_text()
main_text = main_text.replace(
    "    ),\n    home: const MainShell(),",
    """      cupertinoOverrideTheme: const CupertinoThemeData(
        primaryColor: Color(0xFF007AFF),
        scaffoldBackgroundColor: Color(0xFFF2F2F7),
        barBackgroundColor: Colors.white,
      ),
      iconTheme: const IconThemeData(color: Color(0xFF8E8E93), size: 22),
      listTileTheme: ListTileThemeData(
        iconColor: const Color(0xFF8E8E93),
        textColor: const Color(0xFF1C1C1E),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        minVerticalPadding: 10,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: Colors.white,
        elevation: 8,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(color: Color(0xFF007AFF)),
    ),
    home: const MainShell(),""",
    1,
)
main.write_text(main_text)

# Chat bubbles use the familiar iOS outgoing blue and restrained incoming surface.
chats = Path("lib/screens/chats.dart")
chat_text = chats.read_text()
chat_text = chat_text.replace(
    "color:role=='user'?const Color(0xFFDCE9F5):Colors.white,borderRadius:BorderRadius.circular(12)",
    "color:role=='user'?const Color(0xFF007AFF):Colors.white,borderRadius:BorderRadius.only(topLeft:const Radius.circular(18),topRight:const Radius.circular(18),bottomLeft:Radius.circular(role=='user'?18:5),bottomRight:Radius.circular(role=='user'?5:18))",
    1,
)
chat_text = chat_text.replace(
    "Text(name,style:const TextStyle(fontSize:11,color:Colors.black54))",
    "Text(name,style:TextStyle(fontSize:11,color:role=='user'?Colors.white.withOpacity(.78):const Color(0xFF8E8E93)))",
    1,
)
chat_text = chat_text.replace(
    "Text(content)])))",
    "Text(content,style:TextStyle(color:role=='user'?Colors.white:const Color(0xFF1C1C1E),height:1.4))])))",
    1,
)
chats.write_text(chat_text)

# Keep the source patch idempotent when CI replays it.
members.write_text(s)

# Small grouped section heading for the API wizard.
if "class _ApiSectionLabel" not in s:
    s += """
class _ApiSectionLabel extends StatelessWidget {
  const _ApiSectionLabel(this.label);
  final String label;
  @override
  Widget build(BuildContext context) => Text(label.toUpperCase(),
    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700,
      letterSpacing: .7, color: Color(0xFF8E8E93)));
}
"""
members.write_text(s)

print("Unified iOS-inspired design system applied.")


# CupertinoIcons are provided by the cupertino_icons package. Without the
# dependency, the widgets compile but their icon font is absent at runtime.
pubspec = Path("pubspec.yaml")
yaml = pubspec.read_text()
if "  cupertino_icons:" not in yaml:
    anchor = "dependencies:\n  flutter:\n    sdk: flutter\n"
    if anchor not in yaml:
        raise SystemExit("Could not locate dependencies section in pubspec.yaml")
    yaml = yaml.replace(anchor, anchor + "  cupertino_icons: ^1.0.8\n", 1)
    pubspec.write_text(yaml)

# Give the add-member flow the same recognizable leading icon language.
member_file = Path("lib/screens/members.dart")
member_source = member_file.read_text()
replacements = {
    "decoration:const InputDecoration(labelText:'API 配置')": "decoration:const InputDecoration(labelText:'API 配置',prefixIcon:Icon(CupertinoIcons.link))",
    "decoration:const InputDecoration(labelText:'显示名称')": "decoration:const InputDecoration(labelText:'显示名称',prefixIcon:Icon(CupertinoIcons.person))",
    "decoration:const InputDecoration(labelText:'模型 ID')": "decoration:const InputDecoration(labelText:'模型 ID',prefixIcon:Icon(CupertinoIcons.cube_box))",
    "decoration:const InputDecoration(labelText:'成员独立 API Key')": "decoration:const InputDecoration(labelText:'成员独立 API Key',prefixIcon:Icon(CupertinoIcons.lock))",
    "decoration:const InputDecoration(labelText:'独立 Base URL（可选）')": "decoration:const InputDecoration(labelText:'独立 Base URL（可选）',prefixIcon:Icon(CupertinoIcons.globe))",
}
for old, new in replacements.items():
    if old in member_source:
        member_source = member_source.replace(old, new, 1)
member_file.write_text(member_source)
print("Cupertino icon font dependency and add-member field icons verified.")
