import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:model_office/core/theme/app_theme.dart';
import 'package:model_office/features/conversations/conversations_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('header capsule groups actions in one 40pt pill', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: buildAppTheme(Brightness.light),
      home: Scaffold(
        body: HeaderActionCapsule(children: [
          HeaderCapsuleIconButton(
              icon: CupertinoIcons.search, tooltip: '搜索', onPressed: () {}),
          HeaderCapsulePopupButton<String>(
            icon: CupertinoIcons.plus,
            tooltip: '新建',
            onSelected: (_) {},
            itemBuilder: (_) =>
                const [PopupMenuItem(value: 'a', child: Text('a'))],
          ),
        ]),
      ),
    ));
    expect(tester.getSize(find.byType(HeaderActionCapsule)),
        const Size(headerActionSize * 2 + 2, headerActionSize));
  });

  testWidgets('conversations search is an icon until tapped', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: buildAppTheme(Brightness.light),
      home: const ConversationsPage(),
    ));
    await tester.pumpAndSettle();
    // No big search box by default; search and plus share one capsule.
    expect(find.byType(TextField), findsNothing);
    expect(find.byType(HeaderActionCapsule), findsOneWidget);
    expect(find.byIcon(CupertinoIcons.search), findsOneWidget);
    expect(find.byIcon(CupertinoIcons.plus), findsOneWidget);

    await tester.tap(find.byIcon(CupertinoIcons.search));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);

    await tester.tap(find.byIcon(CupertinoIcons.search).first);
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
  });
}
