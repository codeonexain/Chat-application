class Conversation {
  const Conversation({
    required this.id,
    required this.participantIds,
    required this.title,
    this.subtitle = '',
    this.lastMessage = '',
    this.updatedAt,
    this.unreadCount = 0,
    this.accentHue = 200,
  });

  final String id;
  final List<String> participantIds;
  final String title;
  final String subtitle;
  final String lastMessage;
  final DateTime? updatedAt;
  final int unreadCount;
  final double accentHue;

  Conversation copyWith({
    String? lastMessage,
    DateTime? updatedAt,
    int? unreadCount,
    String? title,
    String? subtitle,
  }) {
    return Conversation(
      id: id,
      participantIds: participantIds,
      title: title ?? this.title,
      subtitle: subtitle ?? this.subtitle,
      lastMessage: lastMessage ?? this.lastMessage,
      updatedAt: updatedAt ?? this.updatedAt,
      unreadCount: unreadCount ?? this.unreadCount,
      accentHue: accentHue,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'participantIds': participantIds,
        'title': title,
        'subtitle': subtitle,
        'lastMessage': lastMessage,
        'updatedAt': updatedAt?.toIso8601String(),
        'unreadCount': unreadCount,
        'accentHue': accentHue,
      };

  factory Conversation.fromJson(Map<String, dynamic> json) => Conversation(
        id: json['id'] as String,
        participantIds: (json['participantIds'] as List<dynamic>)
            .map((e) => e as String)
            .toList(),
        title: json['title'] as String,
        subtitle: (json['subtitle'] as String?) ?? '',
        lastMessage: (json['lastMessage'] as String?) ?? '',
        updatedAt: json['updatedAt'] != null
            ? DateTime.parse(json['updatedAt'] as String)
            : null,
        unreadCount: (json['unreadCount'] as int?) ?? 0,
        accentHue: (json['accentHue'] as num?)?.toDouble() ?? 200,
      );
}
