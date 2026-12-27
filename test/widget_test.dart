import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:model_office/main.dart';

void main() {
  testWidgets('V2 shell exposes exactly four primary destinations', (tester) async {
    await tester.pumpWidget(const ModelOfficeApp());
    expect(find.text('会话'), findsOneWidget);
    expect(find.text('档案'), findsOneWidget);
    expect(find.text('成员管理'), findsNothing);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(NavigationDestination), findsNWidgets(4));
  });

  testWidgets('member management is reached through settings', (tester) async {
    await tester.pumpWidget(const ModelOfficeApp());
    await tester.tap(find.byIcon(Icons.settings_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.text('成员管理'));
    await tester.pumpAndSettle();
    expect(find.text('全部成员'), findsOneWidget);
    expect(find.text('API 配置'), findsOneWidget);
    expect(find.text('模型管理'), findsOneWidget);
  });

  testWidgets('API profile editor uses ordinary text keyboard fields', (tester) async {
    await tester.pumpWidget(const ModelOfficeApp());
    await tester.tap(find.byIcon(Icons.settings_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.text('成员管理'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('API 配置').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('添加配置'));
    await tester.pumpAndSettle();
    final fields = tester.widgetList<TextField>(find.byType(TextField)).toList();
    expect(fields.length, 3);
    expect(fields[0].keyboardType, TextInputType.text);
    expect(fields[1].keyboardType, TextInputType.text);
    expect(fields[2].keyboardType, TextInputType.text);
    expect(fields[2].obscureText, isTrue);
  });
}
