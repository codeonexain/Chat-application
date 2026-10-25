import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../models/app_user.dart';
import '../models/chat_message.dart';
import '../models/conversation.dart';
import '../services/api_client.dart';
import '../services/call_session.dart';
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
    this.sdpOffer = '',
    this.iceServers = const [],
  });

  final String id;
  final String conversationId;
  final String callerId;
  final String kind;
  final String sdpOffer;
  final List<Map<String, dynamic>> iceServers;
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
  List<Conversation> archivedConversations = [];
  List<ChatMessage> activeMessages = [];
  List<ChatMessage> starredMessages = [];
  List<CallLogEntry> callLog = [];
  String? activeConversationId;
  String? myUserId;
  bool busy = false;
  String? error;
  String? typingUserId;
  final Map<String, String> typingByConversation = {};
  String? peerPresenceLabel;
  ChatMessage? replyTo;
  IncomingCall? incomingCall;
  CallSession? activeCall;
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
        final convId = payload['conversation_id'] as String?;
        final active = payload['active'] as bool? ?? true;
        final uid = payload['user_id'] as String?;
        if (convId != null) {
          if (active && uid != null && uid != myUserId) {
            typingByConversation[convId] = uid;
          } else {
            typingByConversation.remove(convId);
          }
        }
        if (convId == activeConversationId) {
          typingUserId = active ? uid : null;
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
            sdpOffer: payload['sdp_offer'] as String? ?? '',
          );
        }
      case 'call.update':
        final status = payload['status'] as String?;
        final callId = payload['id'] as String?;
        if (status == 'accepted' &&
            activeCall != null &&
            activeCall!.isCaller &&
            callId == activeCall!.callId) {
          final answer = payload['sdp_answer'] as String? ?? '';
          if (answer.isNotEmpty) {
            activeCall!.applyRemoteAnswer(answer);
          }
        }
        if (status == 'ended' ||
            status == 'rejected' ||
            status == 'missed') {
          if (incomingCall?.id == callId) {
            incomingCall = null;
          }
          if (activeCall?.callId == callId) {
            activeCall?.dispose();
            activeCall = null;
          }
        }
        if (status == 'accepted' && incomingCall?.id == callId) {
          incomingCall = null;
        }
      case 'call.ice':
        final iceCallId = payload['call_id'] as String?;
        final candidate = payload['candidate'] as String?;
        if (activeCall != null &&
            iceCallId == activeCall!.callId &&
            candidate != null) {
          activeCall!.addIceCandidate(candidate);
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
    if (msg.deletedForEveryone) {
      return msg.copyWith(body: 'This message was deleted', localMediaPath: null);
    }
    if (msg.envelopeB64 == null) {
      if (msg.mediaId != null &&
          msg.localMediaPath == null &&
          (msg.messageType == 'media' || msg.messageType == 'voice')) {
        return _hydratePlainMedia(msg);
      }
      return msg;
    }
    if (msg.body.isNotEmpty && msg.localMediaPath != null) {
      return msg;
    }
    if (!_e2ee.ready) {
      return msg.copyWith(body: msg.body.isEmpty ? 'Encrypted message' : msg.body);
    }
    try {
      final envBytes = base64Decode(msg.envelopeB64!);
      final result = await _e2ee.decryptEnvelopeFull(
        senderUserId: msg.senderId,
        envelopeBytes: envBytes,
        messageId: msg.id,
      );
      if (result == null) {
        return msg.copyWith(body: 'Encrypted message');
      }
      var out = msg.copyWith(
        body: result.body,
        mediaContentType: result.mediaContentType,
      );
      if (msg.mediaId != null && result.hasMediaKeys) {
        out = await _hydrateEncryptedMedia(
          out,
          keyB64: result.mediaKey!,
          nonceB64: result.mediaNonce!,
          contentType: result.mediaContentType ?? 'application/octet-stream',
        );
      } else if (msg.mediaId != null && out.localMediaPath == null) {
        out = await _hydratePlainMedia(out);
      }
      return out;
    } catch (e) {
      debugPrint('decrypt message ${msg.id}: $e');
    }
    return msg.copyWith(body: 'Encrypted message');
  }

  Future<ChatMessage> _hydratePlainMedia(ChatMessage msg) async {
    final id = msg.mediaId;
    if (id == null) return msg;
    try {
      final bytes = await _api.downloadMediaBytes(id);
      final path = await _writeMediaTemp(msg.id, bytes);
      return msg.copyWith(
        localMediaPath: path,
        mediaContentType: msg.mediaContentType ?? 'application/octet-stream',
      );
    } catch (e) {
      debugPrint('plain media download ${msg.id}: $e');
      return msg;
    }
  }

  Future<ChatMessage> _hydrateEncryptedMedia(
    ChatMessage msg, {
    required String keyB64,
    required String nonceB64,
    required String contentType,
  }) async {
    final id = msg.mediaId;
    if (id == null) return msg;
    try {
      final cipher = await _api.downloadMediaBytes(id);
      final plain = _e2ee.openMedia(
        Uint8List.fromList(cipher),
        keyB64,
        nonceB64,
      );
      if (plain == null) return msg;
      final path = await _writeMediaTemp(msg.id, plain);
      return msg.copyWith(
        localMediaPath: path,
        mediaContentType: contentType,
      );
    } catch (e) {
      debugPrint('encrypted media ${msg.id}: $e');
      return msg;
    }
  }

  Future<String> _writeMediaTemp(String messageId, List<int> bytes) async {
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/relay-media-$messageId.bin');
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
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
      final results = await Future.wait([
        _api.listConversations(),
        _api.listConversations(archived: true),
      ]);
      conversations = results[0];
      archivedConversations = results[1];
      error = null;
    } on ApiException catch (e) {
      error = e.message;
      conversations = [];
      archivedConversations = [];
    }
    notifyListeners();
  }

  Future<void> loadCalls() async {
    try {
      callLog = await _api.listCalls();
      error = null;
    } on ApiException catch (e) {
      error = e.message;
      callLog = [];
    }
    notifyListeners();
  }

  Future<List<MessageSearchHit>> searchMessages(String query) async {
    try {
      return await _api.searchMessages(query);
    } on ApiException catch (e) {
      error = e.message;
      notifyListeners();
      return [];
    }
  }

  bool isTyping(String conversationId) =>
      typingByConversation.containsKey(conversationId);

  Future<void> patchConversation(
    String id, {
    bool? archived,
    bool? pinned,
    int? mutedMinutes,
    bool unmute = false,
    bool clear = false,
  }) async {
    try {
      await _api.patchConversation(
        id,
        archived: archived,
        pinned: pinned,
        mutedMinutes: mutedMinutes,
        unmute: unmute,
        clear: clear,
      );
      await loadForUser();
    } on ApiException catch (e) {
      error = e.message;
      notifyListeners();
    }
  }

  Future<void> markConversationRead(String conversationId) async {
    final match = conversations.where((c) => c.id == conversationId);
    final seq = match.isEmpty ? 0 : match.first.lastSeq;
    if (seq <= 0) return;
    try {
      await _api.markRead(conversationId, seq);
      await loadForUser();
    } on ApiException catch (e) {
      error = e.message;
      notifyListeners();
    }
  }

  Future<void> markConversationUnread(String conversationId) async {
    try {
      await _api.markUnread(conversationId);
      await loadForUser();
    } on ApiException catch (e) {
      error = e.message;
      notifyListeners();
    }
  }

  Future<void> leaveConversation(String conversationId) async {
    final uid = myUserId;
    if (uid == null) return;
    try {
      await _api.removeMember(conversationId, uid);
      await loadForUser();
    } on ApiException catch (e) {
      error = e.message;
      notifyListeners();
    }
  }

  Future<void> bulkPatch(
    Iterable<String> ids, {
    bool? archived,
    bool? pinned,
    int? mutedMinutes,
    bool unmute = false,
    bool clear = false,
    bool markRead = false,
    bool markUnread = false,
    bool leave = false,
  }) async {
    for (final id in ids) {
      if (leave) {
        await leaveConversation(id);
        continue;
      }
      if (markRead) {
        await markConversationRead(id);
        continue;
      }
      if (markUnread) {
        await markConversationUnread(id);
        continue;
      }
      await patchConversation(
        id,
        archived: archived,
        pinned: pinned,
        mutedMinutes: mutedMinutes,
        unmute: unmute,
        clear: clear,
      );
    }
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
      await loadForUser();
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

  Future<void> send(
    String userId,
    String body, {
    List<String>? mentionedUserIds,
  }) async {
    final conversationId = activeConversationId;
    if (conversationId == null) return;
    busy = true;
    notifyListeners();
    final replyId = replyTo?.id;
    replyTo = null;
    try {
      String? envelopeB64;
      var sendBody = body;
      Conversation? conv;
      for (final c in conversations) {
        if (c.id == conversationId) {
          conv = c;
          break;
        }
      }
      final requireE2ee = conv?.e2eeRequired == true || e2eeEnabled;
      if (requireE2ee && _e2ee.ready) {
        try {
          late final List<int> env;
          if (conv?.type == 'group') {
            final members = await _api.listMemberIds(conversationId);
            env = await _e2ee.encryptForGroup(
              conversationId: conversationId,
              memberIds: members,
              plaintext: body,
            );
          } else {
            final peer = (conv != null && conv.peerUserId.isNotEmpty)
                ? conv.peerUserId
                : _peerUserIdForActive();
            if (peer == null) throw StateError('no peer');
            env = await _e2ee.encryptForUser(peer, body);
          }
          envelopeB64 = base64Encode(env);
          sendBody = '';
        } catch (e) {
          debugPrint('e2ee encrypt fallback to plaintext: $e');
          if (conv?.e2eeRequired == true) {
            error = 'Encryption failed — peer may not have keys yet';
            busy = false;
            notifyListeners();
            return;
          }
        }
      }
      String? linkPreviewId;
      LinkPreview? linkPreview;
      if (envelopeB64 == null && sendBody.isNotEmpty) {
        final urlMatch = RegExp(r'https?://\S+').firstMatch(sendBody);
        if (urlMatch != null) {
          try {
            final prev = await _api.fetchLinkPreview(urlMatch.group(0)!);
            linkPreviewId = prev['id'] as String?;
            linkPreview = LinkPreview.fromJson(prev);
          } catch (_) {}
        }
      }
      final msg = await _api.send(
        conversationId: conversationId,
        body: sendBody,
        myUserId: userId,
        replyToId: replyId,
        envelopeB64: envelopeB64,
        mentionedUserIds: mentionedUserIds,
        linkPreviewId: linkPreviewId,
      );
      await _e2ee.rememberPlaintext(msg.id, body);
      final local = msg.copyWith(
        body: body,
        mentionedUserIds: mentionedUserIds,
        linkPreview: linkPreview,
      );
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

  Future<void> setConversationE2ee(bool required) async {
    final id = activeConversationId;
    if (id == null) return;
    try {
      await _api.setConversationE2ee(id, required);
      conversations = conversations
          .map((c) => c.id == id ? c.copyWith(e2eeRequired: required) : c)
          .toList(growable: false);
      error = null;
    } on ApiException catch (e) {
      error = e.message;
    }
    notifyListeners();
  }

  Future<void> uploadE2eeBackup(String passphrase) async {
    try {
      await _e2ee.uploadEncryptedBackup(passphrase: passphrase);
      error = null;
    } catch (e) {
      error = 'Backup failed: $e';
    }
    notifyListeners();
  }

  Future<bool> restoreE2eeBackup(String passphrase) async {
    try {
      final ok = await _e2ee.restoreEncryptedBackup(passphrase: passphrase);
      error = ok ? null : 'Wrong passphrase or empty backup';
      notifyListeners();
      return ok;
    } catch (e) {
      error = 'Restore failed: $e';
      notifyListeners();
      return false;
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
      await loadForUser();
    } on ApiException catch (e) {
      error = e.message;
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
    bool viewOnce = false,
    String? messageType,
  }) async {
    final conversationId = activeConversationId;
    if (conversationId == null) return;
    busy = true;
    notifyListeners();
    try {
      final label = caption.isEmpty
          ? (voice ? 'Voice note' : file.path.split(Platform.pathSeparator).last)
          : caption;
      var uploadType = contentType;
      var bytes = await file.readAsBytes();
      const maxVoice = 16 * 1024 * 1024;
      if (voice && bytes.length > maxVoice) {
        error = 'Voice note exceeds 16 MiB';
        return;
      }
      String? mediaKey;
      String? mediaNonce;
      if (e2eeEnabled && _e2ee.ready) {
        final sealed = _e2ee.sealMedia(Uint8List.fromList(bytes));
        bytes = sealed.ciphertext;
        mediaKey = sealed.keyB64;
        mediaNonce = sealed.nonceB64;
        uploadType = 'application/octet-stream';
      }
      // Write temp encrypted file for upload helper.
      final tmp = File('${file.path}.relay-enc');
      await tmp.writeAsBytes(bytes, flush: true);
      final mediaId = await _api.uploadLocalFile(tmp, uploadType);
      try {
        await tmp.delete();
      } catch (_) {}

      String? envelopeB64;
      var sendBody = label;
      Conversation? conv;
      for (final c in conversations) {
        if (c.id == conversationId) {
          conv = c;
          break;
        }
      }
      final peer = _peerUserIdForActive();
      final requireE2ee = conv?.e2eeRequired == true || e2eeEnabled;
      if (requireE2ee && _e2ee.ready) {
        try {
          late final List<int> env;
          if (conv?.type == 'group') {
            final members = await _api.listMemberIds(conversationId);
            env = await _e2ee.encryptForGroup(
              conversationId: conversationId,
              memberIds: members,
              plaintext: label,
            );
          } else if (peer != null) {
            env = await _e2ee.encryptForUser(peer, label);
          } else {
            throw StateError('no peer for media e2ee');
          }
          final map = jsonDecode(utf8.decode(env)) as Map<String, dynamic>;
          if (mediaKey != null) {
            map['media'] = {
              'key': mediaKey,
              'nonce': mediaNonce,
              'content_type': contentType,
            };
          }
          envelopeB64 = base64Encode(utf8.encode(jsonEncode(map)));
          sendBody = '';
        } catch (e) {
          debugPrint('media e2ee envelope failed: $e');
        }
      }
      final msg = await _api.send(
        conversationId: conversationId,
        body: sendBody,
        myUserId: userId,
        mediaId: mediaId,
        messageType: messageType ?? (voice ? 'voice' : 'media'),
        viewOnce: viewOnce,
        replyToId: replyTo?.id,
        envelopeB64: envelopeB64,
      );
      replyTo = null;
      await _e2ee.rememberPlaintext(msg.id, label);
      final local = msg.copyWith(body: label);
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

  Future<CallSession?> answerCall({required bool accept}) async {
    final call = incomingCall;
    if (call == null) return null;
    if (!accept) {
      try {
        await _api.updateCall(call.id, status: 'rejected');
        incomingCall = null;
        error = null;
      } on ApiException catch (e) {
        error = e.message;
      }
      notifyListeners();
      return null;
    }
    try {
      final session = CallSession(
        api: _api,
        callId: call.id,
        kind: call.kind,
        isCaller: false,
      );
      await session.acceptIncoming(
        sdpOfferRaw: call.sdpOffer.isEmpty ? 'relay-offer' : call.sdpOffer,
        iceServers: call.iceServers,
      );
      activeCall = session;
      incomingCall = null;
      error = null;
      notifyListeners();
      return session;
    } on ApiException catch (e) {
      error = e.message;
      notifyListeners();
      return null;
    } catch (e) {
      error = e.toString();
      notifyListeners();
      return null;
    }
  }

  Future<CallSession?> startCall(String kind) async {
    final id = activeConversationId;
    if (id == null) return null;
    try {
      final session = CallSession(
        api: _api,
        callId: 'pending',
        kind: kind,
        isCaller: true,
      );
      final offer = await session.prepareOffer();
      final res = await _api.startCall(
        conversationId: id,
        kind: kind,
        sdpOffer: offer,
      );
      final callId = res['id'] as String? ?? '';
      session.bindCallId(callId);
      activeCall = session;
      error = null;
      notifyListeners();
      return session;
    } on ApiException catch (e) {
      error = e.message;
      notifyListeners();
      return null;
    } catch (e) {
      error = e.toString();
      notifyListeners();
      return null;
    }
  }

  Future<void> sendSticker({
    required String userId,
    required String emoji,
    required String stickerId,
    String? imageUrl,
  }) async {
    final conversationId = activeConversationId;
    if (conversationId == null) return;
    try {
      final body = (imageUrl != null && imageUrl.isNotEmpty) ? imageUrl : emoji;
      final msg = await _api.send(
        conversationId: conversationId,
        body: body,
        messageType: 'sticker',
        myUserId: userId,
        clientMessageId: 'stk-${DateTime.now().microsecondsSinceEpoch}',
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

  Future<void> sendGif({
    required String userId,
    required String url,
    String title = '',
  }) async {
    final conversationId = activeConversationId;
    if (conversationId == null) return;
    try {
      final body = title.isEmpty ? url : '$title\n$url';
      final msg = await _api.send(
        conversationId: conversationId,
        body: body,
        messageType: 'gif',
        myUserId: userId,
        clientMessageId: 'gif-${DateTime.now().microsecondsSinceEpoch}',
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
