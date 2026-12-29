import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Calm Workspace design tokens. Palette flips with [appBrightness],
// set by the app shell from the user's appearance choice; every page
// reads the same tokens so dark mode stays one system, not per-page.
Brightness appBrightness = Brightness.light;

/// User appearance choice, persisted; app shell listens and rebuilds.
final ValueNotifier<ThemeMode> appearanceMode =
    ValueNotifier<ThemeMode>(ThemeMode.system);
const _appearanceKey = 'model_office.appearance.v1';

Future<void> loadAppearance() async {
  final prefs = await SharedPreferences.getInstance();
  appearanceMode.value = switch (prefs.getString(_appearanceKey)) {
    'light' => ThemeMode.light,
    'dark' => ThemeMode.dark,
    _ => ThemeMode.system,
  };
}

Future<void> setAppearance(ThemeMode mode) async {
  appearanceMode.value = mode;
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString(_appearanceKey, mode.name);
}

/// Inherited appearance signal. Palette tokens are plain getters, so
/// a page only repaints on an appearance switch if its build depends
/// on this scope — every build method in the app calls
/// [AppearanceScope.of], which makes the switch apply instantly on
/// the current page (const subtrees included) instead of after
/// navigating back.
class AppearanceScope extends InheritedWidget {
  const AppearanceScope(
      {super.key, required this.brightness, required super.child});
  final Brightness brightness;

  static Brightness of(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<AppearanceScope>()
          ?.brightness ??
      appBrightness;

  @override
  bool updateShouldNotify(AppearanceScope oldWidget) =>
      oldWidget.brightness != brightness;
}

String appearanceLabel(ThemeMode mode) => switch (mode) {
      ThemeMode.light => '浅色',
      ThemeMode.dark => '深色',
      ThemeMode.system => '跟随系统',
    };
bool get isDarkMode => appBrightness == Brightness.dark;

/// Immersive system bars for the whole app: status bar and navigation
/// bar fully transparent so the page canvas shows through (no grey
/// strip), icons flipped for contrast against that canvas, and the
/// platform contrast scrim disabled so the bars stay truly clear.
/// Applied app-wide via AnnotatedRegion in the MaterialApp builder
/// (covers every route, dialog and sheet) and mirrored in the
/// AppBar theme so AppBar pages keep the same style.
SystemUiOverlayStyle immersiveOverlayStyle(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  return SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
    statusBarBrightness: dark ? Brightness.dark : Brightness.light,
    systemStatusBarContrastEnforced: false,
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarDividerColor: Colors.transparent,
    systemNavigationBarIconBrightness:
        dark ? Brightness.light : Brightness.dark,
    systemNavigationBarContrastEnforced: false,
  );
}

Color get ink => isDarkMode ? const Color(0xFFE8EDF5) : const Color(0xFF17243A);
Color get muted =>
    isDarkMode ? const Color(0xFF93A1B5) : const Color(0xFF8491A3);
Color get canvas =>
    isDarkMode ? const Color(0xFF10141C) : const Color(0xFFF7F8FA);
const blue = Color(0xFF477DE8);
Color get line =>
    isDarkMode ? const Color(0xFF262E3D) : const Color(0xFFE9EDF3);

/// Card/sheet surface.
Color get surfaceColor => isDarkMode ? const Color(0xFF1A212E) : Colors.white;

/// Soft blue-grey fill used behind quiet icons.
Color get iconTint =>
    isDarkMode ? const Color(0xFF22314D) : const Color(0xFFEAF0FF);

/// Neutral fill used behind quiet icons on card surfaces.
Color get quietTint =>
    isDarkMode ? const Color(0xFF232B3A) : const Color(0xFFEFF1F4);

/// Icon colour on the gradient header panels.
Color get headerIcon =>
    isDarkMode ? const Color(0xFF9DB4D8) : const Color(0xFF617DAB);

const pageHorizontalPadding = 20.0;
const pageBottomPadding = 36.0;
const cardRadius = 22.0;
const buttonHeight = 48.0;
const buttonRadius = 14.0;

/// One radius system: pill controls (search/segmented/input), cards,
/// small controls. Avatars are circles, never rounded squares.
const pillRadius = 999.0;
const controlRadius = 14.0;

const cardShadow = [
  BoxShadow(color: Color(0x070D2848), blurRadius: 18, offset: Offset(0, 5)),
];

TextStyle get pageTitleStyle => TextStyle(
      fontSize: 26,
      height: 1.15,
      fontWeight: FontWeight.w700,
      letterSpacing: -.5,
      color: ink,
    );

TextStyle get pageSubtitleStyle => TextStyle(fontSize: 13, color: muted);

ThemeData buildAppTheme([Brightness brightness = Brightness.light]) {
  appBrightness = brightness;
  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    scaffoldBackgroundColor: canvas,
    cardColor: surfaceColor,
    colorScheme: ColorScheme.fromSeed(seedColor: blue, brightness: brightness),
    splashFactory: NoSplash.splashFactory,
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: CupertinoPageTransitionsBuilder(),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.windows: CupertinoPageTransitionsBuilder(),
        TargetPlatform.linux: CupertinoPageTransitionsBuilder(),
      },
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: canvas,
      foregroundColor: ink,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
      systemOverlayStyle: immersiveOverlayStyle(brightness),
      centerTitle: false,
      titleTextStyle:
          TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: ink),
    ),
    textTheme: TextTheme(
      bodyLarge: TextStyle(color: ink),
      bodyMedium: TextStyle(color: ink),
      bodySmall: TextStyle(color: muted),
      titleLarge: TextStyle(color: ink),
      titleMedium: TextStyle(color: ink),
      titleSmall: TextStyle(color: ink),
      labelLarge: TextStyle(color: ink),
      labelMedium: TextStyle(color: ink),
      labelSmall: TextStyle(color: muted),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: surfaceColor,
      surfaceTintColor: Colors.transparent,
      elevation: 6,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(controlRadius),
          side: BorderSide(color: line)),
      textStyle: TextStyle(fontSize: 14, color: ink),
    ),
    listTileTheme: ListTileThemeData(
      iconColor: muted,
      textColor: ink,
      titleTextStyle:
          TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: ink),
      subtitleTextStyle: TextStyle(fontSize: 11, color: muted),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((states) =>
          states.contains(WidgetState.selected) ? Colors.white : muted),
      trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? blue : quietTint),
      trackOutlineColor: WidgetStateProperty.all(line),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith((states) =>
          states.contains(WidgetState.selected) ? blue : Colors.transparent),
      checkColor: WidgetStateProperty.all(Colors.white),
      side: BorderSide(color: muted),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: blue),
    dividerTheme: DividerThemeData(color: line, thickness: 1, space: 1),
    navigationBarTheme: NavigationBarThemeData(
      height: 64,
      labelTextStyle: WidgetStateProperty.resolveWith((states) => TextStyle(
          fontSize: 11,
          fontWeight: states.contains(WidgetState.selected)
              ? FontWeight.w600
              : FontWeight.w500,
          color: states.contains(WidgetState.selected) ? ink : muted)),
      iconTheme: WidgetStateProperty.resolveWith((states) => IconThemeData(
          size: 22,
          color: states.contains(WidgetState.selected) ? ink : muted)),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Colors.transparent,
      modalBackgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: surfaceColor,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      titleTextStyle:
          TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: ink),
      contentTextStyle: TextStyle(fontSize: 13, height: 1.55, color: muted),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: const Color(0xFF243653),
      contentTextStyle: const TextStyle(fontSize: 13, color: Colors.white),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      insetPadding: const EdgeInsets.fromLTRB(18, 0, 18, 14),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, buttonHeight),
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(buttonRadius)),
        textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, buttonHeight),
        foregroundColor: blue,
        side: BorderSide(color: isDarkMode ? line : const Color(0xFFDCE6FA)),
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(buttonRadius)),
        textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: blue,
        textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
      ),
    ),
  );
}

/// Page title block shared by the top-level pages: 30/w700 title, optional
/// subtitle and trailing action. Caller supplies the outer padding.
class PageHeader extends StatelessWidget {
  const PageHeader(
      {super.key, required this.title, this.subtitle, this.action});
  final String title;
  final String? subtitle;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    AppearanceScope.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: pageTitleStyle),
            if (subtitle != null) ...[
              const SizedBox(height: 7),
              Text(subtitle!, style: pageSubtitleStyle),
            ],
          ]),
        ),
        if (action != null) action!,
      ],
    );
  }
}

/// One top-right header action for the whole app, in the Muse chat
/// style: a 40pt light-grey circle, hairline border, 20pt dark
/// fine-line icon, no shadow — it blends into the canvas instead of
/// floating over it. Every page header action (plus, gear, ellipsis,
/// group tools) uses this so size and style never drift per page.
/// Colours read the palette tokens, so dark mode flips with the app.
const headerActionSize = 40.0;
const headerActionIconSize = 20.0;

ButtonStyle get headerActionStyle => IconButton.styleFrom(
      backgroundColor: quietTint,
      foregroundColor: ink,
      shape: CircleBorder(side: BorderSide(color: line)),
      fixedSize: const Size(headerActionSize, headerActionSize),
      minimumSize: const Size(headerActionSize, headerActionSize),
      padding: EdgeInsets.zero,
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );

class HeaderIconButton extends StatelessWidget {
  const HeaderIconButton(
      {super.key, required this.icon, required this.onPressed, this.tooltip});
  final IconData icon;
  final VoidCallback? onPressed;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    AppearanceScope.of(context);
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      style: headerActionStyle,
      icon: Icon(icon, size: headerActionIconSize),
    );
  }
}

/// Popup-menu variant with the identical circle, so menu actions in
/// the header (new conversation, conversation operations) match the
/// plain header buttons pixel for pixel.
class HeaderPopupButton<T> extends StatelessWidget {
  const HeaderPopupButton(
      {super.key,
      required this.icon,
      required this.itemBuilder,
      required this.onSelected,
      this.tooltip});
  final IconData icon;
  final PopupMenuItemBuilder<T> itemBuilder;
  final PopupMenuItemSelected<T> onSelected;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    AppearanceScope.of(context);
    return PopupMenuButton<T>(
      tooltip: tooltip,
      onSelected: onSelected,
      itemBuilder: itemBuilder,
      padding: EdgeInsets.zero,
      child: Container(
        width: headerActionSize,
        height: headerActionSize,
        decoration: BoxDecoration(
          color: quietTint,
          shape: BoxShape.circle,
          border: Border.all(color: line),
        ),
        child: Icon(icon, size: headerActionIconSize, color: ink),
      ),
    );
  }
}

/// Muse-style capsule grouping several header actions in one pill:
/// same quiet tint, hairline border and 40pt height as the single
/// circle, icons side by side inside instead of separate circles.
class HeaderActionCapsule extends StatelessWidget {
  const HeaderActionCapsule({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    AppearanceScope.of(context);
    return Container(
      height: headerActionSize,
      decoration: BoxDecoration(
        color: quietTint,
        borderRadius: BorderRadius.circular(pillRadius),
        border: Border.all(color: line),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: children),
    );
  }
}

/// Plain icon slot inside [HeaderActionCapsule] (no own background).
class HeaderCapsuleIconButton extends StatelessWidget {
  const HeaderCapsuleIconButton(
      {super.key, required this.icon, required this.onPressed, this.tooltip});
  final IconData icon;
  final VoidCallback? onPressed;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    AppearanceScope.of(context);
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      style: IconButton.styleFrom(
        foregroundColor: ink,
        fixedSize: const Size(headerActionSize, headerActionSize),
        minimumSize: const Size(headerActionSize, headerActionSize),
        padding: EdgeInsets.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      icon: Icon(icon, size: headerActionIconSize),
    );
  }
}

/// Popup-menu slot inside [HeaderActionCapsule].
class HeaderCapsulePopupButton<T> extends StatelessWidget {
  const HeaderCapsulePopupButton(
      {super.key,
      required this.icon,
      required this.itemBuilder,
      required this.onSelected,
      this.tooltip});
  final IconData icon;
  final PopupMenuItemBuilder<T> itemBuilder;
  final PopupMenuItemSelected<T> onSelected;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    AppearanceScope.of(context);
    return PopupMenuButton<T>(
      tooltip: tooltip,
      onSelected: onSelected,
      itemBuilder: itemBuilder,
      padding: EdgeInsets.zero,
      child: SizedBox(
        width: headerActionSize,
        height: headerActionSize,
        child: Icon(icon, size: headerActionIconSize, color: ink),
      ),
    );
  }
}

/// Scrollable page with the shared header, 20pt side margins and 36pt
/// bottom padding. The caller is responsible for the top safe area.
class PageScaffold extends StatelessWidget {
  const PageScaffold(
      {super.key,
      required this.title,
      required this.children,
      this.action,
      this.subtitle});
  final String title;
  final String? subtitle;
  final Widget? action;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    AppearanceScope.of(context);
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
                pageHorizontalPadding, 24, pageHorizontalPadding, 22),
            child: PageHeader(title: title, subtitle: subtitle, action: action),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(pageHorizontalPadding, 0,
              pageHorizontalPadding, pageBottomPadding),
          sliver: SliverList(delegate: SliverChildListDelegate(children)),
        ),
      ],
    );
  }
}

/// White card surface: radius 22, hairline border, soft shadow.
class Surface extends StatelessWidget {
  const Surface(
      {super.key,
      required this.child,
      this.padding = const EdgeInsets.all(18)});
  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    AppearanceScope.of(context);
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: surfaceColor,
        borderRadius: BorderRadius.circular(cardRadius),
        border: Border.all(color: line),
        boxShadow: cardShadow,
      ),
      child: Material(color: Colors.transparent, child: child),
    );
  }
}

class SectionHeading extends StatelessWidget {
  const SectionHeading(this.title,
      {super.key, this.trailing, this.topPadding = 24});
  final String title;
  final Widget? trailing;
  final double topPadding;

  @override
  Widget build(BuildContext context) {
    AppearanceScope.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(2, topPadding, 2, 12),
      child: Row(children: [
        Expanded(
            child: Text(title,
                style: TextStyle(
                    fontSize: 17, fontWeight: FontWeight.w700, color: ink))),
        if (trailing != null) trailing!,
      ]),
    );
  }
}

/// Rounded icon container used in rows, cards and empty states.
class IconBadge extends StatelessWidget {
  const IconBadge({
    super.key,
    required this.icon,
    this.size = 40,
    this.iconSize = 18,
    this.background,
    this.foreground = blue,
  });
  final IconData icon;
  final double size;
  final double iconSize;
  final Color? background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    AppearanceScope.of(context);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
          color: background ?? iconTint,
          borderRadius: BorderRadius.circular(size * .35)),
      child: Icon(icon, size: iconSize, color: foreground),
    );
  }
}

/// Frosted gradient panel that heads the archive, settings and member pages.
class GradientHeader extends StatelessWidget {
  const GradientHeader(
      {super.key,
      required this.icon,
      required this.title,
      required this.detail});
  final IconData icon;
  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) {
    AppearanceScope.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(cardRadius),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isDarkMode
              ? const [Color(0xFF1D2A42), Color(0xFF171F2D)]
              : const [Color(0xFFE9EFF8), Color(0xFFF8FAFD)],
        ),
        border: Border.all(color: line),
      ),
      child: Row(children: [
        Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: surfaceColor.withValues(alpha: .9),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Icon(icon, color: headerIcon, size: 22),
        ),
        const SizedBox(width: 14),
        Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title,
                style: TextStyle(
                    fontSize: 15, fontWeight: FontWeight.w700, color: ink)),
            const SizedBox(height: 5),
            Text(detail,
                style: TextStyle(fontSize: 11, height: 1.55, color: muted)),
          ]),
        ),
      ]),
    );
  }
}

/// Centered empty state on a card surface, with an optional action below.
class EmptyState extends StatelessWidget {
  const EmptyState(
      {super.key,
      required this.icon,
      required this.title,
      required this.detail,
      this.action});
  final IconData icon;
  final String title;
  final String detail;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    AppearanceScope.of(context);
    return Surface(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        IconBadge(icon: icon, size: 60, iconSize: 26),
        const SizedBox(height: 16),
        Text(title,
            textAlign: TextAlign.center,
            style: TextStyle(
                fontSize: 15, fontWeight: FontWeight.w700, color: ink)),
        const SizedBox(height: 7),
        Text(detail,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, height: 1.65, color: muted)),
        if (action != null) ...[const SizedBox(height: 20), action!],
      ]),
    );
  }
}

/// Frosted segmented control container; children are [SegmentedTab]s.
class SegmentedControl extends StatelessWidget {
  const SegmentedControl({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    AppearanceScope.of(context);
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: quietTint,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(children: children),
    );
  }
}

class SegmentedTab extends StatelessWidget {
  const SegmentedTab(
      {super.key,
      required this.label,
      required this.selected,
      required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    AppearanceScope.of(context);
    return Expanded(
      child: Semantics(
        button: true,
        selected: selected,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(999),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              padding: const EdgeInsets.symmetric(vertical: 9),
              decoration: BoxDecoration(
                color: selected ? surfaceColor : Colors.transparent,
                borderRadius: BorderRadius.circular(999),
                boxShadow: selected
                    ? const [
                        BoxShadow(
                            color: Color(0x140D2848),
                            blurRadius: 8,
                            offset: Offset(0, 2))
                      ]
                    : null,
              ),
              child: Center(
                child: AnimatedDefaultTextStyle(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOut,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                    color: selected ? ink : muted,
                  ),
                  child: Text(label),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class FieldLabel extends StatelessWidget {
  const FieldLabel(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) {
    AppearanceScope.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(text,
          style:
              TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: ink)),
    );
  }
}

/// Shared text-field decoration for editor sheets. Fields using it keep the
/// ordinary system keyboard (TextInputType.text) so paste always works.
InputDecoration appInputDecoration(String hint) => InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(fontSize: 12, color: muted),
      filled: true,
      fillColor: surfaceColor,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 17),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(buttonRadius),
        borderSide: BorderSide(color: line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(buttonRadius),
        borderSide: BorderSide(color: line),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(buttonRadius),
        borderSide: const BorderSide(color: blue, width: 1.3),
      ),
    );

/// Text that copies itself on long press, with a confirmation snackbar.
/// Used for chat bubbles and every error surface: a truncated screenshot
/// of an error cannot be searched or forwarded, the full text can.
class CopyableText extends StatelessWidget {
  const CopyableText(this.text, {super.key, this.style});
  final String text;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    AppearanceScope.of(context);
    return GestureDetector(
      onLongPress: () async {
        await Clipboard.setData(ClipboardData(text: text));
        if (context.mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(const SnackBar(content: Text('已复制到剪切板')));
        }
      },
      child: Text(text, style: style),
    );
  }
}

/// Member avatar: first character on a neutral circle. No fake online
/// dot — the only dot is amber while the member is actually replying.
class MemberAvatar extends StatelessWidget {
  const MemberAvatar({
    super.key,
    required this.name,
    this.size = 38,
    this.busy = false,
    this.available = true,
  });
  final String name;
  final double size;
  final bool busy;
  final bool available;

  @override
  Widget build(BuildContext context) {
    AppearanceScope.of(context);
    final initial = name.trim().isEmpty ? '?' : name.trim().characters.first;
    return Stack(clipBehavior: Clip.none, children: [
      Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: quietTint, shape: BoxShape.circle),
        alignment: Alignment.center,
        child: Text(initial,
            style: TextStyle(
                fontSize: size * .4,
                fontWeight: FontWeight.w600,
                color: available ? ink : muted)),
      ),
      if (busy)
        Positioned(
          right: 0,
          bottom: 0,
          child: Container(
            width: 11,
            height: 11,
            decoration: BoxDecoration(
              color: const Color(0xFFE8A13D),
              shape: BoxShape.circle,
              border: Border.all(color: surfaceColor, width: 2),
            ),
          ),
        ),
    ]);
  }
}

/// HH:mm for today, M月d日 HH:mm otherwise. Empty for unknown (0) times.
String formatChatTime(int millis) {
  if (millis <= 0) return '';
  final time = DateTime.fromMillisecondsSinceEpoch(millis);
  final now = DateTime.now();
  final hh = time.hour.toString().padLeft(2, '0');
  final mm = time.minute.toString().padLeft(2, '0');
  if (time.year == now.year && time.month == now.month && time.day == now.day) {
    return '$hh:$mm';
  }
  return '${time.month}月${time.day}日 $hh:$mm';
}
