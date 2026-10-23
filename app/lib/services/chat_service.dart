import 'package:uuid/uuid.dart';

import '../models/app_user.dart';
import '../models/chat_message.dart';
import '../models/conversation.dart';
import 'local_store.dart';

class ChatService {
  ChatService(this._store);

  final LocalStore _store;
  static const _conversationsKey = 'relay.conversations';
  static const _messagesKey = 'relay.messages';
  static const _seededKey = 'relay.seeded';
  static const _uuid = Uuid();

  Future<void> ensureSeedData(AppUser me) async {
    final seedFlag = '$_seededKey.${me.id}';
    if (_store.readString(seedFlag) == '1') return;

    final now = DateTime.now();
    final demoPeople = [
      AppUser(id: 'demo-aria', name: 'Aria Lane', email: 'aria@relay.app', bio: 'Product design'),
      AppUser(id: 'demo-noah', name: 'Noah Berg', email: 'noah@relay.app', bio: 'Backend'),
      AppUser(id: 'demo-mira', name: 'Mira Sol', email: 'mira@relay.app', bio: 'Photography'),
    ];

    final cAria = 'c-aria-${me.id}';
    final cNoah = 'c-noah-${me.id}';
    final cMira = 'c-mira-${me.id}';

    final conversations = <Conversation>[
      Conversation(
        id: cAria,
        participantIds: [me.id, demoPeople[0].id],
        title: demoPeople[0].name,
        subtitle: demoPeople[0].bio,
        lastMessage: 'The new layout feels quieter. I like it.',
        updatedAt: now.subtract(const Duration(minutes: 12)),
        unreadCount: 2,
        accentHue: 12,
      ),
      Conversation(
        id: cNoah,
        participantIds: [me.id, demoPeople[1].id],
        title: demoPeople[1].name,
        subtitle: demoPeople[1].bio,
        lastMessage: 'Ship it after lunch?',
        updatedAt: now.subtract(const Duration(hours: 3)),
        unreadCount: 0,
        accentHue: 198,
      ),
      Conversation(
        id: cMira,
        participantIds: [me.id, demoPeople[2].id],
        title: demoPeople[2].name,
        subtitle: demoPeople[2].bio,
        lastMessage: 'Sending the contact sheet tonight.',
        updatedAt: now.subtract(const Duration(days: 1)),
        unreadCount: 0,
        accentHue: 280,
      ),
    ];

    final messages = <ChatMessage>[
      ChatMessage(
        id: _uuid.v4(),
        conversationId: cAria,
        senderId: demoPeople[0].id,
        body: 'Hey — did you see the revised home screen?',
        sentAt: now.subtract(const Duration(minutes: 40)),
      ),
      ChatMessage(
        id: _uuid.v4(),
        conversationId: cAria,
        senderId: me.id,
        body: 'Yes. Less chrome, more room to breathe.',
        sentAt: now.subtract(const Duration(minutes: 28)),
      ),
      ChatMessage(
        id: _uuid.v4(),
        conversationId: cAria,
        senderId: demoPeople[0].id,
        body: 'The new layout feels quieter. I like it.',
        sentAt: now.subtract(const Duration(minutes: 12)),
      ),
      ChatMessage(
        id: _uuid.v4(),
        conversationId: cNoah,
        senderId: demoPeople[1].id,
        body: 'Auth is local-only now. Cleaner.',
        sentAt: now.subtract(const Duration(hours: 4)),
      ),
      ChatMessage(
        id: _uuid.v4(),
        conversationId: cNoah,
        senderId: me.id,
        body: 'Perfect. Ship it after lunch?',
        sentAt: now.subtract(const Duration(hours: 3)),
      ),
      ChatMessage(
        id: _uuid.v4(),
        conversationId: cMira,
        senderId: demoPeople[2].id,
        body: 'Sending the contact sheet tonight.',
        sentAt: now.subtract(const Duration(days: 1)),
      ),
    ];

    final existingConversations = _store.readJsonList(_conversationsKey)
      ..addAll(conversations.map((c) => c.toJson()));
    final existingMessages = _store.readJsonList(_messagesKey)
      ..addAll(messages.map((m) => m.toJson()));

    await _store.writeJsonList(_conversationsKey, existingConversations);
    await _store.writeJsonList(_messagesKey, existingMessages);
    await _store.writeString(seedFlag, '1');
  }

  List<Conversation> conversationsFor(String userId) {
    final all = _store
        .readJsonList(_conversationsKey)
        .map(Conversation.fromJson)
        .where((c) => c.participantIds.contains(userId))
        .toList()
      ..sort((a, b) => (b.updatedAt ?? DateTime(0))
          .compareTo(a.updatedAt ?? DateTime(0)));
    return all;
  }

  List<ChatMessage> messagesFor(String conversationId) {
    final all = _store
        .readJsonList(_messagesKey)
        .map(ChatMessage.fromJson)
        .where((m) => m.conversationId == conversationId)
        .toList()
      ..sort((a, b) => a.sentAt.compareTo(b.sentAt));
    return all;
  }

  Future<ChatMessage> sendMessage({
    required String conversationId,
    required String senderId,
    required String body,
  }) async {
    final trimmed = body.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError('Message body is empty');
    }

    final message = ChatMessage(
      id: _uuid.v4(),
      conversationId: conversationId,
      senderId: senderId,
      body: trimmed,
      sentAt: DateTime.now(),
      status: MessageStatus.sent,
    );

    final messages = _store.readJsonList(_messagesKey)..add(message.toJson());
    await _store.writeJsonList(_messagesKey, messages);

    final conversations = _store.readJsonList(_conversationsKey);
    final index = conversations.indexWhere((c) => c['id'] == conversationId);
    if (index >= 0) {
      final current = Conversation.fromJson(conversations[index]);
      conversations[index] = current
          .copyWith(
            lastMessage: trimmed,
            updatedAt: message.sentAt,
            unreadCount: 0,
          )
          .toJson();
      await _store.writeJsonList(_conversationsKey, conversations);
    }

    return message;
  }

  Future<Conversation> startConversation({
    required AppUser me,
    required AppUser other,
  }) async {
    final existing = conversationsFor(me.id).where(
      (c) =>
          c.participantIds.length == 2 &&
          c.participantIds.contains(other.id),
    );
    if (existing.isNotEmpty) return existing.first;

    final conversation = Conversation(
      id: _uuid.v4(),
      participantIds: [me.id, other.id],
      title: other.name,
      subtitle: other.bio,
      lastMessage: 'Conversation started',
      updatedAt: DateTime.now(),
      accentHue: (other.name.hashCode % 360).abs().toDouble(),
    );

    final list = _store.readJsonList(_conversationsKey)..add(conversation.toJson());
    await _store.writeJsonList(_conversationsKey, list);
    return conversation;
  }

  Future<void> markRead(String conversationId) async {
    final conversations = _store.readJsonList(_conversationsKey);
    final index = conversations.indexWhere((c) => c['id'] == conversationId);
    if (index < 0) return;
    final current = Conversation.fromJson(conversations[index]);
    conversations[index] = current.copyWith(unreadCount: 0).toJson();
    await _store.writeJsonList(_conversationsKey, conversations);
  }
}
