import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:uuid/uuid.dart';

import '../models/chat_message.dart';
import '../models/conversation.dart';
import '../models/group_member.dart';
import 'api_client.dart';

class ChatApi {
  ChatApi(this._api);

  final ApiClient _api;
  static const _uuid = Uuid();

  Future<List<Conversation>> listConversations({bool archived = false}) async {
    final q = archived ? '?archived=true' : '';
    final res = await _api.get('/v1/conversations$q');
    final list = (res['conversations'] as List<dynamic>? ?? [])
        .cast<Map<String, dynamic>>();
    return list.map(Conversation.fromJson).toList();
  }

  Future<Conversation> startDirect(String userId) async {
    final res = await _api.post('/v1/conversations/direct', {'user_id': userId});
    return Conversation.fromJson(res);
  }

  Future<Conversation> createGroup(String title, List<String> memberIds) async {
    final res = await _api.post('/v1/conversations/groups', {
      'title': title,
      'member_ids': memberIds,
    });
    return Conversation.fromJson(res);
  }

  Future<List<GroupMember>> listMembers(String conversationId) async {
    final res = await _api.get('/v1/conversations/$conversationId/members');
    final members = (res['members'] as List<dynamic>? ?? [])
        .cast<Map<String, dynamic>>()
        .map(GroupMember.fromJson)
        .toList();
    if (members.isNotEmpty) return members;
    return (res['member_ids'] as List<dynamic>? ?? [])
        .map((e) => GroupMember(userId: e.toString(), role: 'member'))
        .toList();
  }

  Future<List<String>> listMemberIds(String conversationId) async {
    final members = await listMembers(conversationId);
    return members.map((m) => m.userId).toList();
  }

  Future<void> addMember(String conversationId, String userId) async {
    await _api.post('/v1/conversations/$conversationId/members/$userId');
  }

  Future<void> removeMember(String conversationId, String userId) async {
    await _api.delete('/v1/conversations/$conversationId/members/$userId');
  }

  Future<void> setMemberRole(
    String conversationId,
    String userId,
    String role,
  ) async {
    await _api.post('/v1/conversations/$conversationId/members/$userId/role', {
      'role': role,
    });
  }

  Future<void> transferOwner(String conversationId, String userId) async {
    await _api.post('/v1/conversations/$conversationId/transfer-owner', {
      'user_id': userId,
    });
  }

  Future<void> updateGroup(
    String conversationId, {
    String? title,
    String? description,
    bool? joinApprovalRequired,
  }) async {
    await _api.patch('/v1/conversations/$conversationId/group', {
      if (title != null) 'title': title,
      if (description != null) 'description': description,
      if (joinApprovalRequired != null)
        'join_approval_required': joinApprovalRequired,
    });
  }

  Future<Map<String, dynamic>> createInviteLink(
    String conversationId, {
    DateTime? expiresAt,
    int? maxUses,
    bool requiresApproval = false,
  }) async {
    return _api.post('/v1/conversations/$conversationId/invite-links', {
      if (expiresAt != null) 'expires_at': expiresAt.toUtc().toIso8601String(),
      if (maxUses != null) 'max_uses': maxUses,
      'requires_approval': requiresApproval,
    });
  }

  Future<List<Map<String, dynamic>>> listInviteLinks(
    String conversationId,
  ) async {
    final res = await _api.get('/v1/conversations/$conversationId/invite-links');
    return (res['invites'] as List<dynamic>? ?? [])
        .cast<Map<String, dynamic>>();
  }

  Future<void> revokeInviteLink(String conversationId, String inviteId) async {
    await _api.delete(
      '/v1/conversations/$conversationId/invite-links/$inviteId',
    );
  }

  Future<Map<String, dynamic>> joinViaInvite(String token) async {
    return _api.post('/v1/joins', {'token': token});
  }

  Future<List<String>> listJoinRequests(String conversationId) async {
    final res =
        await _api.get('/v1/conversations/$conversationId/join-requests');
    return (res['user_ids'] as List<dynamic>? ?? [])
        .map((e) => e.toString())
        .toList();
  }

  Future<void> resolveJoinRequest(
    String conversationId,
    String userId, {
    required bool approve,
  }) async {
    final action = approve ? 'approve' : 'reject';
    await _api.post(
      '/v1/conversations/$conversationId/join-requests/$userId/$action',
    );
  }

  Future<List<ChatMessage>> listMessages(
    String conversationId, {
    int afterSeq = 0,
    String? myUserId,
    String? query,
  }) async {
    final q = query != null && query.isNotEmpty
        ? '&q=${Uri.encodeQueryComponent(query)}'
        : '';
    final res = await _api.get(
      '/v1/conversations/$conversationId/messages?after_seq=$afterSeq&limit=100$q',
    );
    final list =
        (res['messages'] as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
    return list
        .map((m) => ChatMessage.fromJson(m, myUserId: myUserId))
        .toList();
  }

  Future<List<ChatMessage>> listStarred({String? myUserId}) async {
    final res = await _api.get('/v1/messages/starred');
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
    String? replyToId,
    String? mediaId,
    String? messageType,
    bool viewOnce = false,
    String? envelopeB64,
    List<String>? mentionedUserIds,
    String? linkPreviewId,
  }) async {
    final res = await _api.post('/v1/conversations/$conversationId/messages', {
      'client_message_id': clientMessageId ?? _uuid.v4(),
      'body': body,
      if (envelopeB64 != null) 'envelope': envelopeB64,
      if (replyToId != null) 'reply_to_id': replyToId,
      if (mediaId != null) 'media_id': mediaId,
      if (messageType != null) 'message_type': messageType,
      'view_once': viewOnce,
      if (mentionedUserIds != null && mentionedUserIds.isNotEmpty)
        'mentioned_user_ids': mentionedUserIds,
      if (linkPreviewId != null) 'link_preview_id': linkPreviewId,
    });
    return ChatMessage.fromJson(res, myUserId: myUserId);
  }

  Future<ChatMessage> createPoll({
    required String conversationId,
    required String question,
    required List<String> options,
    required String myUserId,
    bool multi = false,
  }) async {
    final res = await _api.post('/v1/conversations/$conversationId/polls', {
      'client_message_id': _uuid.v4(),
      'question': question,
      'options': options,
      'multi': multi,
    });
    return ChatMessage.fromJson(res, myUserId: myUserId);
  }

  Future<void> votePoll(String messageId, String optionId) async {
    await _api.post('/v1/messages/$messageId/vote', {'option_id': optionId});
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

  Future<void> react(String messageId, String emoji, {bool add = true}) async {
    await _api.post('/v1/messages/$messageId/reactions', {
      'emoji': emoji,
      'add': add,
    });
  }

  Future<void> star(String messageId, {bool starred = true}) async {
    await _api.post('/v1/messages/$messageId/star', {'starred': starred});
  }

  Future<ChatMessage> forward({
    required String messageId,
    required String conversationId,
    required String myUserId,
  }) async {
    final res = await _api.post('/v1/messages/forward', {
      'message_id': messageId,
      'conversation_id': conversationId,
      'client_message_id': _uuid.v4(),
    });
    return ChatMessage.fromJson(res, myUserId: myUserId);
  }

  Future<void> patchConversation(
    String id, {
    int? mutedMinutes,
    bool unmute = false,
    bool? archived,
    bool? pinned,
    bool clear = false,
  }) async {
    await _api.patch('/v1/conversations/$id', {
      if (mutedMinutes != null) 'muted_minutes': mutedMinutes,
      if (unmute) 'unmute': true,
      if (archived != null) 'archived': archived,
      if (pinned != null) 'pinned': pinned,
      if (clear) 'clear': true,
    });
  }

  Future<void> setDisappearing(String conversationId, int seconds) async {
    await _api.post('/v1/conversations/$conversationId/disappearing', {
      'seconds': seconds,
    });
  }

  Future<Map<String, dynamic>> presence(String userId) async {
    return _api.get('/v1/users/$userId/presence');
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

  Future<void> markUnread(String conversationId) async {
    await _api.post('/v1/conversations/$conversationId/unread');
  }

  Future<List<MessageSearchHit>> searchMessages(String query, {int limit = 30}) async {
    final q = Uri.encodeQueryComponent(query.trim());
    if (q.isEmpty) return [];
    final res = await _api.get('/v1/search/messages?q=$q&limit=$limit');
    return (res['results'] as List<dynamic>? ?? [])
        .cast<Map<String, dynamic>>()
        .map(MessageSearchHit.fromJson)
        .toList();
  }

  Future<List<CallLogEntry>> listCalls() async {
    final res = await _api.get('/v1/calls');
    return (res['calls'] as List<dynamic>? ?? [])
        .cast<Map<String, dynamic>>()
        .map(CallLogEntry.fromJson)
        .toList();
  }

  Future<String> wsTicket() async {
    final res = await _api.post('/v1/ws/ticket');
    return res['ticket'] as String;
  }

  Future<Map<String, dynamic>> createMedia(String contentType) async {
    return _api.post('/v1/media/upload-url', {'content_type': contentType});
  }

  Future<Map<String, dynamic>> completeMedia(String id, int byteSize) async {
    return _api.post('/v1/media/$id/complete', {'byte_size': byteSize});
  }

  Future<Map<String, dynamic>> getMedia(String id) async {
    return _api.get('/v1/media/$id');
  }

  Future<List<int>> downloadMediaBytes(String id) async {
    final meta = await getMedia(id);
    final url = (meta['download_url'] as String?) ?? '/v1/media/$id/download';
    return _api.getBytes(url);
  }

  /// Create → PUT bytes → complete.
  Future<String> uploadLocalFile(File file, String contentType) async {
    final created = await createMedia(contentType);
    final id = created['id'] as String;
    final uploadUrl = (created['upload_url'] as String?) ?? '/v1/media/$id/upload';
    final bytes = await file.readAsBytes();
    await _api.putBytes(uploadUrl, bytes, contentType);
    await completeMedia(id, bytes.length);
    return id;
  }

  Future<Map<String, dynamic>> fetchLinkPreview(String url) async {
    return _api.post('/v1/link-previews', {'url': url});
  }

  Future<void> registerPush(String provider, String token) async {
    await _api.post('/v1/push/tokens', {
      'provider': provider,
      'token': token,
    });
  }

  Future<void> unregisterPush() async {
    await _api.delete('/v1/push/tokens');
  }

  Future<List<Map<String, dynamic>>> statusFeed() async {
    final res = await _api.get('/v1/status');
    return (res['statuses'] as List<dynamic>? ?? [])
        .cast<Map<String, dynamic>>();
  }

  Future<void> postStatus(String body) async {
    await _api.post('/v1/status', {'body': body});
  }

  Future<void> viewStatus(String id) async {
    await _api.post('/v1/status/$id/view');
  }

  Future<Map<String, dynamic>> startCall({
    required String conversationId,
    required String kind,
    String sdpOffer = 'relay-offer',
    String? calleeUserId,
  }) async {
    return _api.post('/v1/calls', {
      'conversation_id': conversationId,
      'kind': kind,
      'sdp_offer': sdpOffer,
      if (calleeUserId != null) 'callee_user_id': calleeUserId,
    });
  }

  Future<Map<String, dynamic>> updateCall(
    String callId, {
    required String status,
    String sdpAnswer = '',
  }) async {
    return _api.post('/v1/calls/$callId', {
      'status': status,
      'sdp_answer': sdpAnswer,
    });
  }

  Future<void> sendCallIce(String callId, String candidate) async {
    await _api.post('/v1/calls/$callId/ice', {'candidate': candidate});
  }

  Future<void> putKeyBundle(Map<String, dynamic> bundle) async {
    await _api.put('/v1/devices/me/keys', bundle);
  }

  Future<void> putPrekeys(Map<String, String> keys) async {
    await _api.post('/v1/devices/me/prekeys', {'keys': keys});
  }

  Future<Map<String, dynamic>> getKeyBundle(String userId) async {
    return _api.get('/v1/users/$userId/key-bundle');
  }

  Future<List<Map<String, dynamic>>> getKeyBundlesForEncrypt(String userId) async {
    final res = await _api.get('/v1/users/$userId/key-bundles/encrypt');
    return (res['bundles'] as List<dynamic>? ?? [])
        .cast<Map<String, dynamic>>();
  }

  Future<void> setConversationE2ee(String conversationId, bool required) async {
    await _api.post('/v1/conversations/$conversationId/e2ee', {
      'required': required,
    });
  }

  Future<void> ackSafetyNumber(String peerUserId, String fingerprint) async {
    await _api.post('/v1/safety-numbers/ack', {
      'peer_user_id': peerUserId,
      'fingerprint': fingerprint,
    });
  }

  Future<Map<String, dynamic>> createBackup({
    String contentType = 'application/octet-stream',
    String label = '',
  }) async {
    return _api.post('/v1/backups', {
      'content_type': contentType,
      'label': label,
    });
  }

  Future<void> uploadBackupBytes(
    String pathOrUrl,
    List<int> bytes,
    String contentType,
  ) async {
    await _api.putBytes(pathOrUrl, bytes, contentType);
  }

  Future<Map<String, dynamic>> latestBackup() async {
    return _api.get('/v1/backups/latest');
  }

  Future<List<Map<String, dynamic>>> listBackups() async {
    final res = await _api.get('/v1/backups');
    return (res['backups'] as List<dynamic>? ?? [])
        .cast<Map<String, dynamic>>();
  }

  Future<List<int>> downloadBackupBytes(String id) async {
    return _api.getBytes('/v1/backups/$id/download');
  }

  Future<void> blockUser(String userId) async {
    await _api.post('/v1/blocks', {'user_id': userId});
  }

  Future<List<Map<String, dynamic>>> listCommunities() async {
    final res = await _api.get('/v1/communities');
    return (res['communities'] as List<dynamic>? ?? [])
        .cast<Map<String, dynamic>>();
  }

  Future<Map<String, dynamic>> createCommunity(
    String name, {
    String description = '',
  }) async {
    return _api.post('/v1/communities', {
      'name': name,
      'description': description,
    });
  }

  Future<Map<String, dynamic>> getCommunity(String id) async {
    return _api.get('/v1/communities/$id');
  }

  Future<void> linkCommunityGroup(String communityId, String conversationId) async {
    await _api.post('/v1/communities/$communityId/groups', {
      'conversation_id': conversationId,
    });
  }

  Future<void> unlinkCommunityGroup(
    String communityId,
    String conversationId,
  ) async {
    await _api.delete('/v1/communities/$communityId/groups/$conversationId');
  }

  Future<List<Map<String, dynamic>>> listStickerPacks() async {
    final res = await _api.get('/v1/stickers/packs');
    return (res['packs'] as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
  }

  Future<Map<String, dynamic>> getStickerPack(String id) async {
    return _api.get('/v1/stickers/packs/$id');
  }

  Future<List<Map<String, dynamic>>> searchGifs(String query, {int limit = 12}) async {
    final q = Uri.encodeQueryComponent(query);
    final res = await _api.get('/v1/gifs/search?q=$q&limit=$limit');
    return (res['gifs'] as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
  }

  Future<Map<String, dynamic>> createDeviceLinkCode() async {
    return _api.post('/v1/devices/link-code', {});
  }

  Future<Map<String, dynamic>> redeemDeviceLink({
    required String code,
    String platform = 'android',
    String deviceName = 'Linked device',
  }) async {
    return _api.post('/v1/auth/device-link', {
      'code': code,
      'platform': platform,
      'device_name': deviceName,
    });
  }

  Future<List<Map<String, dynamic>>> discoverChannels({String q = ''}) async {
    final query = Uri.encodeQueryComponent(q);
    final res = await _api.get('/v1/channels?q=$query');
    return (res['channels'] as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
  }

  Future<List<Map<String, dynamic>>> followingChannels() async {
    final res = await _api.get('/v1/channels/following');
    return (res['channels'] as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
  }

  Future<Map<String, dynamic>> createChannel({
    required String name,
    required String handle,
    String description = '',
  }) async {
    return _api.post('/v1/channels', {
      'name': name,
      'handle': handle,
      'description': description,
    });
  }

  Future<Map<String, dynamic>> getChannel(String id) async {
    return _api.get('/v1/channels/$id');
  }

  Future<void> followChannel(String id) async {
    await _api.post('/v1/channels/$id/follow', {});
  }

  Future<void> unfollowChannel(String id) async {
    await _api.delete('/v1/channels/$id/follow');
  }

  Future<List<Map<String, dynamic>>> channelPosts(String id) async {
    final res = await _api.get('/v1/channels/$id/posts');
    return (res['posts'] as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
  }

  Future<Map<String, dynamic>> createChannelPost(
    String id,
    String body, {
    String? mediaId,
  }) async {
    return _api.post('/v1/channels/$id/posts', {
      'body': body,
      if (mediaId != null) 'media_id': mediaId,
    });
  }

  Future<Map<String, int>> reactChannelPost(String postId, String emoji) async {
    final res = await _api.post('/v1/channels/posts/$postId/reactions', {
      'emoji': emoji,
    });
    final raw = res['reactions'] as Map<String, dynamic>? ?? {};
    return raw.map((k, v) => MapEntry(k, (v as num).toInt()));
  }

  Future<void> postStatusRich(
    String body, {
    String? mediaId,
    String musicTitle = '',
    String? mentionedConversationId,
  }) async {
    await _api.post('/v1/status', {
      'body': body,
      if (mediaId != null) 'media_id': mediaId,
      if (musicTitle.isNotEmpty) 'music_title': musicTitle,
      if (mentionedConversationId != null)
        'mentioned_conversation_id': mentionedConversationId,
    });
  }

  // --- High-impact ---

  Future<List<Map<String, dynamic>>> listChatLists() async {
    final res = await _api.get('/v1/lists');
    return (res['lists'] as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
  }

  Future<Map<String, dynamic>> createChatList(
    String name,
    List<String> conversationIds,
  ) async {
    return _api.post('/v1/lists', {
      'name': name,
      'conversation_ids': conversationIds,
    });
  }

  Future<List<String>> listChatListMembers(String listId) async {
    final res = await _api.get('/v1/lists/$listId');
    return (res['conversation_ids'] as List<dynamic>? ?? [])
        .map((e) => e.toString())
        .toList();
  }

  Future<void> deleteChatList(String listId) async {
    await _api.delete('/v1/lists/$listId');
  }

  Future<List<Map<String, dynamic>>> listScheduledMessages() async {
    final res = await _api.get('/v1/scheduled/messages');
    return (res['scheduled'] as List<dynamic>? ?? [])
        .cast<Map<String, dynamic>>();
  }

  Future<Map<String, dynamic>> scheduleMessage({
    required String conversationId,
    required String body,
    required DateTime runAt,
  }) async {
    return _api.post('/v1/scheduled/messages', {
      'conversation_id': conversationId,
      'body': body,
      'run_at': runAt.toUtc().toIso8601String(),
    });
  }

  Future<void> cancelScheduledMessage(String id) async {
    await _api.delete('/v1/scheduled/messages/$id');
  }

  Future<List<Map<String, dynamic>>> listScheduledCalls() async {
    final res = await _api.get('/v1/scheduled/calls');
    return (res['scheduled'] as List<dynamic>? ?? [])
        .cast<Map<String, dynamic>>();
  }

  Future<Map<String, dynamic>> scheduleCall({
    required String conversationId,
    required DateTime runAt,
    String kind = 'voice',
  }) async {
    return _api.post('/v1/scheduled/calls', {
      'conversation_id': conversationId,
      'kind': kind,
      'run_at': runAt.toUtc().toIso8601String(),
    });
  }

  Future<void> cancelScheduledCall(String id) async {
    await _api.delete('/v1/scheduled/calls/$id');
  }

  Future<List<Map<String, dynamic>>> listCommunityEvents(String communityId) async {
    final res = await _api.get('/v1/communities/$communityId/events');
    return (res['events'] as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
  }

  Future<Map<String, dynamic>> createCommunityEvent({
    required String communityId,
    required String title,
    required DateTime startsAt,
    String description = '',
    DateTime? endsAt,
  }) async {
    return _api.post('/v1/communities/$communityId/events', {
      'title': title,
      'description': description,
      'starts_at': startsAt.toUtc().toIso8601String(),
      if (endsAt != null) 'ends_at': endsAt.toUtc().toIso8601String(),
    });
  }

  Future<void> rsvpCommunityEvent(
    String communityId,
    String eventId,
    String response,
  ) async {
    await _api.post('/v1/communities/$communityId/events/$eventId/rsvp', {
      'response': response,
    });
  }

  Future<List<Map<String, dynamic>>> listAnnouncements(String communityId) async {
    final res = await _api.get('/v1/communities/$communityId/announcements');
    return (res['announcements'] as List<dynamic>? ?? [])
        .cast<Map<String, dynamic>>();
  }

  Future<Map<String, dynamic>> createAnnouncement(
    String communityId,
    String body,
  ) async {
    return _api.post('/v1/communities/$communityId/announcements', {
      'body': body,
    });
  }

  Future<Map<String, dynamic>> startVoiceRoom(
    String conversationId, {
    String title = 'Voice chat',
  }) async {
    return _api.post('/v1/voice-rooms', {
      'conversation_id': conversationId,
      'title': title,
    });
  }

  Future<Map<String, dynamic>?> voiceRoomForConversation(
    String conversationId,
  ) async {
    try {
      return await _api.get(
        '/v1/voice-rooms/by-conversation/$conversationId',
      );
    } on ApiException catch (e) {
      if (e.statusCode == 404) return null;
      rethrow;
    }
  }

  Future<Map<String, dynamic>> joinVoiceRoom(String roomId) async {
    return _api.post('/v1/voice-rooms/$roomId/join', {});
  }

  Future<void> leaveVoiceRoom(String roomId) async {
    await _api.post('/v1/voice-rooms/$roomId/leave', {});
  }

  Future<void> closeVoiceRoom(String roomId) async {
    await _api.post('/v1/voice-rooms/$roomId/close', {});
  }

  Future<Map<String, dynamic>> startGroupCall({
    required String conversationId,
    required String kind,
    String sdpOffer = 'relay-offer',
  }) async {
    return _api.post('/v1/calls/group', {
      'conversation_id': conversationId,
      'kind': kind,
      'sdp_offer': sdpOffer,
    });
  }

  Future<Map<String, dynamic>> createCallLink({
    required String conversationId,
    String kind = 'voice',
  }) async {
    return _api.post('/v1/calls/link', {
      'conversation_id': conversationId,
      'kind': kind,
    });
  }

  Future<Map<String, dynamic>> joinCallLink(String token) async {
    return _api.post('/v1/calls/link/$token/join', {});
  }

  Future<Map<String, dynamic>> companionSync({int afterSeq = 0}) async {
    return _api.get('/v1/sync/companion?after_seq=$afterSeq');
  }

  Future<int> clearConversationMedia(String conversationId) async {
    final res =
        await _api.post('/v1/conversations/$conversationId/clear-media', {});
    return (res['hidden'] as num?)?.toInt() ?? 0;
  }

  Future<Map<String, dynamic>> translateText(
    String text, {
    String targetLanguage = 'en',
  }) async {
    return _api.post('/v1/translate', {
      'text': text,
      'target_language': targetLanguage,
    });
  }

  // --- Medium impact ---

  Future<Map<String, dynamic>> messageInfo(String messageId) async {
    return _api.get('/v1/messages/$messageId/info');
  }

  Future<List<Map<String, dynamic>>> messageEdits(String messageId) async {
    final res = await _api.get('/v1/messages/$messageId/edits');
    return (res['edits'] as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
  }

  Future<Map<String, dynamic>> getTheme(String conversationId) async {
    return _api.get('/v1/conversations/$conversationId/theme');
  }

  Future<Map<String, dynamic>> setTheme(
    String conversationId, {
    String wallpaperKey = 'default',
    String wallpaperUrl = '',
    String bubbleTint = '',
  }) async {
    return _api.put('/v1/conversations/$conversationId/theme', {
      'wallpaper_key': wallpaperKey,
      'wallpaper_url': wallpaperUrl,
      'bubble_tint': bubbleTint,
    });
  }

  Future<ChatMessage> sendLocation({
    required String conversationId,
    required String myUserId,
    required double lat,
    required double lng,
    String label = '',
    int liveMinutes = 0,
  }) async {
    final res = await _api.post('/v1/conversations/$conversationId/location', {
      'lat': lat,
      'lng': lng,
      'label': label,
      'live_minutes': liveMinutes,
      'client_message_id': _uuid.v4(),
    });
    return ChatMessage.fromJson(res, myUserId: myUserId);
  }

  Future<ChatMessage> sendContactCard({
    required String conversationId,
    required String myUserId,
    required String name,
    String email = '',
    String phone = '',
    String? userId,
  }) async {
    final res = await _api.post('/v1/conversations/$conversationId/contact', {
      'contact': {
        'name': name,
        'email': email,
        'phone': phone,
        if (userId != null) 'user_id': userId,
      },
      'client_message_id': _uuid.v4(),
    });
    return ChatMessage.fromJson(res, myUserId: myUserId);
  }

  Future<ChatMessage> sendAlbum({
    required String conversationId,
    required String myUserId,
    required List<String> mediaIds,
    String caption = '',
  }) async {
    final res = await _api.post('/v1/conversations/$conversationId/album', {
      'media_ids': mediaIds,
      'caption': caption,
      'client_message_id': _uuid.v4(),
    });
    return ChatMessage.fromJson(res, myUserId: myUserId);
  }

  Future<List<Map<String, dynamic>>> listConvEvents(String conversationId) async {
    final res = await _api.get('/v1/conversations/$conversationId/events');
    return (res['events'] as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
  }

  Future<Map<String, dynamic>> createConvEvent({
    required String conversationId,
    required String title,
    required DateTime startsAt,
    String description = '',
  }) async {
    return _api.post('/v1/conversations/$conversationId/events', {
      'title': title,
      'description': description,
      'starts_at': startsAt.toUtc().toIso8601String(),
    });
  }

  Future<void> rsvpConvEvent(
    String conversationId,
    String eventId,
    String response, {
    int plusOnes = 0,
  }) async {
    await _api.post(
      '/v1/conversations/$conversationId/events/$eventId/rsvp',
      {'response': response, 'plus_ones': plusOnes},
    );
  }

  Future<Map<String, dynamic>> conversationStorage(String conversationId) async {
    return _api.get('/v1/conversations/$conversationId/storage');
  }

  Future<Map<String, dynamic>> exportChat(String conversationId) async {
    return _api.post('/v1/conversations/$conversationId/export', {});
  }

  Future<List<Map<String, dynamic>>> listBroadcasts() async {
    final res = await _api.get('/v1/broadcasts');
    return (res['lists'] as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
  }

  Future<Map<String, dynamic>> createBroadcast(
    String name,
    List<String> memberIds,
  ) async {
    return _api.post('/v1/broadcasts', {
      'name': name,
      'member_ids': memberIds,
    });
  }

  Future<void> deleteBroadcast(String id) async {
    await _api.delete('/v1/broadcasts/$id');
  }

  Future<int> sendBroadcast(String id, String body) async {
    final res = await _api.post('/v1/broadcasts/$id/send', {'body': body});
    return (res['sent'] as num?)?.toInt() ?? 0;
  }

  Future<Map<String, dynamic>> leaveMissedCallNote({
    required String callId,
    required String kind,
    String body = '',
    String? mediaId,
  }) async {
    return _api.post('/v1/calls/$callId/missed-note', {
      'kind': kind,
      'body': body,
      if (mediaId != null) 'media_id': mediaId,
    });
  }

  Future<List<Map<String, dynamic>>> missedCallNotes(String callId) async {
    final res = await _api.get('/v1/calls/$callId/missed-notes');
    return (res['notes'] as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
  }

  Future<List<Map<String, dynamic>>> suggestStickers(String emoji) async {
    final q = Uri.encodeQueryComponent(emoji);
    final res = await _api.get('/v1/stickers/suggest?emoji=$q');
    return (res['stickers'] as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
  }

  Future<List<Map<String, dynamic>>> myStickers() async {
    final res = await _api.get('/v1/stickers/mine');
    return (res['stickers'] as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
  }

  Future<Map<String, dynamic>> createMySticker({
    String emoji = '',
    String imageUrl = '',
    String? mediaId,
  }) async {
    return _api.post('/v1/stickers/mine', {
      'emoji': emoji,
      'image_url': imageUrl,
      if (mediaId != null) 'media_id': mediaId,
    });
  }

  // --- Polish pack (API 1.7) ---

  Future<Map<String, dynamic>> getConversationPrivacy(String conversationId) async {
    return _api.get('/v1/conversations/$conversationId/privacy');
  }

  Future<Map<String, dynamic>> setConversationPrivacy(
    String conversationId, {
    bool restricted = false,
    bool blockExport = false,
    bool blockLinkedDevices = false,
    bool disableAi = false,
    bool preventGallerySave = false,
  }) async {
    return _api.put('/v1/conversations/$conversationId/privacy', {
      'restricted': restricted,
      'block_export': blockExport,
      'block_linked_devices': blockLinkedDevices,
      'disable_ai': disableAi,
      'prevent_gallery_save': preventGallerySave,
    });
  }

  Future<List<Map<String, dynamic>>> themePresets() async {
    final res = await _api.get('/v1/theme-presets');
    return (res['presets'] as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
  }

  Future<Map<String, dynamic>> applyThemePreset(
    String conversationId,
    String key,
  ) async {
    return _api.post('/v1/conversations/$conversationId/theme/preset', {
      'key': key,
    });
  }

  Future<Map<String, dynamic>> createTransferPackage() async {
    return _api.post('/v1/transfer/create', {});
  }

  Future<Map<String, dynamic>> redeemTransferPackage(
    String code, {
    String deviceLabel = 'imported-device',
  }) async {
    return _api.post('/v1/transfer/redeem', {
      'code': code,
      'device_label': deviceLabel,
    });
  }

  Future<List<Map<String, dynamic>>> listHighlights(String conversationId) async {
    final res = await _api.get('/v1/conversations/$conversationId/highlights');
    return (res['highlights'] as List<dynamic>? ?? [])
        .cast<Map<String, dynamic>>();
  }

  Future<Map<String, dynamic>> addHighlight(
    String conversationId,
    String messageId, {
    String note = '',
  }) async {
    return _api.post('/v1/conversations/$conversationId/highlights', {
      'message_id': messageId,
      'note': note,
    });
  }

  Future<void> removeHighlight(String conversationId, String highlightId) async {
    await _api.delete(
      '/v1/conversations/$conversationId/highlights/$highlightId',
    );
  }

  Future<Map<String, dynamic>> groupOnline(String conversationId) async {
    return _api.get('/v1/conversations/$conversationId/online');
  }

  Future<Map<String, dynamic>> openViewOnce(String messageId) async {
    return _api.post('/v1/messages/$messageId/view-once/open', {});
  }

  Future<List<Map<String, dynamic>>> stickerMakerItems() async {
    final res = await _api.get('/v1/stickers/maker');
    return (res['items'] as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
  }

  Future<Map<String, dynamic>> createStickerMaker({
    String kind = 'static',
    String emoji = '✨',
    String imageUrl = '',
    String? sourceMediaId,
    int frames = 1,
  }) async {
    return _api.post('/v1/stickers/maker', {
      'kind': kind,
      'emoji': emoji,
      'image_url': imageUrl,
      if (sourceMediaId != null) 'source_media_id': sourceMediaId,
      'frames': frames,
    });
  }

  Future<Map<String, dynamic>> pollVoters(String messageId) async {
    return _api.get('/v1/messages/$messageId/poll/voters');
  }

  Future<Map<String, dynamic>> createGroupFromPoll({
    required String messageId,
    required String optionId,
    String title = '',
  }) async {
    return _api.post('/v1/messages/$messageId/poll/create-group', {
      'option_id': optionId,
      'title': title,
    });
  }

  Future<Map<String, dynamic>> leaveRichMissedCallNote({
    required String callId,
    required String kind,
    String body = '',
    String? mediaId,
    int durationMs = 0,
    String transcript = '',
  }) async {
    return _api.post('/v1/calls/$callId/missed-note/rich', {
      'kind': kind,
      'body': body,
      if (mediaId != null) 'media_id': mediaId,
      'duration_ms': durationMs,
      'transcript': transcript,
    });
  }
}
