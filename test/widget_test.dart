import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:model_office/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _openMemberManagement(WidgetTester tester) async {
  await tester.pumpWidget(const ModelOfficeApp());
  await tester.tap(find.byIcon(Icons.settings_rounded));
  await tester.pumpAndSettle();
  await tester.tap(find.text('成员管理'));
  await tester.pumpAndSettle();
}

Future<void> _openAddProfileEditor(WidgetTester tester) async {
  await _openMemberManagement(tester);
  final addConfig = find.text('添加配置').first;
  await tester.scrollUntilVisible(addConfig, 160,
      scrollable: find.byType(Scrollable).last);
  await tester.pumpAndSettle();
  await tester.tap(addConfig);
  await tester.pumpAndSettle();
}

List<TextField> _editorFields(WidgetTester tester) => tester
    .widgetList<TextField>(find.descendant(
        of: find.byType(BottomSheet), matching: find.byType(TextField)))
    .toList();

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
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
    expect(find.text('成员'), findsOneWidget);
    expect(find.text('添加成员'), findsOneWidget);
    expect(find.text('API 配置'), findsOneWidget);
    expect(find.text('添加配置'), findsOneWidget);
    expect(find.text('模型协作空间'), findsNothing);
    expect(find.text('全部成员'), findsNothing);
    expect(find.text('模型管理'), findsNothing);
  });

  testWidgets('member management shows full details without duplicate status',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      'model_office.api_profiles.v1': jsonEncode([
        {
          'id': 'profile-1',
          'name': 'AMD Token Factory',
          'vendor': 'AMD Token Factory',
          'baseUrl': 'https://developer.amd.com.cn/radeon/api/v1',
          'availableModels': ['Qwen3.8-27B'],
          'defaultModel': 'Qwen3.8-27B',
        }
      ]),
      'model_office.model_members.v1': jsonEncode([
        {
          'id': 'member-1',
          'name': '002',
          'modelId': 'Qwen3.8-27B',
          'apiProfileId': 'profile-1',
          'apiProfileName': 'AMD Token Factory',
          'enabled': true,
        }
      ]),
    });
    await _openMemberManagement(tester);
    expect(find.text('AMD Token Factory · Qwen3.8-27B'), findsOneWidget);
    expect(find.text('启用'), findsNothing);
    expect(find.byType(Switch), findsOneWidget);
    expect(find.text('单聊'), findsNothing);
    expect(find.text('编辑'), findsNothing);
    expect(find.text('删除'), findsNothing);
    await tester.tap(find.text('002'));
    await tester.pumpAndSettle();
    expect(find.text('编辑模型成员'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('删除成员'), 160,
        scrollable: find
            .descendant(
                of: find.byType(BottomSheet), matching: find.byType(Scrollable))
            .first);
    expect(find.text('删除成员'), findsOneWidget);
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
        find.textContaining('https://developer.amd.com.cn/radeon/api/v1'), 160,
        scrollable: find.byType(Scrollable).last);
    expect(find.textContaining('https://developer.amd.com.cn/radeon/api/v1'),
        findsOneWidget);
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
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('保存草稿'), 200,
        scrollable: find
            .descendant(
                of: find.byType(BottomSheet), matching: find.byType(Scrollable))
            .first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('保存草稿'));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.text('市场研究任务'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('草稿'), 120,
        scrollable: find.byType(Scrollable).first);
    expect(find.text('草稿'), findsWidgets);
  });

  testWidgets('API profile editor uses ordinary text keyboard fields',
      (tester) async {
    await tester.pumpWidget(const ModelOfficeApp());
    await tester.tap(find.byIcon(Icons.settings_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.text('成员管理'));
    await tester.pumpAndSettle();
    final addConfig = find.text('添加配置').first;
    await tester.scrollUntilVisible(addConfig, 160,
        scrollable: find.byType(Scrollable).last);
    await tester.pumpAndSettle();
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
    // No-suggestions fields make MIUI switch to its secure keyboard and
    // kill clipboard paste, so every field (name, Base URL, API Key)
    // must keep the ordinary keyboard defaults.
    for (final field in fields) {
      expect(field.enableSuggestions, isNot(isFalse));
      expect(field.autocorrect, isNot(isFalse));
      expect(field.obscureText, isFalse);
      expect(field.enableInteractiveSelection, isNot(isFalse));
    }
    expect(find.text('测试连接并拉取模型'), findsOneWidget);
  });

  testWidgets('member editor uses ordinary text keyboard fields',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      'model_office.api_profiles.v1': jsonEncode([
        {
          'id': 'profile-1',
          'name': 'DeepSeek',
          'vendor': 'DeepSeek',
          'baseUrl': 'https://api.deepseek.com',
          'availableModels': <String>[],
          'defaultModel': null,
        }
      ]),
    });
    await tester.pumpWidget(const ModelOfficeApp());
    await tester.tap(find.byIcon(Icons.settings_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.text('成员管理'));
    await tester.pumpAndSettle();
    final addMember = find.text('添加成员').first;
    await tester.ensureVisible(addMember);
    await tester.tap(addMember);
    await tester.pumpAndSettle();
    final advanced = find.text('高级设置（可选）');
    await tester.ensureVisible(advanced);
    await tester.pumpAndSettle();
    await tester.tap(advanced);
    await tester.pumpAndSettle();
    final fields = tester
        .widgetList<TextField>(find.descendant(
            of: find.byType(BottomSheet), matching: find.byType(TextField)))
        .toList();
    // Member name, role definition, model ID, override Base URL,
    // override API Key.
    expect(fields.length, 5);
    for (final field in fields) {
      expect(field.keyboardType,
          anyOf(TextInputType.text, TextInputType.multiline));
      expect(field.enableSuggestions, isNot(isFalse));
      expect(field.autocorrect, isNot(isFalse));
      expect(field.obscureText, isFalse);
      expect(field.enableInteractiveSelection, isNot(isFalse));
    }
  });

  testWidgets(
      'vendor preset fills URL, name and default model; only Key needed to save',
      (tester) async {
    await _openAddProfileEditor(tester);
    final dropdown = tester.widget<DropdownButton<String>>(find.descendant(
        of: find.byType(DropdownButtonFormField<String>),
        matching: find.byType(DropdownButton<String>)));
    expect(dropdown.items!.map((item) => item.value).toList(), [
      'dl.new',
      'DeepSeek 官方',
      'GLM 智谱',
      'Kimi 月之暗面',
      'OpenRouter',
      'Groq',
      'SiliconFlow 硅基流动',
      'AMD Token Factory',
      'OpenAI',
      '通义千问',
      '自定义',
    ]);
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('DeepSeek 官方').last);
    await tester.pumpAndSettle();
    final fields = _editorFields(tester);
    expect(fields.length, 3);
    expect(fields[0].controller!.text, 'DeepSeek 官方');
    expect(fields[1].controller!.text, 'https://api.deepseek.com/v1');
    expect(fields[2].controller!.text, isEmpty);
    expect(find.text('默认模型：deepseek-chat（测试连接拉取模型后可改选）'), findsOneWidget);
    final saveButton = find.widgetWithText(FilledButton, '保存 API 配置');
    expect(tester.widget<FilledButton>(saveButton).onPressed, isNull);
    await tester.enterText(
        find
            .descendant(
                of: find.byType(BottomSheet), matching: find.byType(TextField))
            .at(2),
        'test-key');
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(saveButton).onPressed, isNotNull);
    await tester.ensureVisible(saveButton);
    await tester.pumpAndSettle();
    await tester.tap(saveButton);
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    final prefs = await SharedPreferences.getInstance();
    final saved = jsonDecode(prefs.getString('model_office.api_profiles.v1')!)
        as List<dynamic>;
    expect(saved.length, 1);
    final profile = saved.single as Map<String, dynamic>;
    expect(profile['name'], 'DeepSeek 官方');
    expect(profile['vendor'], 'DeepSeek 官方');
    expect(profile['baseUrl'], 'https://api.deepseek.com/v1');
    expect(profile['defaultModel'], 'deepseek-chat');
  });

  testWidgets(
      'dl.new preset fills its URL and default model, '
      'preset without default clears it', (tester) async {
    await _openAddProfileEditor(tester);
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    final dlNew = find.text('dl.new').last;
    await tester.ensureVisible(dlNew);
    await tester.pumpAndSettle();
    await tester.tap(dlNew);
    await tester.pumpAndSettle();
    var fields = _editorFields(tester);
    expect(fields[0].controller!.text, 'dl.new');
    expect(fields[1].controller!.text, 'https://api.dl.new/v1');
    expect(find.text('默认模型：deepseek/deepseek-v4.1-flash-1214（测试连接拉取模型后可改选）'),
        findsOneWidget);
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    final openAi = find.text('OpenAI').last;
    await tester.ensureVisible(openAi);
    await tester.pumpAndSettle();
    await tester.tap(openAi);
    await tester.pumpAndSettle();
    fields = _editorFields(tester);
    // Name was already filled, so it is kept; URL switches and the preset
    // default model is cleared because OpenAI has none.
    expect(fields[0].controller!.text, 'dl.new');
    expect(fields[1].controller!.text, 'https://api.openai.com/v1');
    expect(find.textContaining('默认模型：'), findsNothing);
  });

  const legacyVendors = {
    '硅基流动': 'SiliconFlow 硅基流动',
    '智谱 AI': 'GLM 智谱',
    'DeepSeek': 'DeepSeek 官方',
    'OpenAI 兼容接口': '自定义',
  };
  for (final entry in legacyVendors.entries) {
    testWidgets(
        'legacy vendor ${entry.key} normalizes to ${entry.value} '
        'when editing an old profile', (tester) async {
      SharedPreferences.setMockInitialValues({
        'model_office.api_profiles.v1': jsonEncode([
          {
            'id': 'legacy-1',
            'name': '旧配置',
            'vendor': entry.key,
            'baseUrl': 'https://example.com/v1',
            'availableModels': <String>[],
            'defaultModel': null,
          }
        ]),
      });
      await _openMemberManagement(tester);
      final card = find.text('旧配置');
      await tester.ensureVisible(card);
      await tester.pumpAndSettle();
      await tester.tap(card);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final dropdown = tester.widget<DropdownButtonFormField<String>>(find
          .descendant(
              of: find.byType(BottomSheet),
              matching: find.byType(DropdownButtonFormField<String>))
          .first);
      expect(dropdown.initialValue, entry.value);
      // The stored Base URL is preserved, not overwritten by the preset.
      expect(
          _editorFields(tester)[1].controller!.text, 'https://example.com/v1');
    });
  }
}
