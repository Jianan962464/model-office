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
}
