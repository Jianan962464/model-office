import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:model_office/core/theme/app_theme.dart';

void main() {
  testWidgets('header actions share one 40pt grey circle in both modes',
      (tester) async {
    for (final brightness in Brightness.values) {
      await tester.pumpWidget(MaterialApp(
        theme: buildAppTheme(brightness),
        home: Scaffold(
          body: Row(children: [
            HeaderIconButton(
                icon: CupertinoIcons.plus, tooltip: '加', onPressed: () {}),
            HeaderPopupButton<String>(
              icon: CupertinoIcons.ellipsis,
              tooltip: '更多',
              onSelected: (_) {},
              itemBuilder: (_) =>
                  const [PopupMenuItem(value: 'a', child: Text('a'))],
            ),
          ]),
        ),
      ));
      final button = tester.getSize(find.byType(IconButton));
      final popup = tester.getSize(find.byType(HeaderPopupButton<String>));
      expect(button, const Size(headerActionSize, headerActionSize));
      expect(popup, const Size(headerActionSize, headerActionSize));
      for (final icon in tester.widgetList<Icon>(find.byType(Icon))) {
        expect(icon.size, headerActionIconSize);
      }
      final style = headerActionStyle;
      expect(style.backgroundColor!.resolve({}), quietTint);
      expect(style.foregroundColor!.resolve({}), ink);
      expect(style.shadowColor?.resolve({}) ?? Colors.transparent,
          Colors.transparent);
    }
  });

  testWidgets('appearance switch repaints const header and headings at once',
      (tester) async {
    Widget app(Brightness b) {
      buildAppTheme(b);
      return MaterialApp(
        theme: buildAppTheme(b),
        home: AppearanceScope(
          brightness: b,
          child: const Scaffold(
            body: Column(children: [
              GradientHeader(
                  icon: CupertinoIcons.archivebox, title: '横幅', detail: '说明'),
              SectionHeading('内容分类'),
            ]),
          ),
        ),
      );
    }

    Color headingColor() =>
        tester.widget<Text>(find.text('内容分类')).style!.color!;
    List<Color> gradientColors() {
      final container = tester
          .widgetList<Container>(find.byType(Container))
          .firstWhere(
              (c) => (c.decoration as BoxDecoration?)?.gradient != null);
      return ((container.decoration as BoxDecoration).gradient
              as LinearGradient)
          .colors;
    }

    await tester.pumpWidget(app(Brightness.light));
    expect(headingColor(), const Color(0xFF17243A));
    expect(gradientColors().first, const Color(0xFFE9EFF8));
    // Same const subtree, only the scope brightness flips: the current
    // page must repaint without navigating away and back.
    await tester.pumpWidget(app(Brightness.dark));
    expect(headingColor(), const Color(0xFFE8EDF5));
    expect(gradientColors().first, const Color(0xFF1D2A42));
    buildAppTheme(Brightness.light);
  });
}
