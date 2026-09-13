enum SearchIntent { productSearch, businessSearch, generalKnowledge, comparison }

class SearchQuery {
  final String rawQuery;
  final SearchIntent intent;
  final String? category;
  final String? brand;
  final double? minPrice;
  final double? maxPrice;
  final String? location;
  final String? color;
  final String? condition;
  final String? keywords;

  SearchQuery({
    required this.rawQuery,
    this.intent = SearchIntent.productSearch,
    this.category,
    this.brand,
    this.minPrice,
    this.maxPrice,
    this.location,
    this.color,
    this.condition,
    this.keywords,
  });

  factory SearchQuery.fromJson(Map<String, dynamic> json, String raw) {
    return SearchQuery(
      rawQuery: raw,
      intent: _parseIntent(json['intent']),
      category: json['category'],
      brand: json['brand'],
      minPrice: json['min_price']?.toDouble(),
      maxPrice: json['max_price']?.toDouble(),
      location: json['location'],
      color: json['color'],
      condition: json['condition'],
      keywords: json['query'] ?? json['keywords'],
    );
  }

  static SearchIntent _parseIntent(String? intent) {
    switch (intent) {
      case 'business_search':
        return SearchIntent.businessSearch;
      case 'web_search':
      case 'general_knowledge':
        return SearchIntent.generalKnowledge;
      case 'comparison':
        return SearchIntent.comparison;
      default:
        return SearchIntent.productSearch;
    }
  }
}
