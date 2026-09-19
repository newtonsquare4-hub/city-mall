import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/cart_item.dart';
import '../models/product.dart';

class CartService {
  final _supabase = Supabase.instance.client;

  String? get _userId => _supabase.auth.currentUser?.id;

  // Helpers to resolve businessId as uuid or null
  String? _resolveBusinessId(String raw) {
    if (raw.isEmpty) return null;
    // simple uuid check
    final uuidReg = RegExp(r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$');
    if (uuidReg.hasMatch(raw)) return raw;
    return null;
  }

  Future<List<CartItem>> getCartItems() async {
    final uid = _userId;
    if (uid == null) return [];
    try {
      final res = await _supabase
          .from('cart_items')
          .select()
          .eq('user_id', uid)
          .order('created_at', ascending: false);
      return (res as List).map((e) => CartItem.fromMap(e)).toList();
    } catch (e) {
      debugPrint('CartService.getCartItems error: $e');
      return [];
    }
  }

  Stream<List<CartItem>> watchCartItems() {
    final uid = _userId;
    if (uid == null) return Stream.value([]);
    try {
      return _supabase
          .from('cart_items')
          .stream(primaryKey: ['id'])
          .eq('user_id', uid)
          .order('created_at', ascending: false)
          .map((event) => event.map((e) => CartItem.fromMap(e)).toList());
    } catch (e) {
      debugPrint('CartService.watchCartItems error: $e');
      return Stream.value([]);
    }
  }

  Stream<int> watchCartCount() {
    return watchCartItems().map((items) => items.fold<int>(0, (sum, i) => sum + i.quantity));
  }

  Stream<double> watchSubtotal() {
    return watchCartItems().map((items) => items.fold<double>(0, (sum, i) => sum + i.subtotal));
  }

  /// Add to cart. If same product+variant exists, increments quantity.
  Future<void> addToCart(Product product, {String? selectedVariant, int quantity = 1}) async {
    final uid = _userId;
    if (uid == null) throw Exception('Please sign in to use cart');
    if (quantity <= 0) return;

    final variantKey = selectedVariant?.trim().isEmpty == true ? null : selectedVariant?.trim();

    try {
      var query = _supabase.from('cart_items').select().eq('user_id', uid).eq('product_id', product.id);
      if (variantKey == null) {
        query = query.filter('selected_variant', 'is', null);
      } else {
        query = query.eq('selected_variant', variantKey);
      }
      final existing = await query.maybeSingle();

      if (existing != null) {
        final currentQty = (existing['quantity'] as num).toInt();
        final newQty = (currentQty + quantity).clamp(1, 99);
        await _supabase.from('cart_items').update({'quantity': newQty}).eq('id', existing['id']).eq('user_id', uid);
        return;
      }

      final businessId = _resolveBusinessId(product.businessId);
      final imageForCart = product.imageUrl.isNotEmpty
          ? product.imageUrl
          : (product.thumbnailUrl ?? product.videoUrl ?? '');

      final insertData = {
        'user_id': uid,
        'product_id': product.id,
        'quantity': quantity.clamp(1, 99),
        'selected_variant': variantKey,
        'product_name': product.name,
        'product_image': imageForCart,
        'price': product.price,
        'business_id': businessId,
        'business_name': product.businessName.isNotEmpty ? product.businessName : 'Local Seller',
        'business_location': product.location,
      };
      await _supabase.from('cart_items').insert(insertData);
    } catch (e) {
      debugPrint('CartService.addToCart error: $e');
      // If unique violation due to race, try increment path
      if (e.toString().contains('duplicate') || e.toString().contains('uq_cart')) {
        try {
          var q = _supabase.from('cart_items').select().eq('user_id', uid).eq('product_id', product.id);
          if (variantKey == null) {
            q = q.filter('selected_variant', 'is', null);
          } else {
            q = q.eq('selected_variant', variantKey);
          }
          final existing = await q.maybeSingle();
          if (existing != null) {
            final currentQty = (existing['quantity'] as num).toInt();
            await _supabase.from('cart_items').update({'quantity': currentQty + quantity}).eq('id', existing['id']);
          }
        } catch (_) {}
      } else {
        rethrow;
      }
    }
  }

  Future<void> updateQuantity(String cartItemId, int newQuantity) async {
    final uid = _userId;
    if (uid == null) return;
    if (newQuantity <= 0) {
      await removeItem(cartItemId);
      return;
    }
    final clamped = newQuantity.clamp(1, 99);
    await _supabase.from('cart_items').update({'quantity': clamped}).eq('id', cartItemId).eq('user_id', uid);
  }

  Future<void> incrementQuantity(String cartItemId, int currentQty) async {
    await updateQuantity(cartItemId, currentQty + 1);
  }

  Future<void> decrementQuantity(String cartItemId, int currentQty) async {
    if (currentQty <= 1) {
      await removeItem(cartItemId);
    } else {
      await updateQuantity(cartItemId, currentQty - 1);
    }
  }

  Future<void> removeItem(String cartItemId) async {
    final uid = _userId;
    if (uid == null) return;
    await _supabase.from('cart_items').delete().eq('id', cartItemId).eq('user_id', uid);
  }

  Future<void> clearCart() async {
    final uid = _userId;
    if (uid == null) return;
    await _supabase.from('cart_items').delete().eq('user_id', uid);
  }

  // Synchronous helpers for UI when already holding list
  static double calcSubtotal(List<CartItem> items) => items.fold(0, (s, i) => s + i.subtotal);
  static int calcTotalQty(List<CartItem> items) => items.fold(0, (s, i) => s + i.quantity);

  /// Group items by businessId (fallback to businessName if id null)
  static Map<String, List<CartItem>> groupByBusiness(List<CartItem> items) {
    final Map<String, List<CartItem>> grouped = {};
    for (final item in items) {
      final key = item.businessId ?? item.businessName;
      grouped.putIfAbsent(key, () => []).add(item);
    }
    return grouped;
  }
}
