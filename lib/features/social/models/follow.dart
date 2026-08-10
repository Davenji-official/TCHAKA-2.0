// lib/features/social/models/follow.dart

class Follow {
  final String followerId;
  final String followingId;
  final DateTime createdAt;

  Follow({required this.followerId, required this.followingId, required this.createdAt});

  factory Follow.fromMap(Map<String, dynamic> m) {
    return Follow(
      followerId: m['follower_id'] as String,
      followingId: m['following_id'] as String,
      createdAt: DateTime.parse(m['created_at'] as String),
    );
  }

  Map<String, dynamic> toMap() => {
        'follower_id': followerId,
        'following_id': followingId,
        'created_at': createdAt.toIso8601String(),
      };
}
