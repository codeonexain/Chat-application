class GroupMember {
  const GroupMember({required this.userId, required this.role});

  final String userId;
  final String role;

  bool get isOwner => role == 'owner';
  bool get isAdmin => role == 'admin' || role == 'owner';

  factory GroupMember.fromJson(Map<String, dynamic> json) {
    return GroupMember(
      userId: json['user_id'] as String? ?? '',
      role: json['role'] as String? ?? 'member',
    );
  }
}
