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
  });

  final String id;
  final String conversationId;
  final String senderId;
  final String body;
  final DateTime sentAt;
  final int seq;
  final String? clientMessageId;
  final bool mine;

  factory ChatMessage.fromJson(Map<String, dynamic> json, {String? myUserId}) {
    final sender = json['sender_id'] as String? ?? '';
    return ChatMessage(
      id: json['id'] as String,
      conversationId: json['conversation_id'] as String,
      senderId: sender,
      body: json['body'] as String? ?? '',
      sentAt: DateTime.tryParse(json['created_at'] as String? ?? '') ??
          DateTime.now(),
      seq: (json['seq'] as num?)?.toInt() ?? 0,
      clientMessageId: json['client_message_id'] as String?,
      mine: myUserId != null && sender == myUserId,
    );
  }
}
