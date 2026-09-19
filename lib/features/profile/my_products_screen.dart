import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/app_theme.dart';
import '../../models/product.dart';
import '../../services/storage_service.dart';
import '../create/create_screen.dart';

class MyProductsScreen extends StatefulWidget {
  const MyProductsScreen({super.key});

  @override
  State<MyProductsScreen> createState() => _MyProductsScreenState();
}

class _MyProductsScreenState extends State<MyProductsScreen> {
  final _supabase = Supabase.instance.client;
  bool _isLoading = true;
  List<Product> _products = [];

  RealtimeChannel? _myProductsChannel;

  @override
  void initState() {
    super.initState();
    _fetchMyProducts();
    _setupRealtime();
  }

  @override
  void dispose() {
    if (_myProductsChannel != null) _supabase.removeChannel(_myProductsChannel!);
    super.dispose();
  }

  void _setupRealtime() {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) return;
    _myProductsChannel = _supabase.channel('public:my_products:$userId').onPostgresChanges(
      event: PostgresChangeEvent.all,
      schema: 'public',
      table: 'products',
      filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'user_id', value: userId),
      callback: (payload) {
        if (!mounted) return;
        
        if (payload.eventType == PostgresChangeEvent.delete) {
          final deletedId = payload.oldRecord['id']?.toString();
          if (deletedId != null) {
            setState(() {
              _products.removeWhere((p) => p.id == deletedId);
            });
          }
        } else {
          _fetchMyProductsSilently();
        }
      },
    )..subscribe();
  }

  Future<void> _fetchMyProductsSilently() async {
    try {
      final user = _supabase.auth.currentUser;
      if (user == null) return;

      final response = await _supabase
          .from('products')
          .select()
          .eq('user_id', user.id)
          .order('created_at', ascending: false);

      if (mounted) {
        setState(() {
          _products = (response as List).map((p) => Product.fromMap(p)).toList();
        });
      }
    } catch (e) {
      debugPrint('Silent refresh error: $e');
    }
  }

  Future<void> _fetchMyProducts() async {
    try {
      final user = _supabase.auth.currentUser;
      if (user == null) {
        if (mounted) setState(() => _isLoading = false);
        return;
      }

      final response = await _supabase
          .from('products')
          .select()
          .eq('user_id', user.id)
          .order('created_at', ascending: false);

      if (mounted) {
        setState(() {
          _products = (response as List).map((p) => Product.fromMap(p)).toList();
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
      debugPrint('Error fetching my products: $e');
    }
  }

  Future<void> _deleteProduct(Product product) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete this post?'),
        content: const Text('This action can\'t be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      // Optimistic UI: remove immediately, no blank card
      final removed = product;
      setState(() {
        _products.removeWhere((p) => p.id == product.id);
      });
      try {
        // 1. Hard delete from DB — must succeed, otherwise restore
        await _supabase.from('products').delete().eq('id', product.id).eq('user_id', _supabase.auth.currentUser!.id);
        // Verify deletion (throws if RLS blocked)
        final check = await _supabase.from('products').select('id').eq('id', product.id).maybeSingle();
        if (check != null) throw Exception('Delete blocked by policy');

        // 2. Hard delete media from Storage — never reappear
        await StorageCleanup.deleteUrls([removed.imageUrl, removed.videoUrl]);

        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Product deleted permanently')));
      } catch (e) {
        // Revert only if DB delete failed — ensure media never reappears if DB succeeded but storage failed (DB is source of truth)
        if (mounted) {
          // If product still exists in DB, restore card; otherwise keep removed
          try {
            final exists = await _supabase.from('products').select('id').eq('id', product.id).maybeSingle();
            if (exists != null) {
              setState(() => _products.add(removed));
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Delete failed: $e')));
            } else {
              // DB delete succeeded but storage cleanup maybe failed — still success, file will 404 or be orphaned but product never reappears
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Product deleted (media cleanup pending)')));
            }
          } catch (_) {
            setState(() => _products.add(removed));
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Delete failed: $e')));
          }
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        title: const Text('My Products', style: TextStyle(fontWeight: FontWeight.w900)),
        elevation: 0,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _products.isEmpty
              ? _buildEmptyState()
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: _products.length,
                  itemBuilder: (context, index) {
                    final product = _products[index];
                    return _MyProductCard(
                      product: product,
                      onDelete: () => _deleteProduct(product),
                      onEdit: () => Navigator.push(context, MaterialPageRoute(builder: (context) => CreateScreen(editProduct: product))),
                    );
                  },
                ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.shopping_bag_outlined, size: 80, color: Colors.grey),
          const SizedBox(height: 24),
          const Text('No products yet', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
          const SizedBox(height: 8),
          const Text('Start selling by adding your first product.', style: TextStyle(color: Colors.grey)),
          const SizedBox(height: 32),
          ElevatedButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Go to Create'),
          ),
        ],
      ),
    );
  }
}

class _MyProductCard extends StatelessWidget {
  final Product product;
  final VoidCallback onDelete;
  final VoidCallback onEdit;

  const _MyProductCard({required this.product, required this.onDelete, required this.onEdit});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.grey.shade100),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.02), blurRadius: 10, offset: const Offset(0, 4))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Stack(
            children: [
              ClipRRect(
                borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
                child: product.isVideo
                    ? Stack(
                        children: [
                          SizedBox(
                            height: 200,
                            width: double.infinity,
                            child: product.videoUrl != null
                                ? const Center(child: Icon(Icons.videocam_rounded, size: 48, color: Colors.grey))
                                : const SizedBox(),
                          ),
                          // Use thumbnail if available, else video icon; actual video plays in detail
                          Positioned.fill(
                            child: Container(
                              color: Colors.black38,
                              child: const Center(child: Icon(Icons.play_circle_fill_rounded, size: 48, color: Colors.white)),
                            ),
                          ),
                          Positioned(
                            top: 12,
                            left: 12,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(8)),
                              child: const Text('VIDEO', style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w800)),
                            ),
                          ),
                        ],
                      )
                    : Image.network(
                        product.imageUrl,
                        height: 200,
                        width: double.infinity,
                        fit: BoxFit.cover,
                        errorBuilder: (context, error, stackTrace) => Container(
                          height: 200,
                          width: double.infinity,
                          color: Colors.grey.shade50,
                          child: const Icon(Icons.broken_image_outlined, color: Colors.grey),
                        ),
                      ),
              ),
              Positioned(
                top: 12,
                right: 12,
                child: PopupMenuButton(
                  icon: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
                    child: const Icon(Icons.more_vert, color: Colors.white, size: 20),
                  ),
                  itemBuilder: (context) => [
                    const PopupMenuItem(value: 'edit', child: Text('Edit')),
                    const PopupMenuItem(value: 'delete', child: Text('Delete', style: TextStyle(color: Colors.red))),
                  ],
                  onSelected: (val) {
                    if (val == 'delete') {
                      onDelete();
                    } else if (val == 'edit') {
                      onEdit();
                    }
                  },
                ),
              ),
              Positioned(
                bottom: 12,
                left: 12,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(8)),
                  child: Text(
                    product.visibility == 'home_discover' ? 'Home & Discover' : 'Discover only',
                    style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(product.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                    Text(
                      'Tsh ${product.price.toInt()}',
                      style: const TextStyle(fontWeight: FontWeight.w900, color: AppTheme.primary),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  product.description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
