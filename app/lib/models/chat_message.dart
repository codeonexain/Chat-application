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
    );
  }

  factory ChatMessage.fromJson(Map<String, dynamic> json, {String? myUserId}) {
    final sender = json['sender_id'] as String? ?? '';
    final deletedAt = json['deleted_for_everyone_at'] as String?;
    final edited = json['edited_at'] as String?;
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
    );
  }
}
