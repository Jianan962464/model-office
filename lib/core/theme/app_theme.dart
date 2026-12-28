import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

// Calm Workspace design tokens. Values are the existing palette, unchanged.
const ink = Color(0xFF17243A);
const muted = Color(0xFF8491A3);
const canvas = Color(0xFFF4F6FA);
const blue = Color(0xFF477DE8);
const line = Color(0xFFE9EDF3);

/// Soft blue-grey fill used behind quiet icons.
const iconTint = Color(0xFFEAF0FF);

/// Neutral fill used behind quiet icons on white surfaces.
const quietTint = Color(0xFFF0F3F8);

/// Icon colour on the gradient header panels.
const headerIcon = Color(0xFF617DAB);

const pageHorizontalPadding = 20.0;
const pageBottomPadding = 36.0;
const cardRadius = 22.0;
const buttonHeight = 48.0;
const buttonRadius = 14.0;

const cardShadow = [
  BoxShadow(color: Color(0x070D2848), blurRadius: 18, offset: Offset(0, 5)),
];

const pageTitleStyle = TextStyle(
  fontSize: 30,
  height: 1.12,
  fontWeight: FontWeight.w700,
  letterSpacing: -.7,
  color: ink,
);

const pageSubtitleStyle = TextStyle(fontSize: 13, color: muted);

ThemeData buildAppTheme() => ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: canvas,
      colorScheme:
          ColorScheme.fromSeed(seedColor: blue, brightness: Brightness.light),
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
      appBarTheme: const AppBarTheme(
        backgroundColor: canvas,
        foregroundColor: ink,
        elevation: 0,
        centerTitle: false,
        titleTextStyle:
            TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: ink),
      ),
      dividerTheme: const DividerThemeData(color: line, thickness: 1, space: 1),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: Colors.transparent,
        modalBackgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        titleTextStyle: const TextStyle(
            fontSize: 18, fontWeight: FontWeight.w700, color: ink),
        contentTextStyle:
            const TextStyle(fontSize: 13, height: 1.55, color: muted),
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
          side: const BorderSide(color: Color(0xFFDCE6FA)),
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

/// Page title block shared by the top-level pages: 30/w700 title, optional
/// subtitle and trailing action. Caller supplies the outer padding.
class PageHeader extends StatelessWidget {
  const PageHeader(
      {super.key, required this.title, this.subtitle, this.action});
  final String title;
  final String? subtitle;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Row(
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
  Widget build(BuildContext context) => CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                  pageHorizontalPadding, 24, pageHorizontalPadding, 22),
              child:
                  PageHeader(title: title, subtitle: subtitle, action: action),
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

/// White card surface: radius 22, hairline border, soft shadow.
class Surface extends StatelessWidget {
  const Surface(
      {super.key,
      required this.child,
      this.padding = const EdgeInsets.all(18)});
  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Container(
        padding: padding,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(cardRadius),
          border: Border.all(color: line),
          boxShadow: cardShadow,
        ),
        child: Material(color: Colors.transparent, child: child),
      );
}

class SectionHeading extends StatelessWidget {
  const SectionHeading(this.title,
      {super.key, this.trailing, this.topPadding = 24});
  final String title;
  final Widget? trailing;
  final double topPadding;

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.fromLTRB(2, topPadding, 2, 12),
        child: Row(children: [
          Expanded(
              child: Text(title,
                  style: const TextStyle(
                      fontSize: 17, fontWeight: FontWeight.w700, color: ink))),
          if (trailing != null) trailing!,
        ]),
      );
}

/// Rounded icon container used in rows, cards and empty states.
class IconBadge extends StatelessWidget {
  const IconBadge({
    super.key,
    required this.icon,
    this.size = 40,
    this.iconSize = 18,
    this.background = iconTint,
    this.foreground = blue,
  });
  final IconData icon;
  final double size;
  final double iconSize;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
            color: background, borderRadius: BorderRadius.circular(size * .35)),
        child: Icon(icon, size: iconSize, color: foreground),
      );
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
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(cardRadius),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFE9EFF8), Color(0xFFF8FAFD)],
          ),
          border: Border.all(color: const Color(0xFFE2E9F2)),
        ),
        child: Row(children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: .9),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Icon(icon, color: headerIcon, size: 22),
          ),
          const SizedBox(width: 14),
          Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title,
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w700, color: ink)),
              const SizedBox(height: 5),
              Text(detail,
                  style: const TextStyle(
                      fontSize: 11, height: 1.55, color: muted)),
            ]),
          ),
        ]),
      );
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
  Widget build(BuildContext context) => Surface(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          IconBadge(icon: icon, size: 60, iconSize: 26),
          const SizedBox(height: 16),
          Text(title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                  fontSize: 15, fontWeight: FontWeight.w700, color: ink)),
          const SizedBox(height: 7),
          Text(detail,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12, height: 1.65, color: muted)),
          if (action != null) ...[const SizedBox(height: 20), action!],
        ]),
      );
}

/// Frosted segmented control container; children are [SegmentedTab]s.
class SegmentedControl extends StatelessWidget {
  const SegmentedControl({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(5),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: line),
        ),
        child: Row(children: children),
      );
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
  Widget build(BuildContext context) => Expanded(
        child: Semantics(
          button: true,
          selected: selected,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(13),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                padding: const EdgeInsets.symmetric(vertical: 12),
                decoration: BoxDecoration(
                  color: selected ? iconTint : Colors.transparent,
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Center(
                  child: AnimatedDefaultTextStyle(
                    duration: const Duration(milliseconds: 180),
                    curve: Curves.easeOut,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                      color: selected ? blue : muted,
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

class FieldLabel extends StatelessWidget {
  const FieldLabel(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(text,
            style: const TextStyle(
                fontSize: 13, fontWeight: FontWeight.w600, color: ink)),
      );
}

/// Shared text-field decoration for editor sheets. Fields using it keep the
/// ordinary system keyboard (TextInputType.text) so paste always works.
InputDecoration appInputDecoration(String hint) => InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(fontSize: 12, color: Color(0xFFAAB3C0)),
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 17),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(buttonRadius),
        borderSide: const BorderSide(color: line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(buttonRadius),
        borderSide: const BorderSide(color: line),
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
  Widget build(BuildContext context) => GestureDetector(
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

/// Member avatar: first character of the name on a tinted disc, with a
/// status dot (green = available, amber = replying, grey = unavailable).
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
    final initial = name.trim().isEmpty ? '?' : name.trim().characters.first;
    final dotColor = !available
        ? const Color(0xFFC3CBD8)
        : busy
            ? const Color(0xFFE8A13D)
            : const Color(0xFF3FAE6A);
    return Stack(clipBehavior: Clip.none, children: [
      Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
            color: iconTint, borderRadius: BorderRadius.circular(size * .35)),
        alignment: Alignment.center,
        child: Text(initial,
            style: TextStyle(
                fontSize: size * .42,
                fontWeight: FontWeight.w700,
                color: blue)),
      ),
      Positioned(
        right: -1,
        bottom: -1,
        child: Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: dotColor,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 2),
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
