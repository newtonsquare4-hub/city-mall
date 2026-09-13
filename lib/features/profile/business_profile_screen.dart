import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../models/business.dart';
import '../../models/product.dart';
import '../../core/app_theme.dart';
import '../messages/chat_screen.dart';
import '../discover/product_detail_screen.dart';
import '../map/map_screen.dart';

class BusinessProfileScreen extends StatefulWidget {
  final Business business;

  const BusinessProfileScreen({super.key, required this.business});

  @override
  State<BusinessProfileScreen> createState() => _BusinessProfileScreenState();
}

class _BusinessProfileScreenState extends State<BusinessProfileScreen> with TickerProviderStateMixin {
  final _supabase = Supabase.instance.client;
  late TabController _tabController;
  int _postCount = 0;
  bool _isLoadingStats = true;
  bool _isLoadingProducts = true;
  List<Product> _businessProducts = [];
  late Business _fullBusiness;
  late final RealtimeChannel _productsChannel;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _fullBusiness = widget.business;
    _fetchFullBusinessAndStats();
    _fetchProducts();
    _setupRealtime();
  }

  void _setupRealtime() {
    _productsChannel = _supabase.channel('public:products:business_profile').onPostgresChanges(
      event: PostgresChangeEvent.all,
      schema: 'public',
      table: 'products',
      callback: (payload) {
        if (mounted) {
          _fetchFullBusinessAndStats(); 
          _fetchProducts();
        }
      },
    )..subscribe();
  }

  Future<void> _fetchProducts() async {
    setState(() => _isLoadingProducts = true);
    try {
      final products = await _fetchBusinessProductsList();
      if (mounted) {
        setState(() {
          _businessProducts = products;
          _isLoadingProducts = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoadingProducts = false);
    }
  }

  Future<List<Product>> _fetchBusinessProductsList() async {
    try {
      final response = await _supabase
          .from('products')
          .select()
          .eq('user_id', widget.business.id)
          .order('created_at', ascending: false);
      
      return (response as List).map((p) => Product.fromMap(p)).toList();
    } catch (_) {
      return [];
    }
  }

  @override
  void dispose() {
    _supabase.removeChannel(_productsChannel);
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _fetchFullBusinessAndStats() async {
    try {
      // Fetch full business info
      final businessData = await _supabase
          .from('businesses')
          .select()
          .eq('id', widget.business.id)
          .maybeSingle();

      if (businessData != null) {
        setState(() {
          _fullBusiness = Business.fromMap(businessData);
        });
      }

      // Fetch post (product) count
      final productsResponse = await _supabase
          .from('products')
          .select('id')
          .eq('user_id', widget.business.id);
      
      if (mounted) {
        setState(() {
          _postCount = (productsResponse as List).length;
          _isLoadingStats = false;
        });
      }
    } catch (e) {
      // Fallback for missing business_id column
      try {
        final productsResponse = await _supabase
            .from('products')
            .select('id')
            .eq('user_id', widget.business.id);
        
        if (mounted) {
          setState(() {
            _postCount = (productsResponse as List).length;
            _isLoadingStats = false;
          });
        }
      } catch (_) {
        if (mounted) {
          setState(() => _isLoadingStats = false);
        }
      }
    }
  }

  Future<List<Product>> _fetchBusinessProducts() async {
    return _businessProducts;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.black),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          _fullBusiness.name,
          style: const TextStyle(color: Colors.black, fontWeight: FontWeight.w900, fontSize: 18),
        ),
        centerTitle: true,
        actions: [
          IconButton(icon: const Icon(Icons.share_outlined, color: Colors.black), onPressed: () {}),
          IconButton(icon: const Icon(Icons.more_horiz_rounded, color: Colors.black), onPressed: () {}),
        ],
      ),
      body: NestedScrollView(
        headerSliverBuilder: (context, innerBoxIsScrolled) => [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Profile Identity Header
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.grey.shade100, width: 1),
                        ),
                        child: CircleAvatar(
                          radius: 40,
                          backgroundColor: Colors.grey.shade100,
                          backgroundImage: NetworkImage(_fullBusiness.logoUrl),
                          child: _fullBusiness.logoUrl.isEmpty 
                              ? Text(_fullBusiness.name.substring(0, 1).toUpperCase(), 
                                  style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold))
                              : null,
                        ),
                      ),
                      const SizedBox(width: 24),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(_fullBusiness.name, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
                                if (_fullBusiness.isVerified) ...[
                                  const SizedBox(width: 4),
                                  const Icon(Icons.verified, color: Colors.blue, size: 18),
                                ],
                              ],
                            ),
                            Text(_fullBusiness.category, style: TextStyle(color: Colors.grey.shade600, fontWeight: FontWeight.w600)),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                const Icon(Icons.location_on, size: 14, color: Colors.grey),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Text(
                                    _fullBusiness.location, 
                                    style: const TextStyle(color: Colors.grey, fontSize: 12, fontWeight: FontWeight.w600),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Text(_fullBusiness.description, style: const TextStyle(fontSize: 14, height: 1.4, color: Colors.black87)),
                  const SizedBox(height: 24),

                  // Store Stats Row
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _buildStatItem(_isLoadingStats ? '...' : _postCount.toString(), 'Products'),
                      _buildStatItem('4.9', 'Rating'),
                      _buildStatItem(_fullBusiness.followers.toString(), 'Followers'),
                      _buildStatItem('~2h', 'Response'),
                    ],
                  ),
                  const SizedBox(height: 24),

                  // Primary Store Actions
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: () {
                            Navigator.push(
                              context, 
                              MaterialPageRoute(
                                builder: (context) => ChatScreen(
                                  otherParticipantName: _fullBusiness.name,
                                  otherParticipantId: widget.business.id,
                                )
                              )
                            );
                          },
                          icon: const Icon(Icons.chat_bubble_outline_rounded),
                          label: const Text('Message'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppTheme.primary,
                            minimumSize: const Size(0, 52),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      InkWell(
                        onTap: () => Navigator.push(
                          context, 
                          MaterialPageRoute(builder: (context) => MapScreen(targetBusiness: _fullBusiness))
                        ),
                        child: Container(
                          height: 52,
                          width: 52,
                          decoration: BoxDecoration(
                            color: const Color(0xFFF1F3F5),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Icon(Icons.directions_outlined),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Container(
                        height: 52,
                        width: 52,
                        decoration: BoxDecoration(
                          color: const Color(0xFFF1F3F5),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: const Icon(Icons.person_add_outlined),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                ],
              ),
            ),
          ),
          SliverPersistentHeader(
            pinned: true,
            delegate: _StickyTabBarDelegate(
              child: Container(
                color: Colors.white,
                child: TabBar(
                  controller: _tabController,
                  indicatorColor: AppTheme.primary,
                  indicatorWeight: 3,
                  labelColor: AppTheme.primary,
                  unselectedLabelColor: Colors.grey,
                  labelStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                  tabs: const [
                    Tab(text: 'SHOP'),
                    Tab(text: 'POSTS'),
                    Tab(text: 'ABOUT'),
                  ],
                ),
              ),
            ),
          ),
        ],
        body: TabBarView(
          controller: _tabController,
          children: [
            _buildShopTab(),
            _buildPostsTab(),
            _buildAboutTab(),
          ],
        ),
      ),
    );
  }

  Widget _buildStatItem(String value, String label) {
    return Column(
      children: [
        Text(value, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
        Text(label, style: TextStyle(color: Colors.grey.shade500, fontSize: 11, fontWeight: FontWeight.w700)),
      ],
    );
  }

  Widget _buildShopTab() {
    if (_isLoadingProducts) {
      return _buildShopLoading();
    }
    if (_businessProducts.isEmpty) {
      return _buildEmptyState('Nothing in the shop yet', 'This business hasn\'t added any products.');
    }

    return GridView.builder(
      padding: const EdgeInsets.all(20),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 16,
        mainAxisSpacing: 20,
        childAspectRatio: 0.65,
      ),
      itemCount: _businessProducts.length,
      itemBuilder: (context, index) => _ShopProductCard(
        key: ValueKey('shop_${_businessProducts[index].id}'),
        product: _businessProducts[index]
      ),
    );
  }

  Widget _buildPostsTab() {
    if (_isLoadingProducts) {
      return _buildShopLoading();
    }
    if (_businessProducts.isEmpty) {
      return _buildEmptyState('No posts yet', 'Stay tuned for updates from this business.');
    }

    return GridView.builder(
      padding: const EdgeInsets.all(2),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 2,
        mainAxisSpacing: 2,
      ),
      itemCount: _businessProducts.length,
      itemBuilder: (context, index) => GestureDetector(
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => ProductDetailScreen(product: _businessProducts[index]))),
        child: Image.network(
          _businessProducts[index].imageUrl, 
          fit: BoxFit.cover,
          gaplessPlayback: true,
          errorBuilder: (context, error, stackTrace) => Container(
            color: Colors.grey.shade50,
            child: const Icon(Icons.broken_image_outlined, color: Colors.grey),
          ),
        ),
      ),
    );
  }

  Widget _buildAboutTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Business Information', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
          const SizedBox(height: 16),
          _aboutRow(Icons.storefront_outlined, 'Category', _fullBusiness.category),
          _aboutRow(Icons.location_on_outlined, 'Location', _fullBusiness.location),
          if (_fullBusiness.openingHours != null) _aboutRow(Icons.access_time, 'Hours', _fullBusiness.openingHours!),
          if (_fullBusiness.phone != null) _aboutRow(Icons.phone_outlined, 'Phone', _fullBusiness.phone!),
          if (_fullBusiness.email != null) _aboutRow(Icons.email_outlined, 'Email', _fullBusiness.email!),
          if (_fullBusiness.website != null) _aboutRow(Icons.language, 'Website', _fullBusiness.website!),
          const SizedBox(height: 32),
          const Text('About Us', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
          const SizedBox(height: 12),
          Text(_fullBusiness.description, style: const TextStyle(fontSize: 15, height: 1.6, color: Colors.black87)),
        ],
      ),
    );
  }

  Widget _aboutRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: const Color(0xFFF8F9FA), borderRadius: BorderRadius.circular(10)),
            child: Icon(icon, size: 20, color: AppTheme.primary),
          ),
          const SizedBox(width: 16),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: const TextStyle(fontSize: 12, color: Colors.grey, fontWeight: FontWeight.w600)),
              Text(value, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildShopLoading() {
    return GridView.builder(
      padding: const EdgeInsets.all(20),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, crossAxisSpacing: 16, mainAxisSpacing: 20, childAspectRatio: 0.75),
      itemCount: 4,
      itemBuilder: (context, index) => Container(decoration: BoxDecoration(color: Colors.grey.shade50, borderRadius: BorderRadius.circular(20))),
    );
  }

  Widget _buildEmptyState(String title, String sub) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.shopping_bag_outlined, size: 60, color: Colors.grey),
          const SizedBox(height: 16),
          Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
          Text(sub, style: const TextStyle(color: Colors.grey, fontSize: 13)),
        ],
      ),
    );
  }
}

class _ShopProductCard extends StatelessWidget {
  final Product product;
  const _ShopProductCard({super.key, required this.product});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => ProductDetailScreen(product: product))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: Image.network(
                product.imageUrl, 
                fit: BoxFit.cover,
                width: double.infinity,
                gaplessPlayback: true,
                errorBuilder: (context, error, stackTrace) => Container(
                  color: Colors.grey.shade50,
                  width: double.infinity,
                  child: const Icon(Icons.broken_image_outlined, color: Colors.grey),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(product.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14), maxLines: 1, overflow: TextOverflow.ellipsis),
          Text(
            'Tsh ${product.price.toInt().toString().replaceAllMapped(RegExp(r"(\d{1,3})(?=(\d{3})+(?!\d))"), (m) => "${m[1]},")}',
            style: const TextStyle(fontWeight: FontWeight.w900, color: AppTheme.primary, fontSize: 14),
          ),
          const SizedBox(height: 4),
          Text('Available today', style: TextStyle(color: Colors.green.shade700, fontSize: 10, fontWeight: FontWeight.w800)),
        ],
      ),
    );
  }
}

class _StickyTabBarDelegate extends SliverPersistentHeaderDelegate {
  final Widget child;
  _StickyTabBarDelegate({required this.child});
  @override double get minExtent => 48;
  @override double get maxExtent => 48;
  @override Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) => SizedBox.expand(child: child);
  @override bool shouldRebuild(_StickyTabBarDelegate oldDelegate) => false;
}
