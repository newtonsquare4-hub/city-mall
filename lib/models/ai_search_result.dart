import 'post.dart';

enum SearchSource { mova, web, ai }
enum MatchType { exact, close, related, none }

class AiSearchResult {
  final String title;
  final String? description;
  final String? price;
  final String? imageUrl;
  final String? link;
  final String sourceName;
  final SearchSource source;
  final MatchType matchType;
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
    this.matchType = MatchType.none,
    this.businessId,
    this.productId,
    this.location,
    this.updatedAt,
  });

  factory AiSearchResult.fromPost(Post post, {MatchType matchType = MatchType.none}) {
    return AiSearchResult(
      title: post.product.name,
      description: post.product.description,
      price: 'Tsh ${post.product.price.toInt().toString().replaceAllMapped(RegExp(r"(\d{1,3})(?=(\d{3})+(?!\d))"), (m) => "${m[1]},")}',
      imageUrl: post.product.imageUrl,
      sourceName: post.business.name.isNotEmpty ? post.business.name : 'Mova Seller',
      source: SearchSource.mova,
      matchType: matchType,
      businessId: post.business.id,
      productId: post.product.id,
      location: post.product.location,
      updatedAt: post.product.updatedAt,
    );
  }
}
