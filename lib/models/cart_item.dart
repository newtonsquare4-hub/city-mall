class CartItem {
  final String id;
  final String userId;
  final String productId;
  final int quantity;
  final String? selectedVariant;
  final String productName;
  final String productImage;
  final double price;
  final String? businessId;
  final String businessName;
  final String businessLocation;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  CartItem({
    required this.id,
    required this.userId,
    required this.productId,
    required this.quantity,
    this.selectedVariant,
    required this.productName,
    required this.productImage,
    required this.price,
    this.businessId,
    required this.businessName,
    required this.businessLocation,
    this.createdAt,
    this.updatedAt,
  });

  double get subtotal => price * quantity;

  factory CartItem.fromMap(Map<String, dynamic> map) {
    return CartItem(
      id: map['id']?.toString() ?? '',
      userId: map['user_id']?.toString() ?? '',
      productId: map['product_id']?.toString() ?? '',
      quantity: (map['quantity'] as num?)?.toInt() ?? 1,
      selectedVariant: map['selected_variant']?.toString(),
      productName: map['product_name'] ?? '',
      productImage: map['product_image'] ?? '',
      price: (map['price'] ?? 0).toDouble(),
      businessId: map['business_id']?.toString(),
      businessName: map['business_name'] ?? 'Local Seller',
      businessLocation: map['business_location'] ?? '',
      createdAt: map['created_at'] != null ? DateTime.tryParse(map['created_at'].toString()) : null,
      updatedAt: map['updated_at'] != null ? DateTime.tryParse(map['updated_at'].toString()) : null,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'product_id': productId,
      'quantity': quantity,
      'selected_variant': selectedVariant,
      'product_name': productName,
      'product_image': productImage,
      'price': price,
      'business_id': businessId,
      'business_name': businessName,
      'business_location': businessLocation,
    };
  }

  CartItem copyWith({
    int? quantity,
    String? selectedVariant,
  }) {
    return CartItem(
      id: id,
      userId: userId,
      productId: productId,
      quantity: quantity ?? this.quantity,
      selectedVariant: selectedVariant ?? this.selectedVariant,
      productName: productName,
      productImage: productImage,
      price: price,
      businessId: businessId,
      businessName: businessName,
      businessLocation: businessLocation,
      createdAt: createdAt,
      updatedAt: updatedAt,
    );
  }
}
