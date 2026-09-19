class Product {
  final String id;
  final String name;
  final String description;
  final double price;
  final String imageUrl;
  final String? videoUrl;
  final String? mediaType;
  final String? thumbnailUrl;
  final String category;
  final String businessId;
  final String businessName;
  final String location;
  final double? latitude;
  final double? longitude;
  final String? locationId;
  final String? visibility;
  final DateTime? updatedAt;

  Product({
    required this.id,
    required this.name,
    required this.description,
    required this.price,
    required this.imageUrl,
    this.videoUrl,
    this.mediaType,
    this.thumbnailUrl,
    required this.category,
    required this.businessId,
    required this.businessName,
    required this.location,
    this.latitude,
    this.longitude,
    this.locationId,
    this.visibility,
    this.updatedAt,
  });

  factory Product.fromMap(Map<String, dynamic> map) {
    final vUrl = map['video_url']?.toString();
    final mType = map['media_type']?.toString();
    // Infer media type if column missing: video_url present => video else image
    String? inferredType = mType;
    if (inferredType == null || inferredType.isEmpty) {
      inferredType = (vUrl != null && vUrl.isNotEmpty) ? 'video' : 'image';
    }
    return Product(
      id: map['id']?.toString() ?? '',
      name: map['title'] ?? map['name'] ?? '',
      description: map['description'] ?? '',
      price: (map['price'] ?? 0).toDouble(),
      imageUrl: map['image_url'] ?? '',
      videoUrl: vUrl,
      mediaType: inferredType,
      thumbnailUrl: map['thumbnail_url']?.toString(),
      category: map['category'] ?? '',
      businessId: (map['business_id'] ?? map['user_id'])?.toString() ?? '',
      businessName: map['business_name'] ?? '',
      location: map['location'] ?? '',
      latitude: map['latitude']?.toDouble(),
      longitude: map['longitude']?.toDouble(),
      locationId: map['location_id']?.toString(),
      visibility: map['visibility'],
      updatedAt: map['updated_at'] != null ? DateTime.parse(map['updated_at']) : map['created_at'] != null ? DateTime.parse(map['created_at']) : null,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'title': name,
      'description': description,
      'price': price,
      'image_url': imageUrl,
      'video_url': videoUrl,
      'media_type': mediaType,
      'thumbnail_url': thumbnailUrl,
      'category': category,
      'business_id': businessId,
      'business_name': businessName,
      'location': location,
      'latitude': latitude,
      'longitude': longitude,
      'location_id': locationId,
      'visibility': visibility,
    };
  }

  bool get isVideo => (mediaType == 'video') || (videoUrl != null && videoUrl!.isNotEmpty);
}
