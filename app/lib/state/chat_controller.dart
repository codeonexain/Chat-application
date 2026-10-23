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
  String? myUserId;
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
    myUserId = userId;
    busy = true;
    notifyListeners();
    try {
      await _reloadActive();
      await _ackPeerMessages();
      if (activeMessages.isNotEmpty) {
        await _api.markRead(conversationId, activeMessages.last.seq);
      }
      // Re-list so sender ticks reflect peer delivery/read after ack path.
      await _reloadActive();
      conversations = await _api.listConversations();
      error = null;
    } on ApiException catch (e) {
      error = e.message;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> refreshActive(String userId) async {
    myUserId = userId;
    if (activeConversationId == null) return;
    try {
      await _reloadActive();
      error = null;
    } on ApiException catch (e) {
      error = e.message;
    }
    notifyListeners();
  }

  Future<void> _reloadActive() async {
    final conversationId = activeConversationId;
    final userId = myUserId;
    if (conversationId == null || userId == null) return;
    activeMessages =
        await _api.listMessages(conversationId, myUserId: userId);
  }

  Future<void> _ackPeerMessages() async {
    for (final m in activeMessages) {
      if (m.mine || m.deletedForEveryone) continue;
      try {
        await _api.markDelivered(m.id);
      } catch (_) {
        // Best-effort; unread/list still works without delivery ack.
      }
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
      activeMessages = [
        ...activeMessages,
        msg.copyWith(deliveryState: msg.deliveryState.isEmpty ? 'sent' : msg.deliveryState),
      ];
      conversations = await _api.listConversations();
      error = null;
    } on ApiException catch (e) {
      error = e.message;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> deleteForMe(String messageId) async {
    try {
      await _api.deleteMessage(messageId, scope: 'me');
      activeMessages =
          activeMessages.where((m) => m.id != messageId).toList(growable: false);
      conversations = await _api.listConversations();
      error = null;
    } on ApiException catch (e) {
      error = e.message;
    }
    notifyListeners();
  }

  Future<void> deleteForEveryone(String messageId) async {
    try {
      await _api.deleteMessage(messageId, scope: 'everyone');
      await _reloadActive();
      conversations = await _api.listConversations();
      error = null;
    } on ApiException catch (e) {
      error = e.message;
    }
    notifyListeners();
  }

  Future<void> editMessage(String userId, String messageId, String body) async {
    try {
      final updated = await _api.editMessage(
        messageId: messageId,
        body: body,
        myUserId: userId,
      );
      activeMessages = activeMessages
          .map((m) => m.id == messageId ? updated : m)
          .toList(growable: false);
      conversations = await _api.listConversations();
      error = null;
    } on ApiException catch (e) {
      error = e.message;
    }
    notifyListeners();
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
