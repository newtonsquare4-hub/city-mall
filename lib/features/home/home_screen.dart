import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/app_theme.dart';
import '../../core/responsive.dart';
import '../../core/location_hierarchy.dart';
import '../../widgets/product_post_card.dart';
import '../../models/post.dart';
import 'package:badges/badges.dart' as badges;
import '../../services/notification_service.dart';
import '../../services/location_service.dart';
import '../../services/app_location.dart';
import '../../widgets/cart_icon_button.dart';
import '../../widgets/desktop_right_sidebar.dart';
import '../profile/notifications_screen.dart';
import 'search_screen.dart';
import 'ai_assistant_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _supabase = Supabase.instance.client;
  final _notificationService = NotificationService();
  final _locationService = LocationService();
  final ScrollController _scrollController = ScrollController();
  String _selectedCategory = 'All';
  String _selectedLocation = 'Kawe';
  late final RealtimeChannel _productsChannel;
  int? _activeVideoIndex;
  
  List<Post> _posts = [];
  bool _isLoading = true;
  bool _isFetchingMore = false;
  bool _hasMore = true;
  int _currentPage = 0;
  static const int _pageSize = 10;

  @override
  void initState() {
    super.initState();
    _selectedLocation = AppLocation.selected.value;
    AppLocation.selected.addListener(_onAppLocationChanged);
    _fetchInitialPosts();
    _setupRealtime();
    _scrollController.addListener(_onScroll);
  }

  void _onAppLocationChanged() {
    final v = AppLocation.selected.value;
    if (v != _selectedLocation) {
      setState(() => _selectedLocation = v);
      _fetchInitialPosts();
    }
  }

  @override
  void dispose() {
    AppLocation.selected.removeListener(_onAppLocationChanged);
    _supabase.removeChannel(_productsChannel);
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollController.position.pixels >= _scrollController.position.maxScrollExtent - 500) {
      if (!_isFetchingMore && _hasMore) {
        _fetchMorePosts();
      }
    }
  }

  Future<void> _fetchInitialPosts() async {
    setState(() {
      _isLoading = true;
      _posts = [];
      _currentPage = 0;
      _hasMore = true;
    });
    
    try {
      final posts = await _fetchPostsFromSupabase(0);
      if (mounted) {
        setState(() {
          _posts = posts;
          _isLoading = false;
          if (posts.length < _pageSize) _hasMore = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _fetchMorePosts() async {
    if (_isFetchingMore || !_hasMore) return;
    
    setState(() => _isFetchingMore = true);
    
    try {
      final nextPage = _currentPage + 1;
      final newPosts = await _fetchPostsFromSupabase(nextPage);
      
      if (mounted) {
        setState(() {
          _posts.addAll(newPosts);
          _currentPage = nextPage;
          _isFetchingMore = false;
          if (newPosts.length < _pageSize) _hasMore = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isFetchingMore = false);
    }
  }

  Future<List<Post>> _fetchPostsFromSupabase(int page) async {
    var query = _supabase.from('products').select('*');
    
    try {
      query = query.or('visibility.eq.home_discover,visibility.is.null');
    } catch (_) {}

    if (_selectedCategory != 'All') {
      query = query.eq('category', _selectedCategory);
    }

    // Location-aware filtering (dynamic, not hard-coded)
    if (_selectedLocation != 'All') {
      final filterValues = LocationHierarchy.getFilterValues(_selectedLocation);
      if (filterValues.isNotEmpty) {
        final orFilter = filterValues.map((v) => 'location.ilike.%$v%').join(',');
        query = query.or(orFilter);
      } else {
        query = query.ilike('location', '%$_selectedLocation%');
      }
    }
    
    final response = await query
        .order('created_at', ascending: false)
        .range(page * _pageSize, (page + 1) * _pageSize - 1);
        
    return (response as List).map((p) => Post.fromMap(p)).toList();
  }

  void _setupRealtime() {
    _productsChannel = _supabase.channel('public:products').onPostgresChanges(
      event: PostgresChangeEvent.all,
      schema: 'public',
      table: 'products',
      callback: (payload) {
        if (!mounted) return;
        
        if (payload.eventType == PostgresChangeEvent.delete) {
          final deletedId = payload.oldRecord['id']?.toString();
          if (deletedId != null) {
            setState(() {
              _posts.removeWhere((post) => post.product.id == deletedId);
            });
          }
        } else if (payload.eventType == PostgresChangeEvent.insert) {
          _fetchInitialPostsSilently();
        } else {
          _fetchInitialPostsSilently();
        }
      },
    )..subscribe();
  }

  Future<void> _fetchInitialPostsSilently() async {
    try {
      final posts = await _fetchPostsFromSupabase(0);
      if (mounted) {
        setState(() {
          _posts = posts; 
          _currentPage = 0;
          if (posts.length < _pageSize) _hasMore = false;
        });
      }
    } catch (e) {
      debugPrint('Silent refresh error: $e');
    }
  }

  void _onLocationChanged(String newLocation) {
    if (_selectedLocation == newLocation) return;
    AppLocation.set(newLocation);
    setState(() {
      _selectedLocation = newLocation;
      _isLoading = true;
    });
    _fetchInitialPosts();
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

    if (Responsive.isDesktop(context)) {
      showDialog(
        context: context,
        builder: (ctx) => Dialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: content),
          ),
        ),
      );
      return;
    }

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (context) => SafeArea(child: content),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDesktop = Responsive.isDesktop(context);
    final isWide = Responsive.isWideDesktop(context);
    if (isDesktop) {
      return Scaffold(
        backgroundColor: const Color(0xFFF8F9FA),
        body: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Center feed
            Expanded(
              child: RefreshIndicator(
                onRefresh: _fetchInitialPosts,
                color: AppTheme.primary,
                child: CustomScrollView(
                  controller: _scrollController,
                  physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
                  slivers: [
                    SliverToBoxAdapter(
                      child: Container(
                        color: Colors.white,
                        padding: const EdgeInsets.fromLTRB(24, 12, 24, 10),
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 680),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              _buildLocationChip(),
                              const SizedBox(height: 10),
                              _buildCategoryBar(),
                            ]),
                          ),
                        ),
                      ),
                    ),
                    SliverPersistentHeader(
                      pinned: true,
                      delegate: _StickyCategoryDelegate(
                        child: Container(color: Colors.white, padding: const EdgeInsets.symmetric(vertical: 8), child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 680), child: _buildCategoryBar()))),
                      ),
                    ),
                    if (_isLoading)
                      SliverFillRemaining(child: _buildLoadingState())
                    else if (_posts.isEmpty)
                      SliverFillRemaining(child: _buildEmptyState())
                    else
                      SliverToBoxAdapter(
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 680),
                            child: ListView.builder(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              itemCount: _posts.length + 1,
                              itemBuilder: (context, index) {
                                if (index >= _posts.length) {
                                  return _isFetchingMore ? _buildPaginationLoading() : const SizedBox(height: 80);
                                }
                                final postId = _posts[index].product.id;
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 12),
                                  child: DesktopCard(
                                    radius: 16,
                                    padding: EdgeInsets.zero,
                                    child: ProductPostCard(
                                      key: ValueKey('post_$postId'),
                                      post: _posts[index],
                                      index: index,
                                      playVideo: false,
                                      onImageError: () {
                                        if (mounted) setState(() => _posts.removeWhere((p) => p.product.id == postId));
                                      },
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            if (isWide)
              DesktopRightSidebar(selectedLocation: _selectedLocation, onLocationTap: _showLocationPicker),
          ],
        ),
      );
    }
    // Mobile
    return Scaffold(
      backgroundColor: Colors.white,
      body: RefreshIndicator(
        onRefresh: _fetchInitialPosts,
        color: AppTheme.primary,
        child: CustomScrollView(
          controller: _scrollController,
          physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
          slivers: [
            SliverAppBar(
              floating: true,
              pinned: false,
              backgroundColor: Colors.white,
              elevation: 0,
              scrolledUnderElevation: 0,
              toolbarHeight: 62,
              automaticallyImplyLeading: false,
              titleSpacing: 0,
              title: _buildMobileHeaderTitle(),
              actions: _buildMobileHeaderActions(),
            ),
            SliverToBoxAdapter(
              child: Container(
                color: Colors.white,
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                child: _buildLocationChip(),
              ),
            ),
            SliverPersistentHeader(
              pinned: true,
              delegate: _StickyCategoryDelegate(
                child: Container(color: Colors.white, padding: const EdgeInsets.symmetric(vertical: 8), child: _buildCategoryBar()),
              ),
            ),
            if (_isLoading)
              SliverFillRemaining(child: _buildLoadingState())
            else if (_posts.isEmpty)
              SliverFillRemaining(child: _buildEmptyState())
            else
              SliverList(
                delegate: SliverChildBuilderDelegate(
                  (context, index) {
                    if (index >= _posts.length) {
                      return _isFetchingMore ? _buildPaginationLoading() : const SizedBox(height: 100);
                    }
                    final postId = _posts[index].product.id;
                    return ProductPostCard(
                      key: ValueKey('post_$postId'),
                      post: _posts[index],
                      index: index,
                      playVideo: _activeVideoIndex == index,
                      onImageError: () {
                        if (mounted) setState(() => _posts.removeWhere((p) => p.product.id == postId));
                      },
                    );
                  },
                  childCount: _posts.length + 1,
                ),
              ),
          ],
        ),
      ),
    );
  }

  // Mobile header title: Mova logo + tagline
  Widget _buildMobileHeaderTitle() {
    return Padding(
      padding: const EdgeInsets.only(left: 16),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(color: AppTheme.primary, borderRadius: BorderRadius.circular(10)),
            child: const Icon(Icons.shopping_bag_rounded, color: Colors.white, size: 16),
          ),
          const SizedBox(width: 8),
          const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text('Mova', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, letterSpacing: -0.8, color: AppTheme.primary, height: 1)),
              Text('Shop • Connect • Support', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w600, color: Colors.grey, letterSpacing: 0.2, height: 1)),
            ],
          ),
        ],
      ),
    );
  }

  List<Widget> _buildMobileHeaderActions() {
    return [
      _headerIcon(
        icon: Icons.auto_awesome_rounded,
        bg: AppTheme.peach.withValues(alpha: 0.12),
        color: AppTheme.peach,
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => const AiAssistantScreen())),
      ),
      const SizedBox(width: 4),
      StreamBuilder<int>(
        stream: _notificationService.watchUnreadCount(),
        builder: (context, snapshot) {
          final count = snapshot.data ?? 0;
          return badges.Badge(
            position: badges.BadgePosition.topEnd(top: 2, end: 2),
            showBadge: count > 0,
            badgeContent: Text(count > 99 ? '99+' : count.toString(), style: const TextStyle(color: Colors.white, fontSize: 8, fontWeight: FontWeight.bold)),
            badgeStyle: const badges.BadgeStyle(badgeColor: AppTheme.primary, padding: EdgeInsets.all(4)),
            child: _headerIcon(icon: Icons.notifications_none_rounded, onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const NotificationsScreen()))),
          );
        },
      ),
      const SizedBox(width: 4),
      const CartIconButton(iconColor: Colors.black87),
      const SizedBox(width: 4),
      _headerIcon(icon: Icons.search_rounded, onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SearchScreen()))),
      const SizedBox(width: 12),
    ];
  }

  Widget _buildDesktopHeader() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(color: AppTheme.primary, borderRadius: BorderRadius.circular(10)),
            child: const Icon(Icons.shopping_bag_rounded, color: Colors.white, size: 18),
          ),
          const SizedBox(width: 10),
          const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Mova', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, letterSpacing: -0.8, color: AppTheme.primary, height: 1)),
              Text('Shop • Connect • Support', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: Colors.grey, letterSpacing: 0.2)),
            ],
          ),
          const Spacer(),
          _headerIcon(icon: Icons.auto_awesome_rounded, bg: AppTheme.peach.withValues(alpha: 0.1), color: AppTheme.peach, onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => const AiAssistantScreen()))),
          const SizedBox(width: 8),
          StreamBuilder<int>(
            stream: _notificationService.watchUnreadCount(),
            builder: (context, snapshot) {
              final count = snapshot.data ?? 0;
              return badges.Badge(
                position: badges.BadgePosition.topEnd(top: 2, end: 2),
                showBadge: count > 0,
                badgeContent: Text(count.toString(), style: const TextStyle(color: Colors.white, fontSize: 8, fontWeight: FontWeight.bold)),
                badgeStyle: const badges.BadgeStyle(badgeColor: AppTheme.primary, padding: EdgeInsets.all(4)),
                child: _headerIcon(icon: Icons.notifications_none_rounded, onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const NotificationsScreen()))),
              );
            },
          ),
          const SizedBox(width: 8),
          const CartIconButton(iconColor: Colors.black87),
          const SizedBox(width: 8),
          _headerIcon(icon: Icons.search_rounded, onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SearchScreen()))),
        ],
      ),
    );
  }

  Widget _headerIcon({required IconData icon, Color? bg, Color? color, required VoidCallback onTap}) {
    final effectiveBg = bg ?? const Color(0xFFF1F3F5);
    final effectiveColor = color ?? Colors.black87;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(color: effectiveBg, borderRadius: BorderRadius.circular(12)),
        child: Icon(icon, size: 20, color: effectiveColor),
      ),
    );
  }

  Widget _buildLocationChip() {
    return InkWell(
      onTap: _showLocationPicker,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(color: const Color(0xFFF1F3F5), borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.grey.shade200)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.location_on_rounded, size: 14, color: AppTheme.primary),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                _selectedLocation == 'All' ? 'All Tanzania' : _selectedLocation,
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12, color: Colors.black87),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 4),
            const Icon(Icons.keyboard_arrow_down_rounded, size: 16, color: Colors.black54),
          ],
        ),
      ),
    );
  }

  Widget _buildCategoryBar() {
    final isDesktop = Responsive.isDesktop(context);
    return SizedBox(
      height: 40,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.symmetric(horizontal: isDesktop ? 24 : 16),
        physics: const BouncingScrollPhysics(),
        children: [
          _categoryChip('All', null),
          _categoryChip('Food', Icons.restaurant_rounded),
          _categoryChip('Fashion', Icons.checkroom_rounded),
          _categoryChip('Electronics', Icons.devices_rounded),
          _categoryChip('Beauty', Icons.spa_rounded),
          _categoryChip('Services', Icons.handyman_rounded),
          _categoryChip('Home', Icons.home_rounded),
          const SizedBox(width: 8),
        ],
      ),
    );
  }

  Widget _buildPaginationLoading() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 32),
      alignment: Alignment.center,
      child: const CircularProgressIndicator(strokeWidth: 2, color: AppTheme.primary),
    );
  }

  Widget _categoryChip(String label, IconData? icon) {
    final isSelected = _selectedCategory == label;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        selected: isSelected,
        onSelected: (_) {
          if (_selectedCategory != label) {
            setState(() => _selectedCategory = label);
            _fetchInitialPosts();
          }
        },
        label: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 14, color: isSelected ? Colors.white : Colors.black87),
              const SizedBox(width: 6),
            ],
            Text(label, style: TextStyle(fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600, fontSize: 13, color: isSelected ? Colors.white : Colors.black87)),
          ],
        ),
        backgroundColor: const Color(0xFFF1F3F5),
        selectedColor: AppTheme.primary,
        checkmarkColor: Colors.white,
        side: BorderSide(color: isSelected ? AppTheme.primary : Colors.grey.shade200),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(100)),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.compact,
      ),
    );
  }

  Widget _buildLoadingState() {
    final isDesktop = Responsive.isDesktop(context);
    final count = isDesktop ? 2 : 2;
    return ListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: count,
      itemBuilder: (context, index) => Padding(
        padding: EdgeInsets.only(bottom: isDesktop ? 12 : 24),
        child: isDesktop
            ? Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 620),
                  child: DesktopCard(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: CircleAvatar(backgroundColor: Colors.grey.shade100, radius: 18),
                          title: Container(height: 10, width: 120, decoration: BoxDecoration(color: Colors.grey.shade100, borderRadius: BorderRadius.circular(4))),
                          subtitle: Container(height: 8, width: 80, decoration: BoxDecoration(color: Colors.grey.shade50, borderRadius: BorderRadius.circular(4))),
                        ),
                        AspectRatio(aspectRatio: 1, child: Container(decoration: BoxDecoration(color: Colors.grey.shade50, borderRadius: BorderRadius.circular(12)))),
                      ],
                    ),
                  ),
                ),
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ListTile(
                    leading: CircleAvatar(backgroundColor: Colors.grey.shade100, radius: 20),
                    title: Container(height: 12, width: 100, decoration: BoxDecoration(color: Colors.grey.shade100, borderRadius: BorderRadius.circular(4))),
                    subtitle: Container(height: 8, width: 60, decoration: BoxDecoration(color: Colors.grey.shade50, borderRadius: BorderRadius.circular(4))),
                  ),
                  AspectRatio(aspectRatio: 1, child: Container(color: Colors.grey.shade50)),
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(children: [CircleAvatar(backgroundColor: Colors.grey.shade100, radius: 14), const SizedBox(width: 12), CircleAvatar(backgroundColor: Colors.grey.shade100, radius: 14)]),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(40),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(color: AppTheme.primary.withValues(alpha: 0.06), shape: BoxShape.circle),
              child: const Icon(Icons.explore_rounded, size: 48, color: AppTheme.primary),
            ),
            const SizedBox(height: 20),
            Text(
              _selectedLocation == 'All' ? 'No posts yet' : 'No posts near $_selectedLocation',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, letterSpacing: -0.5),
            ),
            const SizedBox(height: 8),
            Text(
              'Discover local businesses on Mova. Try a different location or category.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey.shade600, fontSize: 13, height: 1.4),
            ),
            const SizedBox(height: 20),
            OutlinedButton(
              onPressed: () {
                setState(() {
                  _selectedCategory = 'All';
                  _selectedLocation = 'All';
                });
                _fetchInitialPosts();
              },
              style: OutlinedButton.styleFrom(side: BorderSide(color: Colors.grey.shade300), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
              child: const Text('Clear filters'),
            ),
          ],
        ),
      ),
    );
  }
}

class _StickyCategoryDelegate extends SliverPersistentHeaderDelegate {
  _StickyCategoryDelegate({required this.child});
  final Widget child;

  @override double get minExtent => 56;
  @override double get maxExtent => 56;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) {
    return SizedBox.expand(child: child);
  }

  @override bool shouldRebuild(_StickyCategoryDelegate oldDelegate) => false;
}
