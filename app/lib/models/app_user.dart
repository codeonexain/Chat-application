class AppUser {
  const AppUser({
    required this.id,
    required this.name,
    required this.email,
    this.bio = '',
    this.status = 'active',
    this.avatarUrl,
  });

  final String id;
  final String name;
  final String email;
  final String bio;
  final String status;
  final String? avatarUrl;

  String get initials {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return '?';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  AppUser copyWith({String? name, String? bio, String? avatarUrl}) {
    return AppUser(
      id: id,
      name: name ?? this.name,
      email: email,
      bio: bio ?? this.bio,
      status: status,
      avatarUrl: avatarUrl ?? this.avatarUrl,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'display_name': name,
        'email': email,
        'bio': bio,
        'status': status,
        if (avatarUrl != null) 'avatar_url': avatarUrl,
      };

  factory AppUser.fromJson(Map<String, dynamic> json) => AppUser(
        id: json['id'] as String,
        name: (json['display_name'] as String?) ??
            (json['name'] as String?) ??
            '',
        email: json['email'] as String? ?? '',
        bio: (json['bio'] as String?) ?? (json['about'] as String?) ?? '',
        status: (json['status'] as String?) ?? 'active',
        avatarUrl: json['avatar_url'] as String?,
      );
}
