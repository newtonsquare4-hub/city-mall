import 'product.dart';
import 'business.dart';

class Post {
  final String id;
  final Business business;
  final Product product;
  final String timestamp;
  final int likes;
  final int comments;
  bool isLiked;
  bool isSaved;

  Post({
    required this.id,
    required this.business,
    required this.product,
    required this.timestamp,
    this.likes = 0,
    this.comments = 0,
    this.isLiked = false,
    this.isSaved = false,
  });

  factory Post.fromMap(Map<String, dynamic> map) {
    // Check if this map is a nested post (from a join) or a direct product record
    final isJoined = map.containsKey('products');
    final productData = isJoined ? map['products'] : map;
    final businessData = map['businesses'];

    return Post(
      id: map['id']?.toString() ?? '',
      business: businessData != null 
          ? Business.fromMap(businessData)
          : Business(
              id: (productData['business_id'] ?? productData['user_id'])?.toString() ?? 'u1', 
              name: productData['business_name'] ?? 'Local Seller', 
              logoUrl: 'https://images.unsplash.com/photo-1517841905240-472988babdf9?w=200', 
              category: productData['category'] ?? 'General', 
              location: productData['location'] ?? 'Kawe', 
              description: 'Independent seller on City Mall.'
            ),
      product: Product.fromMap(productData ?? {}),
      timestamp: map['created_at'] ?? '',
      likes: map['likes_count'] ?? 0,
      comments: map['comments_count'] ?? 0,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'business_id': business.id,
      'product_id': product.id,
    };
  }
}
