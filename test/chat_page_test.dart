import 'dart:convert';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:model_office/data/conversation_repository.dart';
import 'package:model_office/data/model_member_repository.dart';
import 'package:model_office/features/conversations/chat_page.dart';
import 'package:model_office/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _members = [
  ModelMemberConfig(
      id: 'm1',
      name: '甲',
      modelId: 'model-a',
      apiProfileId: 'p1',
      apiProfileName: '主配置'),
  ModelMemberConfig(
      id: 'm2',
      name: '乙',
      modelId: 'model-b',
      apiProfileId: 'p1',
      apiProfileName: '主配置'),
];

void _seedMembers() {
  SharedPreferences.setMockInitialValues({
    'model_office.model_members.v1':
        jsonEncode(_members.map((m) => m.toJson()).toList()),
    'model_office.api_profiles.v1': jsonEncode([
      {
        'id': 'p1',
        'name': '主配置',
        'vendor': '自定义',
        'baseUrl': 'https://example.com/v1',
        'availableModels': ['model-a', 'model-b'],
        'defaultModel': 'model-a',
      }
    ]),
  });
  FlutterSecureStorage.setMockInitialValues({});
}

Future<void> _send(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(TextField).last, text);
  await tester.pump();
  await tester.tap(find.byIcon(CupertinoIcons.arrow_up));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  setUp(_seedMembers);

  testWidgets('single chat sends with history context and persists',
      (tester) async {
    final repository = ConversationRepository();
    final conversation =
        await repository.ensureSingleChat(memberId: 'm1', memberName: '甲');
    final captured = <List<Map<String, Object?>>>[];
    await tester.pumpWidget(MaterialApp(
      home: ChatPage(
        conversationId: conversation.id,
        replyFn: (member, messages, {onDelta, onFallback}) async {
          captured.add(messages);
          return '${member.name}的回复${captured.length}';
        },
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('开始和 甲 对话'), findsOneWidget);

    // Chat input keeps the ordinary keyboard: no secure-keyboard triggers.
    final field = tester.widget<TextField>(find.byType(TextField).last);
    expect(field.obscureText, isFalse);
    expect(field.autocorrect, isNot(isFalse));
    expect(field.enableSuggestions, isNot(isFalse));

    await _send(tester, '第一问');
    expect(find.text('第一问'), findsOneWidget);
    expect(find.text('甲的回复1'), findsOneWidget);

    await _send(tester, '第二问');
    expect(find.text('甲的回复2'), findsOneWidget);
    // Second turn carries the first exchange as context.
    final secondContext = captured[1].map((m) => m['content']).join('\n');
    expect(secondContext, contains('第一问'));
    expect(secondContext, contains('甲的回复1'));
    expect(secondContext, contains('第二问'));

    final persisted = await repository.loadConversation(conversation.id);
    expect(persisted!.messages.map((m) => m.content),
        ['第一问', '甲的回复1', '第二问', '甲的回复2']);
  });

  testWidgets('group @ replies only from mentioned member, no @ all reply',
      (tester) async {
    final repository = ConversationRepository();
    final group =
        await repository.createGroup(title: '讨论组', memberIds: ['m1', 'm2']);
    final called = <String>[];
    await tester.pumpWidget(MaterialApp(
      home: ChatPage(
        conversationId: group.id,
        replyFn: (member, messages, {onDelta, onFallback}) async {
          called.add(member.name);
          return '${member.name}的意见';
        },
      ),
    ));
    await tester.pumpAndSettle();

    await _send(tester, '@乙 你怎么看');
    expect(called, ['乙']);
    expect(find.text('乙的意见'), findsOneWidget);
    expect(find.text('甲的意见'), findsNothing);

    called.clear();
    await _send(tester, '大家都说说');
    expect(called.toSet(), {'甲', '乙'});
    expect(find.text('甲的意见'), findsOneWidget);
  });

  testWidgets('host summary appends without replacing original replies',
      (tester) async {
    final repository = ConversationRepository();
    final group =
        await repository.createGroup(title: '讨论组', memberIds: ['m1', 'm2']);
    await tester.pumpWidget(MaterialApp(
      home: ChatPage(
        conversationId: group.id,
        replyFn: (member, messages, {onDelta, onFallback}) async {
          final last = messages.last['content'] ?? '';
          if (last.toString().contains('主持人总结')) return '共识：先做小范围验证。';
          return '${member.name}的原始意见';
        },
      ),
    ));
    await tester.pumpAndSettle();
    await _send(tester, '讨论一下');
    expect(find.text('甲的原始意见'), findsOneWidget);
    expect(find.text('乙的原始意见'), findsOneWidget);

    await tester.tap(find.byIcon(CupertinoIcons.doc_text));
    await tester.pumpAndSettle();
    expect(find.text('选择主持人'), findsOneWidget);
    await tester.tap(find.text('甲').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('主持人总结 · 甲'), findsOneWidget);
    expect(find.text('共识：先做小范围验证。'), findsOneWidget);
    // Originals remain.
    expect(find.text('甲的原始意见'), findsOneWidget);
    expect(find.text('乙的原始意见'), findsOneWidget);
    final persisted = await repository.loadConversation(group.id);
    expect(persisted!.messages.last.isHostSummary, isTrue);
  });

  testWidgets('failed reply becomes a visible persisted error bubble',
      (tester) async {
    final repository = ConversationRepository();
    final conversation =
        await repository.ensureSingleChat(memberId: 'm1', memberName: '甲');
    await tester.pumpWidget(MaterialApp(
      home: ChatPage(
        conversationId: conversation.id,
        replyFn: (member, messages, {onDelta, onFallback}) async =>
            throw Exception('供应商超时 detail-123'),
      ),
    ));
    await tester.pumpAndSettle();
    await _send(tester, '在吗');
    expect(find.textContaining('回复失败'), findsWidgets);
    expect(find.textContaining('detail-123'), findsOneWidget);
    final persisted = await repository.loadConversation(conversation.id);
    expect(persisted!.messages.last.isError, isTrue);
  });

  testWidgets('member card chat button opens the member single chat',
      (tester) async {
    await tester.pumpWidget(const ModelOfficeApp());
    await tester.tap(find.byIcon(Icons.settings_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.text('成员管理'));
    await tester.pumpAndSettle();
    final chatButton = find.byIcon(CupertinoIcons.chat_bubble_2).first;
    await tester.ensureVisible(chatButton);
    await tester.tap(chatButton);
    await tester.pumpAndSettle();
    expect(find.text('开始和 甲 对话'), findsOneWidget);
    expect(find.text('model-a · 主配置'), findsOneWidget);
  });

  testWidgets('member edit reuses the editor and keeps the member id',
      (tester) async {
    await tester.pumpWidget(const ModelOfficeApp());
    await tester.tap(find.byIcon(Icons.settings_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.text('成员管理'));
    await tester.pumpAndSettle();
    final editButton = find.byIcon(CupertinoIcons.pencil).first;
    await tester.ensureVisible(editButton);
    await tester.tap(editButton);
    await tester.pumpAndSettle();
    expect(find.text('编辑模型成员'), findsOneWidget);

    final nameField = find
        .descendant(
            of: find.byType(BottomSheet), matching: find.byType(TextField))
        .first;
    expect(tester.widget<TextField>(nameField).controller!.text, '甲');
    await tester.enterText(nameField, '甲改名');
    await tester.pumpAndSettle();
    final save = find.widgetWithText(FilledButton, '保存修改');
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();
    // Name-only edit saves without forcing a model retest.
    expect(tester.widget<FilledButton>(save).onPressed, isNotNull);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.text('甲改名'), findsWidgets);

    final members = await ModelMemberRepository().loadMembers();
    expect(members.firstWhere((m) => m.id == 'm1').name, '甲改名');
  });

  testWidgets('conversations tab lists members, counts and search filter',
      (tester) async {
    final repository = ConversationRepository();
    final group =
        await repository.createGroup(title: '讨论组', memberIds: ['m1', 'm2']);
    await repository.appendMessage(
        group.id,
        const ChatMessage(
            id: 'x1',
            senderId: 'm1',
            senderName: '甲',
            content: '群里第一条',
            createdAtMillis: 1000));
    await tester.pumpWidget(const ModelOfficeApp());
    await tester.tap(find.text('会话').last);
    await tester.pumpAndSettle();
    expect(find.text('全部 1'), findsOneWidget);
    expect(find.text('群聊 1'), findsOneWidget);
    expect(find.text('单聊 0'), findsOneWidget);
    expect(find.text('讨论组'), findsOneWidget);
    expect(find.textContaining('群里第一条'), findsOneWidget);
    // Members without a single chat are offered as entries.
    expect(find.text('开始单聊'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, '不存在的词');
    await tester.pumpAndSettle();
    expect(find.text('没有找到匹配会话'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, '讨论');
    await tester.pumpAndSettle();
    expect(find.text('讨论组'), findsOneWidget);
  });

  test('attachments persist and build multimodal context', () async {
    final repository = ConversationRepository();
    final conversation =
        await repository.ensureSingleChat(memberId: 'm1', memberName: '甲');
    await repository.appendMessage(
        conversation.id,
        const ChatMessage(
          id: 'a1',
          senderId: ChatMessage.userSenderId,
          senderName: '我',
          content: '看这个文件',
          createdAtMillis: 2000,
          attachments: [
            ChatAttachment(
                name: 'notes.md',
                mime: 'text/markdown',
                isImage: false,
                textContent: '文件正文'),
            ChatAttachment(
                name: 'lost.jpg',
                mime: 'image/jpeg',
                isImage: true,
                path: '/nonexistent/lost.jpg'),
          ],
        ));
    final loaded = await repository.loadConversation(conversation.id);
    expect(loaded!.messages.single.attachments.length, 2);
    expect(loaded.messages.single.attachments.first.textContent, '文件正文');
    final context = buildChatContext(
        conversation: loaded, member: _members.first, roster: _members);
    final userContent = context.last['content'];
    expect(userContent, isA<List>());
    final parts = (userContent as List).cast<Map<String, Object?>>();
    expect(parts.first['text'], contains('【附件文件：notes.md】'));
    expect(parts.first['text'], contains('文件正文'));
    expect(parts.last['text'], contains('已丢失'));
  });

  test('chat context carries quoted original with attribution', () {
    const conversation = Conversation(
      id: 'c1',
      type: ConversationType.group,
      title: '001、002',
      memberIds: ['m1', 'm2'],
      messages: [
        ChatMessage(
            id: 'u1',
            senderId: ChatMessage.userSenderId,
            senderName: '我',
            content: '@乙 你怎么看',
            createdAtMillis: 1000,
            quotedMessageId: 'orig',
            quotedSenderId: 'm1',
            quotedSenderName: '甲',
            quotedContent: '甲的原话'),
      ],
      createdAtMillis: 1,
      updatedAtMillis: 1000,
    );
    final context = buildChatContext(
        conversation: conversation, member: _members[1], roster: _members);
    expect(context.last['content'], contains('引用 甲 的原话'));
    expect(context.last['content'], contains('甲的原话'));
    expect(context.last['content'], contains('@乙 你怎么看'));
  });

  test('display name falls back to model, group role wins, @ by role', () {
    const unnamed = ModelMemberConfig(
        id: 'm9',
        name: '',
        modelId: 'Qwen3.8-27B',
        apiProfileId: 'p1',
        apiProfileName: 'AMD');
    expect(unnamed.displayName, 'Qwen3.8-27B');
    const group = Conversation(
      id: 'g1',
      type: ConversationType.group,
      title: '讨论组',
      memberIds: ['m1', 'm2'],
      memberRoles: {'m1': '主持人'},
      messages: [],
      createdAtMillis: 1,
      updatedAtMillis: 1,
    );
    expect(conversationDisplayName(group, _members.first), '主持人');
    expect(conversationDisplayName(group, _members[1]), '乙');
    const single = Conversation(
      id: 's1',
      type: ConversationType.single,
      title: '甲',
      memberIds: ['m1'],
      memberRoles: {'m1': '主持人'},
      messages: [],
      createdAtMillis: 1,
      updatedAtMillis: 1,
    );
    // Roles never leak into single chat.
    expect(conversationDisplayName(single, _members.first), '甲');
    expect(
        mentionedMembers('@主持人 总结一下', _members, roles: group.memberRoles)
            .single
            .id,
        'm1');
  });

  testWidgets('long press any message opens reply/copy/select/share menu',
      (tester) async {
    final repository = ConversationRepository();
    final conversation =
        await repository.ensureSingleChat(memberId: 'm1', memberName: '甲');
    await tester.pumpWidget(MaterialApp(
      home: ChatPage(
        conversationId: conversation.id,
        replyFn: (member, messages, {onDelta, onFallback}) async => '成员回复内容',
      ),
    ));
    await tester.pumpAndSettle();
    await _send(tester, '我的消息');

    // Own message long-press: menu, not direct copy.
    await tester.longPress(find.text('我的消息'));
    await tester.pumpAndSettle();
    for (final label in ['回复', '复制', '选择', '分享']) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    await tester.tap(find.text('回复'));
    await tester.pumpAndSettle();
    expect(find.textContaining('引用 我'), findsOneWidget);

    // Member message long-press: same menu; 选择 opens selection sheet.
    await tester.longPress(find.text('成员回复内容'));
    await tester.pumpAndSettle();
    expect(find.text('回复'), findsOneWidget);
    await tester.tap(find.text('选择'));
    await tester.pumpAndSettle();
    expect(find.byType(SelectableText), findsOneWidget);
    expect(find.text('成员回复内容'), findsWidgets);
  });

  test('role definition enters system prompt, group overrides default', () {
    const member = ModelMemberConfig(
        id: 'm1',
        name: '甲',
        modelId: 'model-a',
        apiProfileId: 'p1',
        apiProfileName: '主配置',
        roleDefinition: '默认人设：严谨审查员');
    const single = Conversation(
      id: 's1',
      type: ConversationType.single,
      title: '甲',
      memberIds: ['m1'],
      messages: [],
      createdAtMillis: 1,
      updatedAtMillis: 1,
    );
    final singleCtx = buildChatContext(
        conversation: single, member: member, roster: [member]);
    expect(singleCtx.first['content'], contains('默认人设：严谨审查员'));

    const group = Conversation(
      id: 'g1',
      type: ConversationType.group,
      title: '讨论组',
      memberIds: ['m1', 'm2'],
      memberRoles: {'m1': '主持人'},
      memberRoleDefinitions: {'m1': '群内人设：只汇总不表态'},
      messages: [],
      createdAtMillis: 1,
      updatedAtMillis: 1,
    );
    final groupCtx = buildChatContext(
        conversation: group, member: member, roster: [member, _members[1]]);
    expect(groupCtx.first['content'], contains('群内人设：只汇总不表态'));
    expect(groupCtx.first['content'], isNot(contains('默认人设')));

    // Legacy JSON without roleDefinition still loads.
    final legacy = ModelMemberConfig.fromJson({
      'id': 'x',
      'name': '旧成员',
      'modelId': 'm',
      'apiProfileId': 'p',
      'apiProfileName': '配置',
    });
    expect(legacy.roleDefinition, '');
    final legacyGroup = Conversation.fromJson({
      'id': 'g',
      'type': 'group',
      'title': '旧群',
      'memberIds': ['m1'],
      'messages': [],
      'createdAtMillis': 1,
      'updatedAtMillis': 1,
    });
    expect(legacyGroup.memberRoleDefinitions, isEmpty);
  });
}
