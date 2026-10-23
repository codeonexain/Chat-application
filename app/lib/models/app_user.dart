class AppUser {
  const AppUser({
    required this.id,
    required this.name,
    required this.email,
    this.bio = '',
    this.status = 'active',
  });

  final String id;
  final String name;
  final String email;
  final String bio;
  final String status;

  String get initials {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return '?';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  AppUser copyWith({String? name, String? bio}) {
    return AppUser(
      id: id,
      name: name ?? this.name,
      email: email,
      bio: bio ?? this.bio,
      status: status,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'display_name': name,
        'email': email,
        'bio': bio,
        'status': status,
      };

  factory AppUser.fromJson(Map<String, dynamic> json) => AppUser(
        id: json['id'] as String,
        name: (json['display_name'] as String?) ??
            (json['name'] as String?) ??
            '',
        email: json['email'] as String? ?? '',
        bio: (json['bio'] as String?) ?? (json['about'] as String?) ?? '',
        status: (json['status'] as String?) ?? 'active',
      );
}
