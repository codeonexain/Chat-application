import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../models/app_user.dart';
import '../models/chat_message.dart';
import '../models/conversation.dart';
import '../services/api_client.dart';
import '../services/chat_api.dart';
import '../services/e2ee/e2ee_client.dart';
import '../services/realtime_client.dart';
import '../services/session_bootstrap.dart';

class IncomingCall {
  IncomingCall({
    required this.id,
    required this.conversationId,
    required this.callerId,
    required this.kind,
  });

  final String id;
  final String conversationId;
  final String callerId;
  final String kind;
}

class ChatController extends ChangeNotifier {
  ChatController(this._api, {String? Function()? getDeviceId}) {
    _getDeviceId = getDeviceId;
    _e2ee = E2EEClient(_api);
    _rt = RealtimeClient(
      getTicket: _api.wsTicket,
      onEvent: _onRealtime,
    );
    _bootstrap = SessionBootstrap(_api, _e2ee);
  }

  final ChatApi _api;
  late final E2EEClient _e2ee;
  late final RealtimeClient _rt;
  late final SessionBootstrap _bootstrap;
  String? Function()? _getDeviceId;

  List<Conversation> conversations = [];
  List<ChatMessage> activeMessages = [];
  List<ChatMessage> starredMessages = [];
  String? activeConversationId;
  String? myUserId;
  bool busy = false;
  String? error;
  String? typingUserId;
  String? peerPresenceLabel;
  ChatMessage? replyTo;
  IncomingCall? incomingCall;
  bool e2eeEnabled = true;

  ChatApi get api => _api;
  E2EEClient get e2ee => _e2ee;
  RealtimeClient get realtime => _rt;

  Future<void> connectRealtime() => _rt.connect();
  Future<void> disconnectRealtime() => _rt.disconnect();

  void _onRealtime(String type, Map<String, dynamic> payload) {
    switch (type) {
      case 'message.new':
      case 'message.ack':
        _ingestRealtimeMessage(payload);
      case 'device.key_change':
        debugPrint('peer key change: ${payload['user_id']}');
      case 'keys.prekeys.low':
        debugPrint('prekeys low: ${payload['remaining']}');
      case 'message.edited':
      case 'message.deleted':
        final msg = ChatMessage.fromJson(payload, myUserId: myUserId);
        if (msg.conversationId == activeConversationId) {
          activeMessages = activeMessages
              .map((m) => m.id == msg.id ? msg : m)
              .toList(growable: false);
        }
      case 'receipt.update':
        final mid = payload['message_id'] as String?;
        final state = payload['state'] as String?;
        if (mid != null && state != null) {
          activeMessages = activeMessages
              .map((m) => m.id == mid ? m.copyWith(deliveryState: state) : m)
              .toList(growable: false);
        }
        if (payload['state'] == 'read' &&
            payload['conversation_id'] == activeConversationId) {
          // conversation-level read — refresh ticks
          refreshActive(myUserId ?? '');
        }
      case 'typing':
        if (payload['conversation_id'] == activeConversationId) {
          final active = payload['active'] as bool? ?? true;
          typingUserId = active ? payload['user_id'] as String? : null;
        }
      case 'presence':
        if (payload['user_id'] != null) {
          final online = payload['online'] as bool? ?? false;
          peerPresenceLabel = online ? 'online' : 'last seen recently';
        }
      case 'reaction.update':
        refreshActive(myUserId ?? '');
      case 'call.invite':
        final id = payload['id'] as String?;
        final conv = payload['conversation_id'] as String?;
        final caller = payload['caller_id'] as String?;
        if (id != null &&
            conv != null &&
            caller != null &&
            caller != myUserId) {
          incomingCall = IncomingCall(
            id: id,
            conversationId: conv,
            callerId: caller,
            kind: payload['kind'] as String? ?? 'voice',
          );
        }
      case 'call.update':
        final status = payload['status'] as String?;
        if (status == 'ended' ||
            status == 'rejected' ||
            status == 'missed' ||
            status == 'accepted') {
          if (incomingCall?.id == payload['id']) {
            incomingCall = null;
          }
        }
    }
    notifyListeners();
  }

  Future<void> loadFor(AppUser user) async {
    myUserId = user.id;
    await loadForUser();
    await connectRealtime();
    final deviceId = _getDeviceId?.call() ?? 'local-device';
    await _bootstrap.run(userId: user.id, deviceId: deviceId);
  }

  Future<void> _ingestRealtimeMessage(Map<String, dynamic> payload) async {
    var msg = ChatMessage.fromJson(payload, myUserId: myUserId);
    msg = await _maybeDecrypt(msg);
    if (msg.conversationId == activeConversationId) {
      if (!activeMessages.any((m) => m.id == msg.id)) {
        activeMessages = [...activeMessages, msg];
      }
      if (!msg.mine) {
        _api.markDelivered(msg.id);
        _rt.send('receipt.delivered', {'message_id': msg.id});
      }
    }
    await loadForUser();
    notifyListeners();
  }

  Future<ChatMessage> _maybeDecrypt(ChatMessage msg) async {
    if (msg.mine || msg.body.isNotEmpty || msg.envelopeB64 == null) {
      return msg;
    }
    if (!_e2ee.ready) return msg;
    try {
      final plain = await _e2ee.decryptEnvelope(
        senderUserId: msg.senderId,
        envelopeBytes: base64Decode(msg.envelopeB64!),
      );
      if (plain != null) {
        return msg.copyWith(body: plain);
      }
    } catch (e) {
      debugPrint('decrypt message ${msg.id}: $e');
    }
    return msg.copyWith(body: '🔒 Encrypted message');
  }

  Future<List<ChatMessage>> _decryptAll(List<ChatMessage> msgs) async {
    final out = <ChatMessage>[];
    for (final m in msgs) {
      out.add(await _maybeDecrypt(m));
    }
    return out;
  }

  String? _peerUserIdForActive() {
    final id = activeConversationId;
    if (id == null) return null;
    final match = conversations.where((c) => c.id == id);
    if (match.isEmpty) return null;
    final peer = match.first.peerUserId;
    return peer.isEmpty ? null : peer;
  }

  Future<void> loadForUser() async {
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
    replyTo = null;
    typingUserId = null;
    busy = true;
    notifyListeners();
    try {
      await _reloadActive();
      await _ackPeerMessages();
      if (activeMessages.isNotEmpty) {
        await _api.markRead(conversationId, activeMessages.last.seq);
        _rt.send('receipt.read', {
          'conversation_id': conversationId,
          'seq': activeMessages.last.seq,
        });
      }
      await _reloadActive();
      conversations = await _api.listConversations();
      final conv = conversations.where((c) => c.id == conversationId);
      if (conv.isNotEmpty && conv.first.peerUserId.isNotEmpty) {
        try {
          final p = await _api.presence(conv.first.peerUserId);
          peerPresenceLabel = (p['online'] as bool? ?? false)
              ? 'online'
              : (p['last_seen'] != null ? 'last seen recently' : null);
        } catch (_) {}
      }
      error = null;
    } on ApiException catch (e) {
      error = e.message;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> refreshActive(String userId) async {
    if (userId.isNotEmpty) myUserId = userId;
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
    final raw = await _api.listMessages(conversationId, myUserId: userId);
    activeMessages = await _decryptAll(raw);
  }

  Future<void> searchInChat(String query) async {
    final conversationId = activeConversationId;
    final userId = myUserId;
    if (conversationId == null || userId == null) return;
    try {
      activeMessages = await _api.listMessages(
        conversationId,
        myUserId: userId,
        query: query.isEmpty ? null : query,
      );
      error = null;
    } on ApiException catch (e) {
      error = e.message;
    }
    notifyListeners();
  }

  Future<void> _ackPeerMessages() async {
    for (final m in activeMessages) {
      if (m.mine || m.deletedForEveryone) continue;
      try {
        await _api.markDelivered(m.id);
      } catch (_) {}
    }
  }

  void setReplyTo(ChatMessage? m) {
    replyTo = m;
    notifyListeners();
  }

  void sendTyping(bool active) {
    final id = activeConversationId;
    if (id == null) return;
    _rt.send(active ? 'typing.start' : 'typing.stop', {
      'conversation_id': id,
    });
  }

  Future<void> send(String userId, String body) async {
    final conversationId = activeConversationId;
    if (conversationId == null) return;
    busy = true;
    notifyListeners();
    final replyId = replyTo?.id;
    replyTo = null;
    try {
      String? envelopeB64;
      var sendBody = body;
      final peer = _peerUserIdForActive();
      if (e2eeEnabled && _e2ee.ready && peer != null) {
        try {
          final env = await _e2ee.encryptForUser(peer, body);
          envelopeB64 = base64Encode(env);
          sendBody = ''; // server stores ciphertext only
        } catch (e) {
          debugPrint('e2ee encrypt fallback to plaintext: $e');
        }
      }
      final msg = await _api.send(
        conversationId: conversationId,
        body: sendBody,
        myUserId: userId,
        replyToId: replyId,
        envelopeB64: envelopeB64,
      );
      // Show local plaintext for sender even when body was cleared.
      final local = msg.copyWith(body: body);
      if (!activeMessages.any((m) => m.id == local.id)) {
        activeMessages = [...activeMessages, local];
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
      error = null;
    } on ApiException catch (e) {
      error = e.message;
    }
    notifyListeners();
  }

  Future<void> react(String messageId, String emoji) async {
    try {
      await _api.react(messageId, emoji);
      await _reloadActive();
    } on ApiException catch (e) {
      error = e.message;
    }
    notifyListeners();
  }

  Future<void> toggleStar(String messageId, bool starred) async {
    try {
      await _api.star(messageId, starred: starred);
      activeMessages = activeMessages
          .map((m) => m.id == messageId ? m.copyWith(starred: starred) : m)
          .toList(growable: false);
    } on ApiException catch (e) {
      error = e.message;
    }
    notifyListeners();
  }

  Future<void> forwardTo(String messageId, String conversationId) async {
    final userId = myUserId;
    if (userId == null) return;
    try {
      await _api.forward(
        messageId: messageId,
        conversationId: conversationId,
        myUserId: userId,
      );
      error = null;
    } on ApiException catch (e) {
      error = e.message;
    }
    notifyListeners();
  }

  Future<void> patchActive({
    bool? archived,
    bool? pinned,
    int? mutedMinutes,
    bool unmute = false,
    bool clear = false,
  }) async {
    final id = activeConversationId;
    if (id == null) return;
    try {
      await _api.patchConversation(
        id,
        archived: archived,
        pinned: pinned,
        mutedMinutes: mutedMinutes,
        unmute: unmute,
        clear: clear,
      );
      if (clear) await _reloadActive();
      conversations = await _api.listConversations();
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

  Future<Conversation?> createGroup(String title, List<String> emails) async {
    try {
      final matches = await _api.discoverEmails(emails);
      if (matches.isEmpty) {
        error = 'No matching Relay users for those emails.';
        notifyListeners();
        return null;
      }
      final ids = matches.map((m) => m['user_id'] as String).toList();
      final conv = await _api.createGroup(title, ids);
      conversations = await _api.listConversations();
      error = null;
      notifyListeners();
      return conv;
    } on ApiException catch (e) {
      error = e.message;
      notifyListeners();
      return null;
    }
  }

  Future<void> sendFile({
    required String userId,
    required File file,
    required String contentType,
    String caption = '',
    bool voice = false,
  }) async {
    final conversationId = activeConversationId;
    if (conversationId == null) return;
    busy = true;
    notifyListeners();
    try {
      final mediaId = await _api.uploadLocalFile(file, contentType);
      final msg = await _api.send(
        conversationId: conversationId,
        body: caption.isEmpty ? (voice ? 'Voice note' : file.path.split(Platform.pathSeparator).last) : caption,
        myUserId: userId,
        mediaId: mediaId,
        messageType: voice ? 'voice' : 'media',
        replyToId: replyTo?.id,
      );
      replyTo = null;
      if (!activeMessages.any((m) => m.id == msg.id)) {
        activeMessages = [...activeMessages, msg];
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

  Future<void> sendPoll(String userId, String question, List<String> options) async {
    final conversationId = activeConversationId;
    if (conversationId == null) return;
    try {
      final msg = await _api.createPoll(
        conversationId: conversationId,
        question: question,
        options: options,
        myUserId: userId,
      );
      if (!activeMessages.any((m) => m.id == msg.id)) {
        activeMessages = [...activeMessages, msg];
      }
      error = null;
    } on ApiException catch (e) {
      error = e.message;
    }
    notifyListeners();
  }

  Future<void> loadStarred() async {
    try {
      starredMessages = await _api.listStarred(myUserId: myUserId);
      error = null;
    } on ApiException catch (e) {
      error = e.message;
    }
    notifyListeners();
  }

  Future<void> setDisappearing(int seconds) async {
    final id = activeConversationId;
    if (id == null) return;
    try {
      await _api.setDisappearing(id, seconds);
      error = null;
    } on ApiException catch (e) {
      error = e.message;
    }
    notifyListeners();
  }

  Future<void> answerCall({required bool accept}) async {
    final call = incomingCall;
    if (call == null) return;
    try {
      await _api.updateCall(
        call.id,
        status: accept ? 'accepted' : 'rejected',
        sdpAnswer: accept ? 'relay-answer' : '',
      );
      incomingCall = null;
      error = null;
    } on ApiException catch (e) {
      error = e.message;
    }
    notifyListeners();
  }

  Future<void> startCall(String kind) async {
    final id = activeConversationId;
    if (id == null) return;
    try {
      await _api.startCall(conversationId: id, kind: kind);
      error = null;
    } on ApiException catch (e) {
      error = e.message;
    }
    notifyListeners();
  }

  Future<void> sendCallIce(String callId, String candidate) async {
    try {
      await _api.sendCallIce(callId, candidate);
    } on ApiException catch (e) {
      error = e.message;
      notifyListeners();
    }
  }

  void clearIncomingCall() {
    incomingCall = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _rt.disconnect();
    super.dispose();
  }
}
