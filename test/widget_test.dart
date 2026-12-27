import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:model_office/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('V2 shell exposes exactly four primary destinations',
      (tester) async {
    await tester.pumpWidget(const ModelOfficeApp());
    expect(
        find.descendant(
            of: find.byType(NavigationBar), matching: find.text('会话')),
        findsOneWidget);
    expect(
        find.descendant(
            of: find.byType(NavigationBar), matching: find.text('档案')),
        findsOneWidget);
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
    expect(find.text('全部成员'), findsWidgets);
    expect(find.text('API 配置'), findsWidgets);
    expect(find.text('模型管理'), findsOneWidget);
  });

  testWidgets('task center can save a task draft', (tester) async {
    await tester.pumpWidget(const ModelOfficeApp());
    await tester.tap(find.text('任务').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(CupertinoIcons.plus).first);
    await tester.pumpAndSettle();
    final fields = find.descendant(
        of: find.byType(BottomSheet), matching: find.byType(TextField));
    await tester.enterText(fields.at(0), '市场研究任务');
    await tester.enterText(fields.at(1), '分析目标市场、竞争格局与风险。');
    await tester.ensureVisible(find.text('保存草稿'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('保存草稿'));
    await tester.pumpAndSettle();
    expect(find.text('市场研究任务'), findsOneWidget);
    expect(find.text('草稿'), findsWidgets);
  });

  testWidgets('API profile editor uses ordinary text keyboard fields',
      (tester) async {
    await tester.pumpWidget(const ModelOfficeApp());
    await tester.tap(find.byIcon(Icons.settings_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.text('成员管理'));
    await tester.pumpAndSettle();
    final apiTab = find.text('API 配置').first;
    await tester.ensureVisible(apiTab);
    await tester.tap(apiTab);
    await tester.pumpAndSettle();
    final addConfig = find.text('添加配置').first;
    await tester.ensureVisible(addConfig);
    await tester.tap(addConfig);
    await tester.pumpAndSettle();
    final fields = tester
        .widgetList<TextField>(find.descendant(
            of: find.byType(BottomSheet), matching: find.byType(TextField)))
        .toList();
    expect(fields.length, 3);
    expect(fields[0].keyboardType, TextInputType.text);
    expect(fields[1].keyboardType, TextInputType.text);
    expect(fields[2].keyboardType, TextInputType.text);
    expect(fields[2].obscureText, isFalse);
    expect(find.text('测试连接并拉取模型'), findsOneWidget);
  });

  testWidgets('vendor preset fills Base URL and config name', (tester) async {
    await tester.pumpWidget(const ModelOfficeApp());
    await tester.tap(find.byIcon(Icons.settings_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.text('成员管理'));
    await tester.pumpAndSettle();
    final apiTab = find.text('API 配置').first;
    await tester.ensureVisible(apiTab);
    await tester.tap(apiTab);
    await tester.pumpAndSettle();
    final addConfig = find.text('添加配置').first;
    await tester.ensureVisible(addConfig);
    await tester.tap(addConfig);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('DeepSeek').last);
    await tester.pumpAndSettle();
    final fields = tester
        .widgetList<TextField>(find.descendant(
            of: find.byType(BottomSheet), matching: find.byType(TextField)))
        .toList();
    expect(fields.length, 3);
    expect(fields[0].controller!.text, 'DeepSeek');
    expect(fields[1].controller!.text, 'https://api.deepseek.com');
    expect(fields[2].controller!.text, isEmpty);
  });
}
