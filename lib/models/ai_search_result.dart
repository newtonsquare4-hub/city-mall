import 'post.dart';

enum SearchSource { cityMall, web, ai }

class AiSearchResult {
  final String title;
  final String? description;
  final String? price;
  final String? imageUrl;
  final String? link;
  final String sourceName;
  final SearchSource source;
  final String? businessId;
  final String? productId;
  final String? location;
  final DateTime? updatedAt;

  AiSearchResult({
    required this.title,
    this.description,
    this.price,
    this.imageUrl,
    this.link,
    required this.sourceName,
    required this.source,
    this.businessId,
    this.productId,
    this.location,
    this.updatedAt,
  });

  factory AiSearchResult.fromPost(Post post) {
    return AiSearchResult(
      title: post.product.name,
      description: post.product.description,
      price: 'Tsh ${post.product.price.toInt().toString().replaceAllMapped(RegExp(r"(\d{1,3})(?=(\d{3})+(?!\d))"), (m) => "${m[1]},")}',
      imageUrl: post.product.imageUrl,
      sourceName: 'City Mall',
      source: SearchSource.cityMall,
      businessId: post.business.id,
      productId: post.product.id,
      location: post.product.location,
      updatedAt: post.product.updatedAt,
    );
  }
}
