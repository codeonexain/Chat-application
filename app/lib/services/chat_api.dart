import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:uuid/uuid.dart';

import '../models/chat_message.dart';
import '../models/conversation.dart';
import 'api_client.dart';

class ChatApi {
  ChatApi(this._api);

  final ApiClient _api;
  static const _uuid = Uuid();

  Future<List<Conversation>> listConversations() async {
    final res = await _api.get('/v1/conversations');
    final list = (res['conversations'] as List<dynamic>? ?? [])
        .cast<Map<String, dynamic>>();
    return list.map(Conversation.fromJson).toList();
  }

  Future<Conversation> startDirect(String userId) async {
    final res = await _api.post('/v1/conversations/direct', {'user_id': userId});
    return Conversation.fromJson(res);
  }

  Future<List<ChatMessage>> listMessages(
    String conversationId, {
    int afterSeq = 0,
    String? myUserId,
  }) async {
    final res = await _api.get(
      '/v1/conversations/$conversationId/messages?after_seq=$afterSeq&limit=100',
    );
    final list =
        (res['messages'] as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
    return list
        .map((m) => ChatMessage.fromJson(m, myUserId: myUserId))
        .toList();
  }

  Future<ChatMessage> send({
    required String conversationId,
    required String body,
    required String myUserId,
    String? clientMessageId,
  }) async {
    final res = await _api.post('/v1/conversations/$conversationId/messages', {
      'client_message_id': clientMessageId ?? _uuid.v4(),
      'body': body,
    });
    return ChatMessage.fromJson(res, myUserId: myUserId);
  }

  Future<ChatMessage> editMessage({
    required String messageId,
    required String body,
    required String myUserId,
  }) async {
    final res = await _api.patch('/v1/messages/$messageId', {'body': body});
    return ChatMessage.fromJson(res, myUserId: myUserId);
  }

  Future<void> deleteMessage(String messageId, {required String scope}) async {
    await _api.delete('/v1/messages/$messageId?scope=$scope');
  }

  Future<void> markDelivered(String messageId) async {
    await _api.post('/v1/messages/$messageId/delivered');
  }

  Future<List<Map<String, dynamic>>> discoverEmails(List<String> emails) async {
    final hashes = emails
        .map((e) => e.trim().toLowerCase())
        .where((e) => e.contains('@'))
        .map((e) => sha256.convert(utf8.encode(e)).toString())
        .toList();
    if (hashes.isEmpty) return [];
    final res = await _api.post('/v1/contacts/discover', {
      'email_hashes': hashes,
    });
    return (res['matches'] as List<dynamic>? ?? [])
        .cast<Map<String, dynamic>>();
  }

  Future<void> markRead(String conversationId, int seq) async {
    await _api.post('/v1/conversations/$conversationId/read', {'seq': seq});
  }

  Future<String> wsTicket() async {
    final res = await _api.post('/v1/ws/ticket');
    return res['ticket'] as String;
  }
}
