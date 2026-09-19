class Business {
  final String id;
  final String name;
  final String logoUrl;
  final String category;
  final String location;
  final String description;
  final bool isVerified;
  final int followers;
  final int following;
  final String? handle;
  final String? phone;
  final String? email;
  final String? website;
  final String? openingHours;
  final double? latitude;
  final double? longitude;
  final String userId;

  Business({
    required this.id,
    required this.name,
    required this.logoUrl,
    required this.category,
    required this.location,
    required this.description,
    this.isVerified = false,
    this.followers = 0,
    this.following = 0,
    this.handle,
    this.phone,
    this.email,
    this.website,
    this.openingHours,
    this.latitude,
    this.longitude,
    this.userId = '',
  });

  factory Business.fromMap(Map<String, dynamic> map) {
    return Business(
      id: map['id']?.toString() ?? '',
      name: map['name'] ?? '',
      logoUrl: map['logo_url'] ?? '',
      category: map['category'] ?? '',
      location: map['location'] ?? '',
      description: map['description'] ?? '',
      isVerified: map['is_verified'] ?? false,
      followers: map['followers'] ?? 0,
      following: map['following'] ?? 0,
      handle: map['handle'],
      phone: map['phone'],
      email: map['email'],
      website: map['website'],
      openingHours: map['opening_hours'],
      latitude: map['latitude']?.toDouble(),
      longitude: map['longitude']?.toDouble(),
      userId: map['user_id']?.toString() ?? '',
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'logo_url': logoUrl,
      'category': category,
      'location': location,
      'description': description,
      'is_verified': isVerified,
      'followers': followers,
      'following': following,
      'handle': handle,
      'phone': phone,
      'email': email,
      'website': website,
      'opening_hours': openingHours,
      'latitude': latitude,
      'longitude': longitude,
    };
  }
}
