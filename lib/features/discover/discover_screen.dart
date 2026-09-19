import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/app_theme.dart';
import '../../core/responsive.dart';
import '../../models/product.dart';
import '../../models/business.dart';
import '../profile/business_profile_screen.dart';
import 'product_detail_screen.dart';
import '../../services/social_interaction_service.dart';
import '../../services/cart_service.dart';
import '../../services/location_service.dart';
import '../../core/location_hierarchy.dart';
import '../../widgets/feed_video_player.dart';
import '../../widgets/cart_icon_button.dart';

class DiscoverScreen extends StatefulWidget {
  const DiscoverScreen({super.key});

  @override
  State<DiscoverScreen> createState() => _DiscoverScreenState();
}

class _DiscoverScreenState extends State<DiscoverScreen> {
  final _supabase = Supabase.instance.client;
  final _socialService = SocialInteractionService();
  
  List<Product> _popularProducts = [];
  List<Business> _suggestedBusinesses = [];
  List<Product> _trendingProducts = [];
  List<Product> _allProducts = [];
  
  String _selectedCategory = 'All';
  String _selectedLocation = 'Kawe';
  final _locationService = LocationService();
  bool _isLoading = true;
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  late final RealtimeChannel _discoverChannel;

  bool _isFetchingMore = false;
  bool _hasMore = true;
  int _currentPage = 0;
  static const int _pageSize = 10;

  @override
  void initState() {
    super.initState();
    // Initialize with current location area name
    final currentLoc = _locationService.getCurrentLocation();
    _selectedLocation = currentLoc.name.split(',')[0];
    _fetchData();
    _setupRealtime();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _supabase.removeChannel(_discoverChannel);
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollController.position.pixels >= _scrollController.position.maxScrollExtent - 500) {
      if (!_isFetchingMore && _hasMore) {
        _fetchMoreProducts();
      }
    }
  }

  Future<void> _fetchMoreProducts() async {
    if (_isFetchingMore || !_hasMore) return;
    
    setState(() => _isFetchingMore = true);
    
    try {
      final nextPage = _currentPage + 1;
      var gridQuery = _supabase.from('products').select();
      
      if (_searchController.text.isNotEmpty) {
        gridQuery = gridQuery.ilike('title', '%${_searchController.text}%');
      }

      if (_selectedCategory != 'All') {
        gridQuery = gridQuery.eq('category', _selectedCategory);
      }
      
      final gridRes = await gridQuery
          .order('created_at', ascending: false)
          .range(nextPage * _pageSize, (nextPage + 1) * _pageSize - 1);

      if (mounted) {
        setState(() {
          final newProducts = (gridRes as List).map((p) => Product.fromMap(p)).toList();
          _allProducts.addAll(newProducts);
          _currentPage = nextPage;
          _isFetchingMore = false;
          if (newProducts.length < _pageSize) _hasMore = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isFetchingMore = false);
    }
  }

  void _setupRealtime() {
    _discoverChannel = _supabase.channel('public:discover:all').onPostgresChanges(
      event: PostgresChangeEvent.all,
      schema: 'public',
      table: 'products',
      callback: (payload) {
        if (!mounted) return;

        if (payload.eventType == PostgresChangeEvent.delete) {
          final deletedId = payload.oldRecord['id']?.toString();
          if (deletedId != null) {
            setState(() {
              _popularProducts.removeWhere((p) => p.id == deletedId);
              _trendingProducts.removeWhere((p) => p.id == deletedId);
              _allProducts.removeWhere((p) => p.id == deletedId);
            });
          }
        } else {
          _fetchDataSilently();
        }
      },
    )..subscribe();
  }

  Future<void> _fetchDataSilently() async {
    try {
      // Re-fetch without showing full loading indicator
      var popularQuery = _supabase.from('products').select();
      final filterValues = LocationHierarchy.getFilterValues(_selectedLocation);
      if (filterValues.isNotEmpty) {
        final orFilter = filterValues.map((v) => 'location.ilike.%$v%').join(',');
        popularQuery = popularQuery.or(orFilter);
      } else {
        popularQuery = popularQuery.ilike('location', '%$_selectedLocation%');
      }
      final popularRes = await popularQuery.limit(6);
      
      final trendingRes = await _supabase.from('products').select().order('created_at', ascending: false).limit(6);
      
      var gridQuery = _supabase.from('products').select();
      if (_searchController.text.isNotEmpty) {
        gridQuery = gridQuery.ilike('title', '%${_searchController.text}%');
      }
      if (_selectedCategory != 'All') {
        gridQuery = gridQuery.eq('category', _selectedCategory);
      }
      
      final gridRes = await gridQuery.order('created_at', ascending: false).range(0, _pageSize - 1);

      if (mounted) {
        setState(() {
          _popularProducts = (popularRes as List).map((p) => Product.fromMap(p)).toList();
          _trendingProducts = (trendingRes as List).map((p) => Product.fromMap(p)).toList();
          _allProducts = (gridRes as List).map((p) => Product.fromMap(p)).toList();
          if (_allProducts.length < _pageSize) _hasMore = false;
        });
      }
    } catch (e) {
      debugPrint('Silent data refresh error: $e');
    }
  }

  Future<void> _fetchData() async {
    setState(() {
      _isLoading = true;
      _currentPage = 0;
      _hasMore = true;
    });
    try {
      // 1. Fetch Popular Products (Near Location)
      var popularQuery = _supabase.from('products').select();
      
      final filterValues = LocationHierarchy.getFilterValues(_selectedLocation);
      if (filterValues.isNotEmpty) {
        final orFilter = filterValues.map((v) => 'location.ilike.%$v%').join(',');
        popularQuery = popularQuery.or(orFilter);
      } else {
        // Fallback: direct match
        popularQuery = popularQuery.ilike('location', '%$_selectedLocation%');
      }

      final popularRes = await popularQuery.limit(6);
      
      // 2. Fetch Suggested Businesses
      List<dynamic> businessesRes = [];
      try {
        businessesRes = await _supabase
            .from('businesses')
            .select()
            .limit(10);
      } catch (e) {
        debugPrint('DiscoverScreen: businesses table missing or error: $e');
      }
      
      // 3. Fetch Trending (Recent/High interaction)
      final trendingRes = await _supabase
          .from('products')
          .select()
          .order('created_at', ascending: false)
          .limit(6);

      // 4. Fetch All Products (Grid)
      var gridQuery = _supabase.from('products').select();
      
      if (_searchController.text.isNotEmpty) {
        gridQuery = gridQuery.ilike('title', '%${_searchController.text}%');
      }

      if (_selectedCategory != 'All') {
        gridQuery = gridQuery.eq('category', _selectedCategory);
      }
      
      final gridRes = await gridQuery
          .order('created_at', ascending: false)
          .range(0, _pageSize - 1);

      if (mounted) {
        setState(() {
          _popularProducts = (popularRes as List).map((p) => Product.fromMap(p)).toList();
          _suggestedBusinesses = (businessesRes).map((b) => Business.fromMap(b)).toList();
          _trendingProducts = (trendingRes as List).map((p) => Product.fromMap(p)).toList();
          _allProducts = (gridRes as List).map((p) => Product.fromMap(p)).toList();
          _isLoading = false;
          if (_allProducts.length < _pageSize) _hasMore = false;
        });
      }
    } catch (e) {
      debugPrint('Error fetching discover data: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Widget _buildDesktopDiscoverHeader() {
    return Container(
      decoration: BoxDecoration(color: Colors.white, border: Border(bottom: BorderSide(color: Colors.grey.shade200))),
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 16),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1280),
          child: Row(children: [
            const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text("Discover", style: TextStyle(fontWeight: FontWeight.w900, fontSize: 28, letterSpacing: -1)),
              Text("Explore marketplace & businesses", style: TextStyle(color: Colors.grey, fontSize: 12, fontWeight: FontWeight.w600)),
            ]),
            const SizedBox(width: 24),
            Expanded(child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 520), child: _buildSearchBar()))),
            const SizedBox(width: 16),
            const CartIconButton(iconColor: Colors.black),
            const SizedBox(width: 8),
            Container(padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: const Color(0xFFF1F3F5), borderRadius: BorderRadius.circular(12)), child: const Icon(Icons.tune_rounded, size: 20)),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDesktop = Responsive.isDesktop(context);
    if (isDesktop) {
      return Scaffold(
        backgroundColor: const Color(0xFFF8F9FA),
        body: Column(children: [
          // Global DesktopHeader provides Mova + search; keep page-specific filters here
          Container(color: Colors.white, padding: const EdgeInsets.fromLTRB(24, 16, 24, 4), child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 1280), child: Row(children: [const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('Discover', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 22, letterSpacing: -0.5)), Text('Products & businesses • real Supabase data', style: TextStyle(color: Colors.grey, fontSize: 12))]), Spacer(), TextButton.icon(onPressed: () => _fetchData(), icon: const Icon(Icons.refresh_rounded, size: 16), label: const Text('Refresh'))])))),
          Container(color: Colors.white, padding: const EdgeInsets.symmetric(vertical: 10), child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 1280), child: _buildCategoryFilters()))),
          Container(color: Colors.white, padding: const EdgeInsets.only(bottom: 12), child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 1280), child: _buildLocationSelector()))),
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1280),
                child: RefreshIndicator(
                  onRefresh: _fetchData,
                  color: AppTheme.primary,
                  child: CustomScrollView(
                    controller: _scrollController,
                    physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
                    slivers: [
                      if (_isLoading) const SliverFillRemaining(hasScrollBody: false, child: Center(child: CircularProgressIndicator()))
                      else ...[
                        SliverToBoxAdapter(child: _buildSectionHeader(title: "Popular near you", icon: Icons.whatshot_rounded, onSeeAll: () {})),
                        SliverToBoxAdapter(child: _buildHorizontalProductList(_popularProducts)),
                        SliverToBoxAdapter(child: _buildSectionHeader(title: "Businesses you may like", icon: Icons.storefront_rounded, onSeeAll: () {})),
                        SliverToBoxAdapter(child: _buildHorizontalBusinessList()),
                        SliverToBoxAdapter(child: _buildSectionHeader(title: "Trending right now", icon: Icons.trending_up_rounded, onSeeAll: () {})),
                        SliverToBoxAdapter(child: _buildHorizontalProductList(_trendingProducts)),
                        SliverPadding(padding: const EdgeInsets.fromLTRB(24, 24, 24, 8), sliver: SliverToBoxAdapter(child: Text(_selectedCategory == "All" ? "Explore everything" : "Best of $_selectedCategory", style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)))),
                        if (_allProducts.isEmpty) SliverFillRemaining(hasScrollBody: false, child: _buildEmptyState())
                        else SliverPadding(padding: const EdgeInsets.symmetric(horizontal: 24), sliver: SliverGrid(gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 4, crossAxisSpacing: 16, mainAxisSpacing: 20, childAspectRatio: 0.68), delegate: SliverChildBuilderDelegate((context, index) { if (index >= _allProducts.length) return _isFetchingMore ? _buildGridPaginationLoading() : const SizedBox(height: 40); final pid = _allProducts[index].id; return _DiscoverProductCard(key: ValueKey("discover_$pid"), product: _allProducts[index], onImageError: () { if (mounted) setState(() => _allProducts.removeWhere((p) => p.id == pid)); }); }, childCount: _allProducts.length + 1))),
                        const SliverToBoxAdapter(child: SizedBox(height: 40)),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ]),
      );
    }
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        centerTitle: false,
        title: const Text(
          'Discover',
          style: TextStyle(
            color: Colors.black,
            fontWeight: FontWeight.w900,
            fontSize: 28,
            letterSpacing: -1,
          ),
        ),
        actions: [
          const CartIconButton(iconColor: Colors.black),
          IconButton(
            icon: const Icon(Icons.notifications_none_rounded, color: Colors.black, size: 28),
            onPressed: () {},
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _fetchData,
        color: AppTheme.primary,
        child: CustomScrollView(
          controller: _scrollController,
          physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
          slivers: [
            // 1. Search Bar
            SliverToBoxAdapter(child: _buildSearchBar()),

            // 2. Categories
            SliverToBoxAdapter(child: _buildCategoryFilters()),

            // 3. Location Selector
            SliverToBoxAdapter(child: _buildLocationSelector()),

            if (_isLoading)
              const SliverFillRemaining(child: Center(child: CircularProgressIndicator()))
            else ...[
              // 4. Popular near you
              SliverToBoxAdapter(
                child: _buildSectionHeader(
                  title: 'Popular near you',
                  icon: Icons.whatshot_rounded,
                  onSeeAll: () {},
                ),
              ),
              SliverToBoxAdapter(child: _buildHorizontalProductList(_popularProducts)),

              // 5. Businesses you may like
              SliverToBoxAdapter(
                child: _buildSectionHeader(
                  title: 'Businesses you may like',
                  icon: Icons.storefront_rounded,
                  onSeeAll: () {},
                ),
              ),
              SliverToBoxAdapter(child: _buildHorizontalBusinessList()),

              // 6. Trending right now
              SliverToBoxAdapter(
                child: _buildSectionHeader(
                  title: 'Trending right now',
                  icon: Icons.trending_up_rounded,
                  onSeeAll: () {},
                ),
              ),
              SliverToBoxAdapter(child: _buildHorizontalProductList(_trendingProducts)),

              // 7. All Products Grid
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 32, 20, 16),
                sliver: SliverToBoxAdapter(
                  child: Text(
                    _selectedCategory == 'All' ? 'Explore everything' : 'Best of $_selectedCategory',
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
                  ),
                ),
              ),
              
              if (_allProducts.isEmpty)
                SliverFillRemaining(hasScrollBody: false, child: _buildEmptyState())
              else
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  sliver: SliverGrid(
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      crossAxisSpacing: 16,
                      mainAxisSpacing: 24,
                      childAspectRatio: 0.58,
                    ),
                    delegate: SliverChildBuilderDelegate(
                      (context, index) {
                        if (index >= _allProducts.length) {
                          return _isFetchingMore ? _buildGridPaginationLoading() : const SizedBox(height: 100);
                        }
                        final productId = _allProducts[index].id;
                        return _DiscoverProductCard(
                          key: ValueKey('discover_$productId'),
                          product: _allProducts[index],
                          onImageError: () {
                            if (mounted) {
                              setState(() {
                                _allProducts.removeWhere((p) => p.id == productId);
                              });
                            }
                          },
                        );
                      },
                      childCount: _allProducts.length + 1,
                    ),
                  ),
                ),

              const SliverToBoxAdapter(child: SizedBox(height: 40)),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildGridPaginationLoading() {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(20),
        child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.primary),
      ),
    );
  }

  Widget _buildSearchBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
      child: Container(
        height: 54,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          color: const Color(0xFFF1F3F5),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            const Icon(Icons.search_rounded, color: Colors.grey, size: 22),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                controller: _searchController,
                decoration: const InputDecoration(
                  hintText: 'Search products, businesses or places...',
                  hintStyle: TextStyle(color: Colors.grey, fontSize: 14),
                  border: InputBorder.none,
                ),
                onSubmitted: (val) {
                  _fetchData();
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCategoryFilters() {
    final categories = [
      {'name': 'All', 'icon': null},
      {'name': 'Clothes', 'icon': Icons.checkroom_rounded},
      {'name': 'Shoes', 'icon': Icons.directions_walk_rounded},
      {'name': 'Food', 'icon': Icons.restaurant_rounded},
      {'name': 'Phones', 'icon': Icons.smartphone_rounded},
      {'name': 'Beauty', 'icon': Icons.face_retouching_natural_rounded},
      {'name': 'Electronics', 'icon': Icons.electrical_services_rounded},
      {'name': 'Services', 'icon': Icons.build_circle_rounded},
      {'name': 'Other', 'icon': Icons.more_horiz_rounded},
    ];

    return SizedBox(
      height: 44,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: categories.length,
        itemBuilder: (context, index) {
          final cat = categories[index];
          final isSelected = _selectedCategory == cat['name'];
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: FilterChip(
              selected: isSelected,
              label: Text(cat['name'] as String),
              labelStyle: TextStyle(
                fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                color: isSelected ? Colors.white : Colors.black87,
                fontSize: 13,
              ),
              avatar: cat['icon'] != null 
                  ? Icon(cat['icon'] as IconData, size: 16, color: isSelected ? Colors.white : Colors.black87) 
                  : null,
              onSelected: (val) {
                setState(() => _selectedCategory = cat['name'] as String);
                _fetchData();
              },
              backgroundColor: const Color(0xFFF1F3F5),
              selectedColor: AppTheme.primary,
              checkmarkColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide.none),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            ),
          );
        },
      ),
    );
  }

  Widget _buildLocationSelector() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
      child: Row(
        children: [
          GestureDetector(
            onTap: _showLocationPicker,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFF1F3F5),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  const Icon(Icons.location_on_rounded, size: 16, color: Colors.black87),
                  const SizedBox(width: 6),
                  Text(
                    'Near you • $_selectedLocation',
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                  ),
                  const Icon(Icons.keyboard_arrow_down_rounded, size: 18),
                ],
              ),
            ),
          ),
          const Spacer(),
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: const Color(0xFFF1F3F5),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(Icons.tune_rounded, size: 20),
          ),
        ],
      ),
    );
  }

  void _onLocationChanged(String newLocation) {
    if (_selectedLocation == newLocation) return;
    setState(() {
      _selectedLocation = newLocation;
      _isLoading = true;
    });
    _fetchData();
  }

  void _showLocationPicker() {
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: 12),
        Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(2))),
        const SizedBox(height: 16),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 20),
          child: Align(alignment: Alignment.centerLeft, child: Text('Select Location', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900))),
        ),
        const SizedBox(height: 8),
        Flexible(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.6),
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: LocationHierarchy.selectableLocations.length,
              itemBuilder: (context, index) {
                final loc = LocationHierarchy.selectableLocations[index];
                final isSelected = _selectedLocation == loc;
                return ListTile(
                  leading: Icon(Icons.place_rounded, color: isSelected ? AppTheme.primary : Colors.grey.shade400, size: 20),
                  title: Text(loc, style: TextStyle(fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600, color: isSelected ? AppTheme.primary : Colors.black87)),
                  trailing: isSelected ? const Icon(Icons.check_rounded, color: AppTheme.primary) : null,
                  onTap: () {
                    Navigator.pop(context);
                    _onLocationChanged(loc);
                  },
                );
              },
            ),
          ),
        ),
        const SizedBox(height: 12),
      ],
    );

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (context) => SafeArea(child: content),
    );
  }

  Widget _buildSectionHeader({required String title, required IconData icon, required VoidCallback onSeeAll}) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
      child: Row(
        children: [
          Icon(icon, size: 20, color: Colors.black87),
          const SizedBox(width: 8),
          Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
          const Spacer(),
          GestureDetector(
            onTap: onSeeAll,
            child: Row(
              children: [
                Text('See all', style: TextStyle(color: Colors.grey.shade600, fontWeight: FontWeight.w700, fontSize: 13)),
                Icon(Icons.chevron_right_rounded, size: 18, color: Colors.grey.shade600),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHorizontalProductList(List<Product> products) {
    if (products.isEmpty) {
      return Container(
        height: 150,
        margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.grey.shade50,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.grey.shade100),
        ),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.location_off_rounded, color: Colors.grey.shade300, size: 32),
              const SizedBox(height: 12),
              Text(
                'No business near $_selectedLocation',
                style: TextStyle(color: Colors.grey.shade600, fontSize: 14, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Text(
                'New businesses are joining every day.',
                style: TextStyle(color: Colors.grey.shade500, fontSize: 12),
              ),
            ],
          ),
        ),
      );
    }
    return SizedBox(
      height: 320,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        itemCount: products.length,
        itemBuilder: (context, index) {
          final productId = products[index].id;
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: SizedBox(
              width: 180,
              child: _DiscoverProductCard(
                product: products[index], 
                compact: true,
                onImageError: () {
                  if (mounted) {
                    setState(() {
                      products.removeWhere((p) => p.id == productId);
                    });
                  }
                },
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildHorizontalBusinessList() {
    return SizedBox(
      height: 240,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        itemCount: _suggestedBusinesses.length,
        itemBuilder: (context, index) {
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: _BusinessDiscoveryCard(business: _suggestedBusinesses[index]),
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
          const SizedBox(height: 40),
          Icon(Icons.search_off_rounded, size: 60, color: Colors.grey.shade300),
          const SizedBox(height: 16),
          const Text('No products found', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          const Text('Try changing your filters or search query', style: TextStyle(color: Colors.grey, fontSize: 13)),
          const SizedBox(height: 20),
          TextButton(
            onPressed: () {
              setState(() {
                _selectedCategory = 'All';
                _searchController.clear();
              });
              _fetchData();
            },
            child: const Text('Clear all filters', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );
  }
}

class _DiscoverProductCard extends StatefulWidget {
  final Product product;
  final bool compact;
  final VoidCallback? onImageError;
  
  const _DiscoverProductCard({super.key, required this.product, this.compact = false, this.onImageError});

  @override
  State<_DiscoverProductCard> createState() => _DiscoverProductCardState();
}

class _DiscoverProductCardState extends State<_DiscoverProductCard> {
  final _socialService = SocialInteractionService();
  final _cartService = CartService();
  bool _isLiked = false;
  bool _isSaved = false;
  int _likesCount = 0;
  bool _isAdding = false;

  @override
  void initState() {
    super.initState();
    _initEngagement();
  }

  Future<void> _initEngagement() async {
    try {
      final results = await Future.wait([
        _socialService.isLiked(widget.product.id),
        _socialService.isSaved(widget.product.id),
        _socialService.getLikeCount(widget.product.id),
      ]);
      
      if (mounted) {
        setState(() {
          _isLiked = results[0] as bool;
          _isSaved = results[1] as bool;
          _likesCount = results[2] as int;
        });
      }
    } catch (e) {
      debugPrint('DiscoverCard engagement error: $e');
    }
  }

  void _toggleLike() async {
    setState(() {
      _isLiked = !_isLiked;
      _likesCount += _isLiked ? 1 : -1;
    });
    try {
      await _socialService.toggleLike(widget.product.id);
    } catch (_) {
      setState(() {
        _isLiked = !_isLiked;
        _likesCount += _isLiked ? 1 : -1;
      });
    }
  }

  void _toggleSave() async {
    setState(() => _isSaved = !_isSaved);
    try {
      await _socialService.toggleSave(widget.product.id);
    } catch (_) {
      setState(() => _isSaved = !_isSaved);
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => ProductDetailScreen(product: widget.product))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Image Container
          Expanded(
            child: AspectRatio(
              aspectRatio: 1.0,
              child: Stack(
                children: [
                  Container(
                    decoration: BoxDecoration(
                      color: Colors.grey.shade100,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: widget.product.isVideo
                          ? FeedVideoPlayer(
                              videoUrl: widget.product.videoUrl!,
                              play: true,
                              onError: widget.onImageError,
                            )
                          : Image.network(
                      widget.product.imageUrl,
                      fit: BoxFit.cover,
                      width: double.infinity,
                      height: double.infinity,
                      gaplessPlayback: true,
                      loadingBuilder: (context, child, loadingProgress) {
                          if (loadingProgress == null) return child;
                          return Center(
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AppTheme.primary.withOpacity(0.3),
                            ),
                          );
                        },
                        errorBuilder: (context, error, stackTrace) {
                          if (widget.onImageError != null) {
                            WidgetsBinding.instance.addPostFrameCallback((_) => widget.onImageError!());
                          }
                          return const Center(
                            child: Icon(Icons.broken_image_outlined, color: Colors.grey),
                          );
                        },
                      ),
                    ),
                  ),
                  // Overlay Actions
                  Positioned(
                    top: 8,
                    right: 8,
                    child: GestureDetector(
                      onTap: _toggleLike,
                      child: Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.8),
                          shape: BoxShape.circle,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              _isLiked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                              color: _isLiked ? AppTheme.primary : Colors.black87,
                              size: 16,
                            ),
                            if (_likesCount > 0) ...[
                              const SizedBox(width: 4),
                              Text(
                                _likesCount.toString(),
                                style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    bottom: 8,
                    right: 8,
                    child: GestureDetector(
                      onTap: _toggleSave,
                      child: Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.8),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          _isSaved ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
                          color: _isSaved ? AppTheme.teal : Colors.black87,
                          size: 16,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          // Product Info
          Text(
            widget.product.name,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 2),
          Text(
            'Tsh ${widget.product.price.toInt().toString().replaceAllMapped(RegExp(r"(\d{1,3})(?=(\d{3})+(?!\d))"), (m) => "${m[1]},")}',
            style: const TextStyle(fontWeight: FontWeight.w900, color: AppTheme.primary, fontSize: 14),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              const Icon(Icons.storefront_rounded, size: 12, color: Colors.grey),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  widget.product.businessName,
                  style: TextStyle(color: Colors.grey.shade600, fontSize: 11, fontWeight: FontWeight.w600),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          Row(
            children: [
              const Icon(Icons.location_on_rounded, size: 12, color: Colors.grey),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  widget.product.location,
                  style: TextStyle(color: Colors.grey.shade600, fontSize: 11, fontWeight: FontWeight.w600),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          if (!widget.compact) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: const Color(0xFFF1F3F5),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                widget.product.category,
                style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: Colors.grey),
              ),
            ),
          ],
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            height: 34,
            child: ElevatedButton.icon(
              onPressed: _isAdding ? null : () async {
                setState(() => _isAdding = true);
                try {
                  await _cartService.addToCart(widget.product);
                  if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${widget.product.name} added to cart'), backgroundColor: AppTheme.teal, behavior: SnackBarBehavior.floating, duration: const Duration(seconds: 1)));
                } catch (e) {
                  if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
                } finally {
                  if (mounted) setState(() => _isAdding = false);
                }
              },
              icon: _isAdding ? const SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.shopping_cart_outlined, size: 14),
              label: Text(_isAdding ? 'Adding...' : 'Add to Cart', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
              style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primary, foregroundColor: Colors.white, elevation: 0, padding: EdgeInsets.zero, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
            ),
          ),
        ],
      ),
    );
  }
}

class _BusinessDiscoveryCard extends StatelessWidget {
  final Business business;
  
  const _BusinessDiscoveryCard({required this.business});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => BusinessProfileScreen(business: business))),
      borderRadius: BorderRadius.circular(20),
      child: Container(
        width: 160,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.grey.shade100),
        ),
        child: Column(
          children: [
            Container(
              width: 70,
              height: 70,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.grey.shade50,
                image: business.logoUrl.isNotEmpty 
                    ? DecorationImage(image: NetworkImage(business.logoUrl), fit: BoxFit.cover) 
                    : null,
              ),
              child: business.logoUrl.isEmpty 
                  ? Center(child: Text(business.name.substring(0, 1).toUpperCase(), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 24))) 
                  : null,
            ),
            const SizedBox(height: 12),
            Text(
              business.name,
              style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14),
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              business.category,
              style: TextStyle(color: Colors.grey.shade500, fontSize: 11, fontWeight: FontWeight.w600),
              textAlign: TextAlign.center,
              maxLines: 1,
            ),
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.location_on_rounded, size: 10, color: Colors.grey),
                const SizedBox(width: 2),
                Flexible(
                  child: Text(
                    business.location,
                    style: const TextStyle(color: Colors.grey, fontSize: 10),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ElevatedButton(
              onPressed: () {},
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: AppTheme.primary,
                elevation: 0,
                side: BorderSide(color: AppTheme.primary.withOpacity(0.3)),
                minimumSize: const Size(double.infinity, 32),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                padding: EdgeInsets.zero,
              ),
              child: const Text('Follow', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
            ),
          ],
        ),
      ),
    );
  }
}
