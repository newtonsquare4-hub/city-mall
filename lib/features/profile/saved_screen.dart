import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/app_theme.dart';
import '../../models/product.dart';
import '../discover/product_detail_screen.dart';

class SavedScreen extends StatefulWidget {
  const SavedScreen({super.key});

  @override
  State<SavedScreen> createState() => _SavedScreenState();
}

class _SavedScreenState extends State<SavedScreen> {
  final _supabase = Supabase.instance.client;
  List<Product> _savedProducts = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _fetchSavedProducts();
  }

  Future<void> _fetchSavedProducts() async {
    final user = _supabase.auth.currentUser;
    if (user == null) return;

    try {
      final response = await _supabase
          .from('saved_products')
          .select('products(*)')
          .eq('user_id', user.id);
      
      if (mounted) {
        setState(() {
          _savedProducts = (response as List)
              .where((item) => item['products'] != null)
              .map((item) => Product.fromMap(item['products']))
              .toList();
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.black),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text('Saved Products', style: TextStyle(fontWeight: FontWeight.w900, color: Colors.black)),
      ),
      body: RefreshIndicator(
        onRefresh: _fetchSavedProducts,
        color: AppTheme.primary,
        child: _isLoading 
            ? const Center(child: CircularProgressIndicator(color: AppTheme.primary))
            : _savedProducts.isEmpty 
                ? _buildEmptyState()
                : GridView.builder(
                    padding: const EdgeInsets.all(24),
                    physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      childAspectRatio: 0.65,
                      crossAxisSpacing: 16,
                      mainAxisSpacing: 16,
                    ),
                    itemCount: _savedProducts.length,
                    itemBuilder: (context, index) {
                      final product = _savedProducts[index];
                      return GestureDetector(
                        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => ProductDetailScreen(product: product))),
                        child: Container(
                          decoration: BoxDecoration(
                            color: AppTheme.surface,
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Stack(
                                  children: [
                                    ClipRRect(
                                      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
                                      child: product.isVideo
                                          ? Stack(
                                              fit: StackFit.expand,
                                              children: [
                                                Container(color: Colors.black87, child: const Center(child: Icon(Icons.videocam_rounded, color: Colors.white70, size: 36))),
                                                Center(child: Container(padding: const EdgeInsets.all(8), decoration: const BoxDecoration(color: Colors.black45, shape: BoxShape.circle), child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 24))),
                                                Positioned(top: 8, left: 8, child: Container(padding: const EdgeInsets.symmetric(horizontal:6, vertical:2), decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(6)), child: const Text('VIDEO', style: TextStyle(color: Colors.white, fontSize:9, fontWeight: FontWeight.w800)))),
                                              ],
                                            )
                                          : Image.network(
                                              product.imageUrl,
                                              fit: BoxFit.cover,
                                              width: double.infinity,
                                              errorBuilder: (context, error, stackTrace) => Container(
                                                color: Colors.grey.shade50,
                                                child: const Center(child: Icon(Icons.broken_image_outlined, color: Colors.grey)),
                                              ),
                                            ),
                                    ),
                                    Positioned(
                                      top: 12,
                                      right: 12,
                                      child: Container(
                                        padding: const EdgeInsets.all(6),
                                        decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                                        child: const Icon(Icons.bookmark_rounded, color: AppTheme.teal, size: 16),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.all(16),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(product.name, style: const TextStyle(fontWeight: FontWeight.w800), maxLines: 1),
                                    const SizedBox(height: 4),
                                    Text(
                                      'Tsh ${product.price.toInt().toString().replaceAllMapped(RegExp(r"(\d{1,3})(?=(\d{3})+(?!\d))"), (m) => "${m[1]},")}', 
                                      style: const TextStyle(color: AppTheme.primary, fontWeight: FontWeight.w900)
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.bookmark_border_rounded, size: 80, color: Colors.grey),
          const SizedBox(height: 24),
          const Text('No saved products', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
          const SizedBox(height: 8),
          const Text('Products you save will appear here.', style: TextStyle(color: Colors.grey)),
        ],
      ),
    );
  }
}
