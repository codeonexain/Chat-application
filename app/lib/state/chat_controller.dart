import 'package:flutter/foundation.dart';

import '../models/app_user.dart';
import '../models/chat_message.dart';
import '../models/conversation.dart';
import '../services/api_client.dart';
import '../services/chat_api.dart';

class ChatController extends ChangeNotifier {
  ChatController(this._api);

  final ChatApi _api;
  List<Conversation> conversations = [];
  List<ChatMessage> activeMessages = [];
  String? activeConversationId;
  bool busy = false;
  String? error;

  Future<void> loadFor(AppUser user) async {
    try {
      conversations = await _api.listConversations();
      error = null;
    } on ApiException catch (e) {
      error = e.message;
      conversations = [];
    }
    notifyListeners();
  }

  Future<void> openConversation(String conversationId, String userId) async {
    activeConversationId = conversationId;
    busy = true;
    notifyListeners();
    try {
      activeMessages =
          await _api.listMessages(conversationId, myUserId: userId);
      if (activeMessages.isNotEmpty) {
        await _api.markRead(conversationId, activeMessages.last.seq);
      }
      conversations = await _api.listConversations();
      error = null;
    } on ApiException catch (e) {
      error = e.message;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> send(String userId, String body) async {
    final conversationId = activeConversationId;
    if (conversationId == null) return;
    busy = true;
    notifyListeners();
    try {
      final msg = await _api.send(
        conversationId: conversationId,
        body: body,
        myUserId: userId,
      );
      activeMessages = [...activeMessages, msg];
      conversations = await _api.listConversations();
      error = null;
    } on ApiException catch (e) {
      error = e.message;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<Conversation?> startWithEmail(String myUserId, String email) async {
    try {
      final matches = await _api.discoverEmails([email]);
      if (matches.isEmpty) {
        error = 'No Relay user with that email.';
        notifyListeners();
        return null;
      }
      final peerId = matches.first['user_id'] as String;
      final conv = await _api.startDirect(peerId);
      conversations = await _api.listConversations();
      notifyListeners();
      return conv;
    } on ApiException catch (e) {
      error = e.message;
      notifyListeners();
      return null;
    }
  }

  Future<Conversation?> startWithUserId(String peerId) async {
    try {
      final conv = await _api.startDirect(peerId);
      conversations = await _api.listConversations();
      notifyListeners();
      return conv;
    } on ApiException catch (e) {
      error = e.message;
      notifyListeners();
      return null;
    }
  }
}
