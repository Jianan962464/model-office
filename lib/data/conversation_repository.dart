import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'storage_guard.dart';

enum ConversationType { single, group }

/// One attachment on a user message. Images live as files in the app
/// documents directory ([path] only, never base64 in SharedPreferences);
/// text files keep their (capped) content inline.
class ChatAttachment {
  const ChatAttachment({
    required this.name,
    required this.mime,
    required this.isImage,
    this.path,
    this.textContent,
  });

  final String name;
  final String mime;
  final bool isImage;
  final String? path;
  final String? textContent;

  Map<String, Object?> toJson() => {
        'name': name,
        'mime': mime,
        'isImage': isImage,
        if (path != null) 'path': path,
        if (textContent != null) 'textContent': textContent,
      };

  factory ChatAttachment.fromJson(Map<String, dynamic> json) => ChatAttachment(
        name: json['name'] as String? ?? '附件',
        mime: json['mime'] as String? ?? 'application/octet-stream',
        isImage: json['isImage'] as bool? ?? false,
        path: json['path'] as String?,
        textContent: json['textContent'] as String?,
      );
}

/// One message in a conversation. [senderId] is [ChatMessage.userSenderId]
/// for the user, otherwise the model member id. Sender name is snapshotted
/// so history stays readable after a member is renamed or deleted.
class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.senderId,
    required this.senderName,
    required this.content,
    required this.createdAtMillis,
    this.isError = false,
    this.isHostSummary = false,
    this.attachments = const [],
    this.quotedMessageId,
    this.quotedSenderId,
    this.quotedSenderName,
    this.quotedContent,
    this.searchSources = const [],
    this.searchContext,
  });

  static const userSenderId = 'user';

  final String id;
  final String senderId;
  final String senderName;
  final String content;
  final int createdAtMillis;

  /// A failed member reply, kept in history so the failure is visible and
  /// copyable instead of silently dropped. Excluded from model context.
  final bool isError;

  /// A host summary produced by one member over the group transcript.
  /// Original member messages are never replaced by it.
  final bool isHostSummary;

  final List<ChatAttachment> attachments;

  /// Quoted original message, snapshotted so the quote survives even if
  /// the original scrolls away. [quotedSenderName] is kept in sync with
  /// member renames by [ConversationRepository.syncMemberNames].
  final String? quotedMessageId;
  final String? quotedSenderId;
  final String? quotedSenderName;
  final String? quotedContent;

  /// Web-search sources shown under a search note message, each entry
  /// "标题\n链接". Empty for ordinary messages.
  final List<String> searchSources;

  /// Full search-result block fed to members as context (snippets
  /// included); the visible message content stays a short summary.
  final String? searchContext;

  bool get isUser => senderId == userSenderId;
  bool get hasQuote => quotedContent != null && quotedContent!.isNotEmpty;

  ChatMessage copyWith(
          {String? senderName,
          String? quotedSenderName,
          List<String>? searchSources,
          String? searchContext}) =>
      ChatMessage(
        id: id,
        senderId: senderId,
        senderName: senderName ?? this.senderName,
        content: content,
        createdAtMillis: createdAtMillis,
        isError: isError,
        isHostSummary: isHostSummary,
        attachments: attachments,
        quotedMessageId: quotedMessageId,
        quotedSenderId: quotedSenderId,
        quotedSenderName: quotedSenderName ?? this.quotedSenderName,
        quotedContent: quotedContent,
        searchSources: searchSources ?? this.searchSources,
        searchContext: searchContext ?? this.searchContext,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'senderId': senderId,
        'senderName': senderName,
        'content': content,
        'createdAtMillis': createdAtMillis,
        'isError': isError,
        'isHostSummary': isHostSummary,
        if (attachments.isNotEmpty)
          'attachments': attachments.map((a) => a.toJson()).toList(),
        if (quotedMessageId != null) 'quotedMessageId': quotedMessageId,
        if (quotedSenderId != null) 'quotedSenderId': quotedSenderId,
        if (quotedSenderName != null) 'quotedSenderName': quotedSenderName,
        if (quotedContent != null) 'quotedContent': quotedContent,
        if (searchSources.isNotEmpty) 'searchSources': searchSources,
        if (searchContext != null) 'searchContext': searchContext,
      };

  factory ChatMessage.fromJson(Map<String, dynamic> json) => ChatMessage(
        id: json['id'] as String,
        senderId: json['senderId'] as String,
        senderName: json['senderName'] as String? ?? '',
        content: json['content'] as String? ?? '',
        createdAtMillis: json['createdAtMillis'] as int? ?? 0,
        isError: json['isError'] as bool? ?? false,
        isHostSummary: json['isHostSummary'] as bool? ?? false,
        attachments: (json['attachments'] as List? ?? const [])
            .whereType<Map>()
            .map((item) =>
                ChatAttachment.fromJson(Map<String, dynamic>.from(item)))
            .toList(),
        quotedMessageId: json['quotedMessageId'] as String?,
        quotedSenderId: json['quotedSenderId'] as String?,
        quotedSenderName: json['quotedSenderName'] as String?,
        quotedContent: json['quotedContent'] as String?,
        searchSources:
            (json['searchSources'] as List?)?.whereType<String>().toList() ??
                const [],
        searchContext: json['searchContext'] as String?,
      );
}

class Conversation {
  const Conversation({
    required this.id,
    required this.type,
    required this.title,
    required this.memberIds,
    required this.messages,
    required this.createdAtMillis,
    required this.updatedAtMillis,
    this.memberRoles = const {},
    this.memberRoleDefinitions = const {},
    this.hostMemberId,
    this.hostSummaryEnabled = false,
    this.webSearchEnabled = false,
  });

  final String id;
  final ConversationType type;
  final String title;
  final List<String> memberIds;

  /// Per-group role names by member id (e.g. 主持人/审查员). Only applies
  /// inside this group; single-chat identity stays the member's own
  /// custom/model name. Absent/empty = show the member's display name.
  final Map<String, String> memberRoles;

  /// Per-group role definitions by member id (one-paragraph persona/
  /// duties). Sent as system prompt in this group, overriding the
  /// member's default definition. Empty = member default applies.
  final Map<String, String> memberRoleDefinitions;
  final String? hostMemberId;
  final bool hostSummaryEnabled;

  /// Group opt-in: search the web (Keenable) before members reply.
  final bool webSearchEnabled;
  final List<ChatMessage> messages;
  final int createdAtMillis;
  final int updatedAtMillis;

  bool get isGroup => type == ConversationType.group;
  ChatMessage? get lastMessage => messages.isEmpty ? null : messages.last;

  Conversation copyWith({
    String? title,
    List<String>? memberIds,
    List<ChatMessage>? messages,
    int? updatedAtMillis,
    Map<String, String>? memberRoles,
    Map<String, String>? memberRoleDefinitions,
    String? hostMemberId,
    bool clearHostMember = false,
    bool? hostSummaryEnabled,
    bool? webSearchEnabled,
  }) =>
      Conversation(
        id: id,
        type: type,
        title: title ?? this.title,
        memberIds: memberIds ?? this.memberIds,
        memberRoles: memberRoles ?? this.memberRoles,
        memberRoleDefinitions:
            memberRoleDefinitions ?? this.memberRoleDefinitions,
        hostMemberId:
            clearHostMember ? null : hostMemberId ?? this.hostMemberId,
        hostSummaryEnabled: hostSummaryEnabled ?? this.hostSummaryEnabled,
        webSearchEnabled: webSearchEnabled ?? this.webSearchEnabled,
        messages: messages ?? this.messages,
        createdAtMillis: createdAtMillis,
        updatedAtMillis: updatedAtMillis ?? this.updatedAtMillis,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'type': type.name,
        'title': title,
        'memberIds': memberIds,
        if (memberRoles.isNotEmpty) 'memberRoles': memberRoles,
        if (memberRoleDefinitions.isNotEmpty)
          'memberRoleDefinitions': memberRoleDefinitions,
        if (hostMemberId != null) 'hostMemberId': hostMemberId,
        'hostSummaryEnabled': hostSummaryEnabled,
        'webSearchEnabled': webSearchEnabled,
        'messages': messages.map((item) => item.toJson()).toList(),
        'createdAtMillis': createdAtMillis,
        'updatedAtMillis': updatedAtMillis,
      };

  factory Conversation.fromJson(Map<String, dynamic> json) => Conversation(
        id: json['id'] as String,
        type: ConversationType.values.firstWhere(
          (value) => value.name == json['type'],
          orElse: () => ConversationType.single,
        ),
        title: json['title'] as String? ?? '',
        memberIds: (json['memberIds'] as List?)?.whereType<String>().toList() ??
            const [],
        memberRoles: (json['memberRoles'] as Map?)
                ?.map((k, v) => MapEntry(k.toString(), v.toString())) ??
            const {},
        memberRoleDefinitions: (json['memberRoleDefinitions'] as Map?)
                ?.map((k, v) => MapEntry(k.toString(), v.toString())) ??
            const {},
        hostMemberId: json['hostMemberId'] as String?,
        hostSummaryEnabled: json['hostSummaryEnabled'] as bool? ?? false,
        webSearchEnabled: json['webSearchEnabled'] as bool? ?? false,
        messages: (json['messages'] as List? ?? const [])
            .whereType<Map>()
            .map(
                (item) => ChatMessage.fromJson(Map<String, dynamic>.from(item)))
            .toList(),
        createdAtMillis: json['createdAtMillis'] as int? ?? 0,
        updatedAtMillis: json['updatedAtMillis'] as int? ?? 0,
      );
}

class ConversationRepository {
  static const _storageKey = 'model_office.conversations.v1';

  /// Serializes read-modify-write cycles so parallel group replies
  /// appending at the same time cannot overwrite each other.
  static Future<void> _writeQueue = Future<void>.value();
  static int _idCounter = 0;

  static String newId(String prefix) =>
      '${prefix}_${DateTime.now().microsecondsSinceEpoch}_${_idCounter++}';

  Future<List<Conversation>> loadConversations() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_storageKey);
    if (raw == null || raw.isEmpty) return [];
    return decodeGuarded(prefs, _storageKey, raw, (raw) {
      final decoded = jsonDecode(raw);
      if (decoded is! List) {
        throw const FormatException('conversations payload is not a list');
      }
      final conversations = decoded
          .map((item) =>
              Conversation.fromJson(Map<String, dynamic>.from(item as Map)))
          .toList();
      conversations
          .sort((a, b) => b.updatedAtMillis.compareTo(a.updatedAtMillis));
      return conversations;
    });
  }

  Future<Conversation?> loadConversation(String conversationId) async {
    for (final conversation in await loadConversations()) {
      if (conversation.id == conversationId) return conversation;
    }
    return null;
  }

  static Zone? _queueZone;

  Future<T> _serialized<T>(Future<T> Function() operation) {
    // A queue chained in a dead zone (widget-test fake async) would
    // never drain; start fresh when the zone changes.
    if (!identical(_queueZone, Zone.current)) {
      _queueZone = Zone.current;
      _writeQueue = Future<void>.value();
    }
    final result = _writeQueue.then((_) => operation());
    _writeQueue = result.then((_) {}, onError: (Object _) {});
    return result;
  }

  Future<void> _persist(List<Conversation> conversations) async {
    final prefs = await SharedPreferences.getInstance();
    await persistGuarded(prefs, _storageKey,
        jsonEncode(conversations.map((c) => c.toJson()).toList()));
  }

  /// The one persistent single chat for a member: returns the existing
  /// conversation when there is one, otherwise creates it. A member never
  /// gets a second single chat.
  Future<Conversation> ensureSingleChat({
    required String memberId,
    required String memberName,
  }) =>
      _serialized(() async {
        final conversations = await loadConversations();
        for (final conversation in conversations) {
          if (conversation.type == ConversationType.single &&
              conversation.memberIds.length == 1 &&
              conversation.memberIds.single == memberId) {
            if (conversation.title == memberName) return conversation;
            // Member renamed since the chat was created: retitle so the
            // list and chat header never show a stale name.
            final retitled = conversation.copyWith(title: memberName);
            await _persist(conversations
                .map((c) => c.id == retitled.id ? retitled : c)
                .toList());
            return retitled;
          }
        }
        final now = DateTime.now().millisecondsSinceEpoch;
        final created = Conversation(
          id: newId('single'),
          type: ConversationType.single,
          title: memberName,
          memberIds: [memberId],
          messages: const [],
          createdAtMillis: now,
          updatedAtMillis: now,
        );
        await _persist([created, ...conversations]);
        return created;
      });

  Future<Conversation> createGroup({
    required String title,
    required List<String> memberIds,
    Map<String, String> memberRoles = const {},
    Map<String, String> memberRoleDefinitions = const {},
  }) =>
      _serialized(() async {
        final conversations = await loadConversations();
        final now = DateTime.now().millisecondsSinceEpoch;
        final created = Conversation(
          id: newId('group'),
          type: ConversationType.group,
          title: title,
          memberIds: List.of(memberIds),
          memberRoles: {
            for (final e in memberRoles.entries)
              if (e.value.trim().isNotEmpty) e.key: e.value.trim()
          },
          memberRoleDefinitions: {
            for (final e in memberRoleDefinitions.entries)
              if (e.value.trim().isNotEmpty) e.key: e.value.trim()
          },
          messages: const [],
          createdAtMillis: now,
          updatedAtMillis: now,
        );
        await _persist([created, ...conversations]);
        return created;
      });

  /// Sets per-group role names; empty values clear that member's role.
  /// Sender names in history follow the new role/display name.
  Future<Conversation?> updateGroupRoles(
          String conversationId, Map<String, String> roles,
          {Map<String, String>? definitions}) =>
      _serialized(() async {
        final conversations = await loadConversations();
        Conversation? updated;
        final next = conversations.map((conversation) {
          if (conversation.id != conversationId) return conversation;
          final cleaned = {
            for (final e in roles.entries)
              if (e.value.trim().isNotEmpty) e.key: e.value.trim()
          };
          updated = conversation.copyWith(
            memberRoles: cleaned,
            memberRoleDefinitions: definitions == null
                ? null
                : {
                    for (final e in definitions.entries)
                      if (e.value.trim().isNotEmpty) e.key: e.value.trim()
                  },
          );
          return updated!;
        }).toList();
        if (updated == null) return null;
        await _persist(next);
        return updated;
      });

  /// Appends one message and returns the updated conversation, or null
  /// when the conversation no longer exists.
  Future<Conversation?> appendMessage(
          String conversationId, ChatMessage message) =>
      _serialized(() async {
        final conversations = await loadConversations();
        Conversation? updated;
        final next = conversations.map((conversation) {
          if (conversation.id != conversationId) return conversation;
          updated = conversation.copyWith(
            messages: [...conversation.messages, message],
            updatedAtMillis: message.createdAtMillis,
          );
          return updated!;
        }).toList();
        if (updated == null) return null;
        await _persist(next);
        return updated;
      });

  Future<Conversation?> clearMessages(String conversationId) =>
      _serialized(() async {
        final conversations = await loadConversations();
        Conversation? updated;
        final next = conversations.map((c) {
          if (c.id != conversationId) return c;
          updated = c.copyWith(
              messages: const [],
              updatedAtMillis: DateTime.now().millisecondsSinceEpoch);
          return updated!;
        }).toList();
        if (updated == null) return null;
        await _persist(next);
        return updated;
      });

  Future<Conversation?> updateHostSettings(String conversationId,
          {String? hostMemberId, bool? hostSummaryEnabled}) =>
      _serialized(() async {
        final conversations = await loadConversations();
        Conversation? updated;
        final next = conversations.map((c) {
          if (c.id != conversationId) return c;
          updated = c.copyWith(
            hostMemberId: hostMemberId,
            clearHostMember: hostMemberId == null,
            hostSummaryEnabled: hostSummaryEnabled,
          );
          return updated!;
        }).toList();
        if (updated == null) return null;
        await _persist(next);
        return updated;
      });

  Future<Conversation?> updateWebSearch(String conversationId, bool enabled) =>
      _serialized(() async {
        final conversations = await loadConversations();
        Conversation? updated;
        final next = conversations.map((c) {
          if (c.id != conversationId) return c;
          updated = c.copyWith(webSearchEnabled: enabled);
          return updated!;
        }).toList();
        if (updated == null) return null;
        await _persist(next);
        return updated;
      });

  Future<void> deleteConversation(String conversationId) =>
      _serialized(() async {
        final conversations = await loadConversations();
        await _persist(
            conversations.where((c) => c.id != conversationId).toList());
      });

  /// Rename sync + legacy self-heal. Given current member names by id,
  /// fixes every stored copy of a member name: single-chat titles, group
  /// titles that still contain the old name (derived from message sender
  /// snapshots), message sender names and quoted sender names. Persists
  /// when anything changed and returns the healed conversations, so any
  /// page loading through here shows current names immediately — a
  /// member renamed in settings no longer leaves a stale single chat
  /// titled with the old name.
  Future<List<Conversation>> syncMemberNames(Map<String, String> namesById) =>
      _serialized(() async {
        final conversations = await loadConversations();
        if (namesById.isEmpty) return conversations;
        var changed = false;
        final next = conversations.map((conversation) {
          var title = conversation.title;
          if (conversation.type == ConversationType.single &&
              conversation.memberIds.length == 1) {
            final current = namesById[conversation.memberIds.single];
            if (current != null && current != title) title = current;
          } else if (conversation.isGroup) {
            // Auto-named groups embed member names in the title; swap any
            // old name (from sender snapshots) for the current one.
            for (final message in conversation.messages) {
              final current = namesById[message.senderId];
              if (current != null &&
                  message.senderName.isNotEmpty &&
                  message.senderName != current &&
                  title.contains(message.senderName)) {
                title = title.replaceAll(message.senderName, current);
              }
            }
          }
          String? effectiveName(String? memberId) {
            if (memberId == null) return null;
            final role = conversation.memberRoles[memberId]?.trim();
            if (conversation.isGroup && role != null && role.isNotEmpty) {
              return role;
            }
            return namesById[memberId];
          }

          final messages = conversation.messages.map((message) {
            final sender = effectiveName(message.senderId);
            final quoted = effectiveName(message.quotedSenderId);
            if ((sender == null || sender == message.senderName) &&
                (quoted == null || quoted == message.quotedSenderName)) {
              return message;
            }
            return message.copyWith(
                senderName: sender, quotedSenderName: quoted);
          }).toList();
          final messagesChanged = !identical(messages, conversation.messages) &&
              List.generate(messages.length, (i) => i).any(
                  (i) => !identical(messages[i], conversation.messages[i]));
          if (title == conversation.title && !messagesChanged) {
            return conversation;
          }
          changed = true;
          return conversation.copyWith(title: title, messages: messages);
        }).toList();
        if (changed) await _persist(next);
        return next;
      });

  /// Member cleanup: the member's single chat is deleted and the member is
  /// removed from every group roster. Group history keeps the sender name
  /// snapshot, so past replies stay attributed.
  Future<void> deleteForMember(String memberId) => _serialized(() async {
        final conversations = await loadConversations();
        final next = <Conversation>[];
        for (final conversation in conversations) {
          if (conversation.type == ConversationType.single &&
              conversation.memberIds.contains(memberId)) {
            continue;
          }
          if (conversation.isGroup &&
              conversation.memberIds.contains(memberId)) {
            next.add(conversation.copyWith(
              memberIds:
                  conversation.memberIds.where((id) => id != memberId).toList(),
            ));
          } else {
            next.add(conversation);
          }
        }
        await _persist(next);
      });
}
