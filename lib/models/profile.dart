class Profile {
  final String id;
  final String username;
  final String displayName;
  final DateTime createdAt;

  Profile({
    required this.id,
    required this.username,
    required this.displayName,
    required this.createdAt,
  });

  factory Profile.fromJson(Map<String, dynamic> json) {
    return Profile(
      id: json['id'] as String,
      username: json['username'] as String,
      displayName: json['display_name'] as String? ?? json['username'] as String,
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }
}
