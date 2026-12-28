import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:model_office/data/conversation_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  ChatMessage message(String senderId, String content, int at) => ChatMessage(
        id: ConversationRepository.newId('msg'),
        senderId: senderId,
        senderName: senderId == ChatMessage.userSenderId ? '我' : senderId,
        content: content,
        createdAtMillis: at,
      );

  test('single chat is unique per member and persists across instances',
      () async {
    final repository = ConversationRepository();
    final first =
        await repository.ensureSingleChat(memberId: 'm1', memberName: '研究员');
    final again =
        await repository.ensureSingleChat(memberId: 'm1', memberName: '研究员');
    final other =
        await repository.ensureSingleChat(memberId: 'm2', memberName: '审查员');
    expect(again.id, first.id);
    expect(other.id, isNot(first.id));

    await repository.appendMessage(
        first.id, message(ChatMessage.userSenderId, '你好', 1000));
    await repository.appendMessage(first.id, message('m1', '你好，有什么事？', 2000));

    final reloaded = await ConversationRepository().loadConversation(first.id);
    expect(reloaded, isNotNull);
    expect(reloaded!.type, ConversationType.single);
    expect(reloaded.memberIds, ['m1']);
    expect(reloaded.messages.map((m) => m.content), ['你好', '你好，有什么事？']);
    expect(reloaded.updatedAtMillis, 2000);
    expect(reloaded.lastMessage!.senderId, 'm1');
  });

  test('group chat keeps its roster and parallel appends never lose messages',
      () async {
    final repository = ConversationRepository();
    final group = await repository
        .createGroup(title: '讨论组', memberIds: ['m1', 'm2', 'm3']);
    expect(group.isGroup, isTrue);
    expect(group.memberIds, ['m1', 'm2', 'm3']);

    // Parallel member replies append through the serialized queue.
    await Future.wait([
      repository.appendMessage(group.id, message('m1', '一', 1000)),
      repository.appendMessage(group.id, message('m2', '二', 1001)),
      repository.appendMessage(group.id, message('m3', '三', 1002)),
    ]);

    final reloaded = await ConversationRepository().loadConversation(group.id);
    expect(reloaded!.messages.map((m) => m.content).toSet(), {'一', '二', '三'});
    expect(reloaded.messages, hasLength(3));
  });

  test('error and host summary flags survive persistence', () async {
    final repository = ConversationRepository();
    final group =
        await repository.createGroup(title: '组', memberIds: ['m1', 'm2']);
    await repository.appendMessage(
        group.id,
        const ChatMessage(
            id: 'e1',
            senderId: 'm1',
            senderName: '甲',
            content: '回复失败：超时',
            createdAtMillis: 1000,
            isError: true));
    await repository.appendMessage(
        group.id,
        const ChatMessage(
            id: 's1',
            senderId: 'm2',
            senderName: '乙',
            content: '共识如下',
            createdAtMillis: 2000,
            isHostSummary: true));

    final reloaded = await repository.loadConversation(group.id);
    expect(reloaded!.messages[0].isError, isTrue);
    expect(reloaded.messages[1].isHostSummary, isTrue);
  });

  test('deleting a member removes the single chat and strips group roster',
      () async {
    final repository = ConversationRepository();
    final single =
        await repository.ensureSingleChat(memberId: 'm1', memberName: '甲');
    final group =
        await repository.createGroup(title: '组', memberIds: ['m1', 'm2']);
    await repository.appendMessage(group.id, message('m1', '历史发言', 1000));

    await repository.deleteForMember('m1');

    expect(await repository.loadConversation(single.id), isNull);
    final reloadedGroup = await repository.loadConversation(group.id);
    expect(reloadedGroup!.memberIds, ['m2']);
    // Group history keeps the deleted member's attributed message.
    expect(reloadedGroup.messages.single.content, '历史发言');
  });

  test('conversations load newest first and delete removes only one', () async {
    final repository = ConversationRepository();
    final a =
        await repository.ensureSingleChat(memberId: 'm1', memberName: '甲');
    final b = await repository.createGroup(title: '组', memberIds: ['m1', 'm2']);
    await repository.appendMessage(a.id,
        message('m1', '新消息', DateTime.now().millisecondsSinceEpoch + 100000));

    var all = await repository.loadConversations();
    expect(all.first.id, a.id);

    await repository.deleteConversation(a.id);
    all = await repository.loadConversations();
    expect(all.map((c) => c.id), [b.id]);
  });

  test('rename sync heals stale single title, group title and sender names',
      () async {
    final repository = ConversationRepository();
    final single = await repository.ensureSingleChat(
        memberId: 'm1', memberName: '研究院');
    await repository.appendMessage(
        single.id,
        const ChatMessage(
            id: 's1',
            senderId: 'm1',
            senderName: '研究院',
            content: '你好',
            createdAtMillis: 1000));
    final group = await repository.createGroup(
        title: '研究院、002', memberIds: ['m1', 'm2']);
    await repository.appendMessage(
        group.id,
        const ChatMessage(
            id: 'g1',
            senderId: 'm1',
            senderName: '研究院',
            content: '群里好',
            createdAtMillis: 1001,
            quotedSenderId: 'm1',
            quotedSenderName: '研究院',
            quotedContent: '你好'));

    // Legacy data + member renamed in settings: loading through sync
    // must heal without deleting the conversation.
    final healed =
        await repository.syncMemberNames({'m1': '001', 'm2': '002'});
    final healedSingle = healed.firstWhere((c) => c.id == single.id);
    final healedGroup = healed.firstWhere((c) => c.id == group.id);
    expect(healedSingle.title, '001');
    expect(healedSingle.messages.single.senderName, '001');
    expect(healedGroup.title, '001、002');
    expect(healedGroup.messages.single.senderName, '001');
    expect(healedGroup.messages.single.quotedSenderName, '001');

    // Persisted, not just in memory.
    final reloaded = await ConversationRepository().loadConversation(single.id);
    expect(reloaded!.title, '001');
    expect(reloaded.messages.single.content, '你好');
  });

  test('quote fields persist across instances', () async {
    final repository = ConversationRepository();
    final single =
        await repository.ensureSingleChat(memberId: 'm1', memberName: '甲');
    await repository.appendMessage(
        single.id,
        const ChatMessage(
            id: 'q1',
            senderId: ChatMessage.userSenderId,
            senderName: '我',
            content: '同意这句',
            createdAtMillis: 1000,
            quotedMessageId: 'orig1',
            quotedSenderId: 'm1',
            quotedSenderName: '甲',
            quotedContent: '原话内容'));
    final reloaded = await ConversationRepository().loadConversation(single.id);
    final msg = reloaded!.messages.single;
    expect(msg.hasQuote, isTrue);
    expect(msg.quotedMessageId, 'orig1');
    expect(msg.quotedSenderName, '甲');
    expect(msg.quotedContent, '原话内容');
  });

  test('group roles persist and win over custom name in sync', () async {
    final repository = ConversationRepository();
    final group = await repository.createGroup(
        title: '讨论组',
        memberIds: ['m1', 'm2'],
        memberRoles: {'m1': '主持人', 'm2': '  '});
    expect(group.memberRoles, {'m1': '主持人'});
    await repository.appendMessage(
        group.id,
        const ChatMessage(
            id: 'r1',
            senderId: 'm1',
            senderName: '研究院',
            content: '开场',
            createdAtMillis: 1000));
    final healed =
        await repository.syncMemberNames({'m1': '001', 'm2': '002'});
    final healedGroup = healed.firstWhere((c) => c.id == group.id);
    // Role name stays in group history; custom rename does not overwrite.
    expect(healedGroup.messages.single.senderName, '主持人');
    final updated =
        await repository.updateGroupRoles(group.id, {'m1': '审查员'});
    expect(updated!.memberRoles, {'m1': '审查员'});
    final reloaded = await ConversationRepository().loadConversation(group.id);
    expect(reloaded!.memberRoles, {'m1': '审查员'});
  });
}
