import 'package:flutter/foundation.dart';

import '../models/app_user.dart';
import '../models/chat_message.dart';
import '../models/conversation.dart';
import '../services/chat_service.dart';

class ChatController extends ChangeNotifier {
  ChatController(this._chat);

  final ChatService _chat;
  List<Conversation> conversations = [];
  List<ChatMessage> activeMessages = [];
  String? activeConversationId;
  bool busy = false;

  Future<void> loadFor(AppUser user) async {
    await _chat.ensureSeedData(user);
    conversations = _chat.conversationsFor(user.id);
    notifyListeners();
  }

  Future<void> openConversation(String conversationId, String userId) async {
    activeConversationId = conversationId;
    await _chat.markRead(conversationId);
    activeMessages = _chat.messagesFor(conversationId);
    conversations = _chat.conversationsFor(userId);
    notifyListeners();
  }

  Future<void> send(String userId, String body) async {
    final conversationId = activeConversationId;
    if (conversationId == null) return;
    busy = true;
    notifyListeners();
    await _chat.sendMessage(
      conversationId: conversationId,
      senderId: userId,
      body: body,
    );
    activeMessages = _chat.messagesFor(conversationId);
    conversations = _chat.conversationsFor(userId);
    busy = false;
    notifyListeners();
  }

  Future<Conversation> startWith(AppUser me, AppUser other) async {
    final conversation = await _chat.startConversation(me: me, other: other);
    conversations = _chat.conversationsFor(me.id);
    notifyListeners();
    return conversation;
  }
}
