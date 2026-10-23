class Conversation {
  const Conversation({
    required this.id,
    required this.title,
    this.peerUserId = '',
    this.lastMessage = '',
    this.lastSeq = 0,
    this.unreadCount = 0,
    this.updatedAt,
    this.accentHue = 200,
  });

  final String id;
  final String title;
  final String peerUserId;
  final String lastMessage;
  final int lastSeq;
  final int unreadCount;
  final DateTime? updatedAt;
  final double accentHue;

  Conversation copyWith({
    String? lastMessage,
    int? lastSeq,
    int? unreadCount,
    DateTime? updatedAt,
  }) {
    return Conversation(
      id: id,
      title: title,
      peerUserId: peerUserId,
      lastMessage: lastMessage ?? this.lastMessage,
      lastSeq: lastSeq ?? this.lastSeq,
      unreadCount: unreadCount ?? this.unreadCount,
      updatedAt: updatedAt ?? this.updatedAt,
      accentHue: accentHue,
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
      lastSeq: (json['last_seq'] as num?)?.toInt() ?? 0,
      unreadCount: (json['unread_count'] as num?)?.toInt() ?? 0,
      updatedAt: json['updated_at'] != null
          ? DateTime.tryParse(json['updated_at'] as String)
          : null,
      accentHue: (peer.hashCode % 360).abs().toDouble(),
    );
  }
}
