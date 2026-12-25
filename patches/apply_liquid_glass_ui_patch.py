from pathlib import Path

# Apply a restrained Android implementation of the Apple Liquid Glass visual language:
# translucent navigation chrome, blur, floating surface, and coherent page transitions.
p = Path('lib/screens/shell.dart')
s = p.read_text()
if "import 'dart:ui' as ui;" not in s:
    s = "import 'dart:ui' as ui;\n" + s

old = """    return Scaffold(body:SafeArea(top:false,bottom:false,child:Padding(padding:EdgeInsets.only(top:MediaQuery.paddingOf(context).top),child:c.loading?const Center(child:CircularProgressIndicator()):IndexedStack(index:index,children:pages))),
      bottomNavigationBar:NavigationBar(selectedIndex:index,onDestinationSelected:(v)=>setState(()=>index=v),backgroundColor:Colors.white,
        destinations:const [
          NavigationDestination(icon:Icon(Icons.space_dashboard_outlined),label:'工作台'),
          NavigationDestination(icon:Icon(Icons.chat_bubble_outline),label:'聊天'),
          NavigationDestination(icon:Icon(Icons.groups_outlined),label:'成员'),
          NavigationDestination(icon:Icon(Icons.task_alt_outlined),label:'任务'),
          NavigationDestination(icon:Icon(Icons.inventory_2_outlined),label:'档案'),
        ]));"""
new = """    return Scaffold(
      extendBody: true,
      body: SafeArea(top:false,bottom:false,
        child: Padding(
          padding: EdgeInsets.only(top:MediaQuery.paddingOf(context).top),
          child: c.loading
            ? const Center(child:CircularProgressIndicator())
            : AnimatedSwitcher(
                duration: const Duration(milliseconds:280),
                reverseDuration: const Duration(milliseconds:200),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                transitionBuilder: (child, animation) => FadeTransition(
                  opacity: animation,
                  child: SlideTransition(
                    position: Tween<Offset>(begin: const Offset(0, .018), end: Offset.zero)
                      .animate(animation),
                    child: child,
                  ),
                ),
                child: KeyedSubtree(key: ValueKey(index), child: pages[index]),
              ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(12,0,12,8),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(26),
          child: BackdropFilter(
            filter: ui.ImageFilter.blur(sigmaX:22,sigmaY:22),
            child: Container(
              decoration: BoxDecoration(
                color: Theme.of(context).brightness==Brightness.dark
                  ? const Color(0xCC202832) : const Color(0xDDFBFCFE),
                borderRadius: BorderRadius.circular(26),
                border: Border.all(
                  color: Theme.of(context).brightness==Brightness.dark
                    ? Colors.white.withOpacity(.12) : const Color(0xFFFFFFFF),
                  width: 1,
                ),
                boxShadow: const [BoxShadow(color: Color(0x180D2438),blurRadius:24,offset:Offset(0,8))],
              ),
              child: NavigationBar(
                height:66,
                elevation:0,
                backgroundColor:Colors.transparent,
                indicatorColor:Theme.of(context).colorScheme.primary.withOpacity(.12),
                selectedIndex:index,
                onDestinationSelected:(v)=>setState(()=>index=v),
                labelBehavior:NavigationDestinationLabelBehavior.alwaysShow,
                destinations:const [
                  NavigationDestination(icon:Icon(Icons.space_dashboard_outlined),selectedIcon:Icon(Icons.space_dashboard_rounded),label:'工作台'),
                  NavigationDestination(icon:Icon(Icons.chat_bubble_outline),selectedIcon:Icon(Icons.chat_bubble_rounded),label:'聊天'),
                  NavigationDestination(icon:Icon(Icons.groups_outlined),selectedIcon:Icon(Icons.groups_rounded),label:'成员'),
                  NavigationDestination(icon:Icon(Icons.task_alt_outlined),selectedIcon:Icon(Icons.task_alt_rounded),label:'任务'),
                  NavigationDestination(icon:Icon(Icons.inventory_2_outlined),selectedIcon:Icon(Icons.inventory_2_rounded),label:'档案'),
                ],
              ),
            ),
          ),
        ),
      ),
    );"""
if old in s:
    s = s.replace(old,new,1)
elif "BackdropFilter(" not in s:
    raise SystemExit('MainShell scaffold anchor not found; refusing partial UI patch')
p.write_text(s)

# Refine global Material 3 theme, respecting readable opaque content surfaces.
p = Path('lib/main.dart')
s = p.read_text()
s = s.replace(
"theme:ThemeData(useMaterial3:true,colorScheme:ColorScheme.fromSeed(seedColor:const Color(0xFF52799E)),",
"""theme:ThemeData(
      useMaterial3:true,
      visualDensity:VisualDensity.standard,
      colorScheme:ColorScheme.fromSeed(seedColor:const Color(0xFF52799E),brightness:Brightness.light),
      splashFactory:InkSparkle.splashFactory,
      pageTransitionsTheme:"""
) if "pageTransitionsTheme:" not in s else s
# Keep the already configured page transition theme; adjust app bar and card surfaces.
s = s.replace(
"scaffoldBackgroundColor:const Color(0xFFF3F5F8),appBarTheme:const AppBarTheme(backgroundColor:Color(0xFFF3F5F8),foregroundColor:Color(0xFF26364A),elevation:0)",
"""scaffoldBackgroundColor:const Color(0xFFF4F6F9),
      appBarTheme:const AppBarTheme(
        backgroundColor:Colors.transparent,
        foregroundColor:Color(0xFF26364A),
        elevation:0,
        scrolledUnderElevation:0,
        centerTitle:false,
      ),
      cardTheme:CardThemeData(
        color:Colors.white,
        elevation:0,
        margin:EdgeInsets.zero,
        shape:RoundedRectangleBorder(borderRadius:BorderRadius.all(Radius.circular(20))),
      ),
      inputDecorationTheme:InputDecorationTheme(
        filled:true,
        fillColor:Color(0xFFF2F5F8),
        contentPadding:EdgeInsets.symmetric(horizontal:16,vertical:14),
        border:OutlineInputBorder(borderRadius:BorderRadius.all(Radius.circular(16)),borderSide:BorderSide.none),
        enabledBorder:OutlineInputBorder(borderRadius:BorderRadius.all(Radius.circular(16)),borderSide:BorderSide.none),
        focusedBorder:OutlineInputBorder(borderRadius:BorderRadius.all(Radius.circular(16)),borderSide:BorderSide(color:Color(0xFF7898B8),width:1.4)),
      )"""
)
p.write_text(s)
print('Liquid Glass navigation and motion patch applied')
