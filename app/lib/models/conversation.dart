class Conversation {
  const Conversation({
    required this.id,
    required this.title,
    this.peerUserId = '',
    this.lastMessage = '',
    this.lastMessageType = 'text',
    this.lastSenderId = '',
    this.lastDeliveryState = '',
    this.lastSeq = 0,
    this.unreadCount = 0,
    this.updatedAt,
    this.accentHue = 200,
    this.pinned = false,
    this.archived = false,
    this.muted = false,
    this.type = 'direct',
    this.e2eeRequired = false,
    this.description = '',
    this.joinApprovalRequired = false,
    this.memberRole = '',
  });

  final String id;
  final String title;
  final String peerUserId;
  final String lastMessage;
  final String lastMessageType;
  final String lastSenderId;
  final String lastDeliveryState;
  final int lastSeq;
  final int unreadCount;
  final DateTime? updatedAt;
  final double accentHue;
  final bool pinned;
  final bool archived;
  final bool muted;
  final String type;
  final bool e2eeRequired;
  final String description;
  final bool joinApprovalRequired;
  final String memberRole;

  bool get isGroup => type == 'group';
  bool get canManageGroup =>
      memberRole == 'owner' || memberRole == 'admin';

  String previewLabel({String? myUserId, bool typing = false}) {
    if (typing) return 'typing…';
    final raw = lastMessage.trim();
    String body;
    if (raw.isNotEmpty) {
      body = raw;
    } else {
      switch (lastMessageType) {
        case 'voice':
          body = 'Voice message';
        case 'media':
          body = 'Photo';
        case 'sticker':
          body = 'Sticker';
        case 'gif':
          body = 'GIF';
        case 'poll':
          body = 'Poll';
        case 'system':
          body = 'System update';
        default:
          body = '';
      }
    }
    if (body.isEmpty) return '';
    if (myUserId != null && lastSenderId == myUserId) {
      return 'You: $body';
    }
    return body;
  }

  Conversation copyWith({
    String? title,
    String? lastMessage,
    String? lastMessageType,
    String? lastSenderId,
    String? lastDeliveryState,
    int? lastSeq,
    int? unreadCount,
    DateTime? updatedAt,
    bool? pinned,
    bool? archived,
    bool? muted,
    bool? e2eeRequired,
    String? description,
    bool? joinApprovalRequired,
    String? memberRole,
  }) {
    return Conversation(
      id: id,
      title: title ?? this.title,
      peerUserId: peerUserId,
      lastMessage: lastMessage ?? this.lastMessage,
      lastMessageType: lastMessageType ?? this.lastMessageType,
      lastSenderId: lastSenderId ?? this.lastSenderId,
      lastDeliveryState: lastDeliveryState ?? this.lastDeliveryState,
      lastSeq: lastSeq ?? this.lastSeq,
      unreadCount: unreadCount ?? this.unreadCount,
      updatedAt: updatedAt ?? this.updatedAt,
      accentHue: accentHue,
      pinned: pinned ?? this.pinned,
      archived: archived ?? this.archived,
      muted: muted ?? this.muted,
      type: type,
      e2eeRequired: e2eeRequired ?? this.e2eeRequired,
      description: description ?? this.description,
      joinApprovalRequired:
          joinApprovalRequired ?? this.joinApprovalRequired,
      memberRole: memberRole ?? this.memberRole,
    );
  }

  factory Conversation.fromJson(Map<String, dynamic> json) {
    final title = (json['title'] as String?)?.isNotEmpty == true
        ? json['title'] as String
        : (json['peer_name'] as String? ?? 'Chat');
    final peer = json['peer_user_id'] as String? ?? '';
    return Conversation(
      id: json['id'] as String,
      title: title,
      peerUserId: peer,
      lastMessage: json['last_message'] as String? ?? '',
      lastMessageType: json['last_message_type'] as String? ?? 'text',
      lastSenderId: json['last_sender_id'] as String? ?? '',
      lastDeliveryState: json['last_delivery_state'] as String? ?? '',
      lastSeq: (json['last_seq'] as num?)?.toInt() ?? 0,
      unreadCount: (json['unread_count'] as num?)?.toInt() ?? 0,
      updatedAt: json['updated_at'] != null
          ? DateTime.tryParse(json['updated_at'] as String)
          : null,
      accentHue: (peer.hashCode % 360).abs().toDouble(),
      pinned: json['pinned_at'] != null,
      archived: json['archived_at'] != null,
      muted: json['muted_until'] != null,
      type: json['type'] as String? ?? 'direct',
      e2eeRequired: json['e2ee_required'] as bool? ?? false,
      description: json['description'] as String? ?? '',
      joinApprovalRequired: json['join_approval_required'] as bool? ?? false,
      memberRole: json['member_role'] as String? ?? '',
    );
  }
}

class MessageSearchHit {
  const MessageSearchHit({
    required this.messageId,
    required this.conversationId,
    required this.conversationTitle,
    required this.senderId,
    required this.body,
    required this.seq,
    this.createdAt,
    this.messageType = 'text',
  });

  final String messageId;
  final String conversationId;
  final String conversationTitle;
  final String senderId;
  final String body;
  final int seq;
  final DateTime? createdAt;
  final String messageType;

  factory MessageSearchHit.fromJson(Map<String, dynamic> json) {
    return MessageSearchHit(
      messageId: json['message_id'] as String? ?? '',
      conversationId: json['conversation_id'] as String? ?? '',
      conversationTitle: json['conversation_title'] as String? ?? 'Chat',
      senderId: json['sender_id'] as String? ?? '',
      body: json['body'] as String? ?? '',
      seq: (json['seq'] as num?)?.toInt() ?? 0,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'] as String)
          : null,
      messageType: json['message_type'] as String? ?? 'text',
    );
  }
}

class CallLogEntry {
  const CallLogEntry({
    required this.id,
    required this.conversationId,
    required this.callerId,
    required this.calleeId,
    required this.kind,
    required this.status,
    this.createdAt,
    this.endedAt,
  });

  final String id;
  final String conversationId;
  final String callerId;
  final String calleeId;
  final String kind;
  final String status;
  final DateTime? createdAt;
  final DateTime? endedAt;

  factory CallLogEntry.fromJson(Map<String, dynamic> json) {
    return CallLogEntry(
      id: json['id'] as String? ?? '',
      conversationId: json['conversation_id'] as String? ?? '',
      callerId: json['caller_id'] as String? ?? '',
      calleeId: json['callee_id'] as String? ?? '',
      kind: json['kind'] as String? ?? 'voice',
      status: json['status'] as String? ?? '',
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'] as String)
          : null,
      endedAt: json['ended_at'] != null
          ? DateTime.tryParse(json['ended_at'] as String)
          : null,
    );
  }
}
