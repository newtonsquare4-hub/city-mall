class BusinessLocation {
  final String id;
  final String businessId;
  final String name;
  final String address;
  final double latitude;
  final double longitude;
  final bool isDefault;
  final DateTime createdAt;

  BusinessLocation({
    required this.id,
    required this.businessId,
    required this.name,
    required this.address,
    required this.latitude,
    required this.longitude,
    this.isDefault = false,
    required this.createdAt,
  });

  factory BusinessLocation.fromMap(Map<String, dynamic> map) {
    return BusinessLocation(
      id: map['id']?.toString() ?? '',
      businessId: map['business_id']?.toString() ?? '',
      name: map['name'] ?? '',
      address: map['address'] ?? '',
      latitude: (map['latitude'] ?? 0.0).toDouble(),
      longitude: (map['longitude'] ?? 0.0).toDouble(),
      isDefault: map['is_default'] ?? false,
      createdAt: map['created_at'] != null 
          ? DateTime.parse(map['created_at']) 
          : DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'business_id': businessId,
      'name': name,
      'address': address,
      'latitude': latitude,
      'longitude': longitude,
      'is_default': isDefault,
    };
  }
}
