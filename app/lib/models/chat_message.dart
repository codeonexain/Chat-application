class ReplyPreview {
  const ReplyPreview({
    required this.id,
    required this.senderId,
    required this.body,
    this.deleted = false,
  });

  final String id;
  final String senderId;
  final String body;
  final bool deleted;

  factory ReplyPreview.fromJson(Map<String, dynamic> json) {
    return ReplyPreview(
      id: json['id'] as String? ?? '',
      senderId: json['sender_id'] as String? ?? '',
      body: json['body'] as String? ?? '',
      deleted: json['deleted'] as bool? ?? false,
    );
  }
}

class MessageReaction {
  const MessageReaction({
    required this.messageId,
    required this.userId,
    required this.emoji,
  });

  final String messageId;
  final String userId;
  final String emoji;

  factory MessageReaction.fromJson(Map<String, dynamic> json) {
    return MessageReaction(
      messageId: json['message_id'] as String? ?? '',
      userId: json['user_id'] as String? ?? '',
      emoji: json['emoji'] as String? ?? '',
    );
  }
}

class LinkPreview {
  const LinkPreview({
    required this.id,
    required this.canonicalUrl,
    this.title = '',
    this.description = '',
    this.imageUrl = '',
    this.status = 'ok',
  });

  final String id;
  final String canonicalUrl;
  final String title;
  final String description;
  final String imageUrl;
  final String status;

  factory LinkPreview.fromJson(Map<String, dynamic> json) {
    return LinkPreview(
      id: json['id'] as String? ?? '',
      canonicalUrl: json['canonical_url'] as String? ?? '',
      title: json['title'] as String? ?? '',
      description: json['description'] as String? ?? '',
      imageUrl: json['image_url'] as String? ?? '',
      status: json['status'] as String? ?? 'ok',
    );
  }
}

class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.conversationId,
    required this.senderId,
    required this.body,
    required this.sentAt,
    this.seq = 0,
    this.clientMessageId,
    this.mine = false,
    this.deliveryState = 'sent',
    this.editedAt,
    this.deletedForEveryoneAt,
    this.replyToId,
    this.replyPreview,
    this.forwarded = false,
    this.starred = false,
    this.reactions = const [],
    this.messageType = 'text',
    this.mediaId,
    this.viewOnce = false,
    this.envelopeB64,
    this.localMediaPath,
    this.mediaContentType,
    this.mentionedUserIds = const [],
    this.linkPreview,
  });

  final String id;
  final String conversationId;
  final String senderId;
  final String body;
  final DateTime sentAt;
  final int seq;
  final String? clientMessageId;
  final bool mine;
  final String deliveryState;
  final DateTime? editedAt;
  final DateTime? deletedForEveryoneAt;
  final String? replyToId;
  final ReplyPreview? replyPreview;
  final bool forwarded;
  final bool starred;
  final List<MessageReaction> reactions;
  final String messageType;
  final String? mediaId;
  final bool viewOnce;
  /// Opaque E2EE envelope (base64) when body is empty server-side.
  final String? envelopeB64;
  /// Decrypted media written to a local temp path (client-only).
  final String? localMediaPath;
  final String? mediaContentType;
  final List<String> mentionedUserIds;
  final LinkPreview? linkPreview;

  bool get isSystem => messageType == 'system';

  bool get deletedForEveryone => deletedForEveryoneAt != null;

  bool get canDeleteForEveryone {
    if (!mine || deletedForEveryone) return false;
    return DateTime.now().toUtc().difference(sentAt.toUtc()) <=
        const Duration(minutes: 15);
  }

  ChatMessage copyWith({
    String? body,
    String? deliveryState,
    DateTime? editedAt,
    DateTime? deletedForEveryoneAt,
    bool? starred,
    List<MessageReaction>? reactions,
    ReplyPreview? replyPreview,
    String? envelopeB64,
    String? localMediaPath,
    String? mediaContentType,
    List<String>? mentionedUserIds,
    LinkPreview? linkPreview,
  }) {
    return ChatMessage(
      id: id,
      conversationId: conversationId,
      senderId: senderId,
      body: body ?? this.body,
      sentAt: sentAt,
      seq: seq,
      clientMessageId: clientMessageId,
      mine: mine,
      deliveryState: deliveryState ?? this.deliveryState,
      editedAt: editedAt ?? this.editedAt,
      deletedForEveryoneAt:
          deletedForEveryoneAt ?? this.deletedForEveryoneAt,
      replyToId: replyToId,
      replyPreview: replyPreview ?? this.replyPreview,
      forwarded: forwarded,
      starred: starred ?? this.starred,
      reactions: reactions ?? this.reactions,
      messageType: messageType,
      mediaId: mediaId,
      viewOnce: viewOnce,
      envelopeB64: envelopeB64 ?? this.envelopeB64,
      localMediaPath: localMediaPath ?? this.localMediaPath,
      mediaContentType: mediaContentType ?? this.mediaContentType,
      mentionedUserIds: mentionedUserIds ?? this.mentionedUserIds,
      linkPreview: linkPreview ?? this.linkPreview,
    );
  }

  factory ChatMessage.fromJson(Map<String, dynamic> json, {String? myUserId}) {
    final sender = json['sender_id'] as String? ?? '';
    final deletedAt = json['deleted_for_everyone_at'] as String?;
    final edited = json['edited_at'] as String?;
    final reply = json['reply_preview'];
    final rx = (json['reactions'] as List<dynamic>? ?? [])
        .cast<Map<String, dynamic>>()
        .map(MessageReaction.fromJson)
        .toList();
    // Go json.Marshal encodes []byte as base64 string.
    final env = json['envelope'];
    String? envelopeB64;
    if (env is String && env.isNotEmpty) {
      envelopeB64 = env;
    }
    return ChatMessage(
      id: json['id'] as String,
      conversationId: json['conversation_id'] as String? ?? '',
      senderId: sender,
      body: json['body'] as String? ?? '',
      sentAt: DateTime.tryParse(json['created_at'] as String? ?? '') ??
          DateTime.now(),
      seq: (json['seq'] as num?)?.toInt() ?? 0,
      clientMessageId: json['client_message_id'] as String?,
      mine: myUserId != null && sender == myUserId,
      deliveryState: json['delivery_state'] as String? ?? 'sent',
      editedAt: edited != null ? DateTime.tryParse(edited) : null,
      deletedForEveryoneAt:
          deletedAt != null ? DateTime.tryParse(deletedAt) : null,
      replyToId: json['reply_to_id'] as String?,
      replyPreview: reply is Map<String, dynamic>
          ? ReplyPreview.fromJson(reply)
          : null,
      forwarded: json['forwarded'] as bool? ??
          json['forwarded_from_id'] != null,
      starred: json['starred'] as bool? ?? false,
      reactions: rx,
      messageType: json['message_type'] as String? ?? 'text',
      mediaId: json['media_id'] as String?,
      viewOnce: json['view_once'] as bool? ?? false,
      envelopeB64: envelopeB64,
      localMediaPath: null,
      mediaContentType: null,
      mentionedUserIds: (json['mentioned_user_ids'] as List<dynamic>? ?? [])
          .map((e) => e.toString())
          .toList(),
      linkPreview: json['link_preview'] is Map<String, dynamic>
          ? LinkPreview.fromJson(json['link_preview'] as Map<String, dynamic>)
          : null,
    );
  }
}
