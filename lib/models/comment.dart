class Comment {
  final String id;
  final String productId;
  final String userId;
  final String content;
  final DateTime createdAt;
  final Map<String, dynamic>? userProfile;

  Comment({
    required this.id,
    required this.productId,
    required this.userId,
    required this.content,
    required this.createdAt,
    this.userProfile,
  });

  factory Comment.fromMap(Map<String, dynamic> map) {
    return Comment(
      id: map['id']?.toString() ?? '',
      productId: map['product_id']?.toString() ?? '',
      userId: map['user_id']?.toString() ?? '',
      content: map['content'] ?? '',
      createdAt: DateTime.parse(map['created_at'] ?? DateTime.now().toIso8601String()),
      userProfile: map['profiles'], // Joined profile if available
    );
  }
}
