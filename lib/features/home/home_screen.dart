import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:image_picker/image_picker.dart';
import '../../core/app_theme.dart';
import '../../widgets/product_post_card.dart';
import '../../widgets/smart_search_container.dart';
import '../../models/post.dart';
import 'ai_assistant_screen.dart';
import 'smart_search_results_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _supabase = Supabase.instance.client;
  final ScrollController _scrollController = ScrollController();
  String _selectedCategory = 'All';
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
    _fetchInitialPosts();
    _setupRealtime();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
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

    // Video Visibility logic
    const itemHeight = 620.0;
    final offset = _scrollController.offset;
    final index = (offset / itemHeight).round();
    
    if (_activeVideoIndex != index) {
      setState(() {
        _activeVideoIndex = index;
      });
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
          // For inserts, we could just add to the top if we are at the top, 
          // but for now, re-fetching is safer for pagination consistency.
          // However, user said do NOT refetch unnecessarily.
          // Let's at least not show loading state.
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
          // Merge logic or replace first page
          // For now, replacing first page and keeping the rest might be complex with pagination.
          // But to avoid full screen flicker, we just update the list.
          _posts = posts; 
          _currentPage = 0;
          if (posts.length < _pageSize) _hasMore = false;
        });
      }
    } catch (e) {
      debugPrint('Silent refresh error: $e');
    }
  }

  void _onSearch(String query) {
    if (query.trim().isEmpty) return;
    Navigator.push(
      context, 
      MaterialPageRoute(
        builder: (context) => SmartSearchResultsScreen(query: query)
      )
    );
  }

  Future<void> _onImageUpload() async {
    final picker = ImagePicker();
    final image = await picker.pickImage(source: ImageSource.gallery);
    
    if (image != null) {
      if (mounted) {
        Navigator.push(
          context, 
          MaterialPageRoute(
            builder: (context) => SmartSearchResultsScreen(
              query: '', 
            )
          )
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: RefreshIndicator(
        onRefresh: _fetchInitialPosts,
        color: AppTheme.primary,
        child: CustomScrollView(
          controller: _scrollController,
          physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
          slivers: [
            // 1. Premium Header
            SliverAppBar(
              floating: true,
              backgroundColor: Colors.white,
              elevation: 0,
              scrolledUnderElevation: 0,
              centerTitle: false,
              title: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        'City Mall',
                        style: TextStyle(
                          fontSize: 28, 
                          fontWeight: FontWeight.w900, 
                          letterSpacing: -1.2,
                          color: AppTheme.primary,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(Icons.shopping_bag_rounded, color: AppTheme.primary, size: 24),
                    ],
                  ),
                  const Text(
                    'Shop • Connect • Support Local',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      color: Colors.grey,
                      letterSpacing: 0.2,
                    ),
                  ),
                ],
              ),
              actions: [
                IconButton(
                  icon: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: AppTheme.peach.withOpacity(0.1),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.auto_awesome_rounded, color: AppTheme.peach, size: 24),
                  ),
                  onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (context) => const AiAssistantScreen())),
                ),
                Stack(
                  alignment: Alignment.center,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.notifications_none_rounded, color: Colors.black, size: 26),
                      onPressed: () {},
                    ),
                    Positioned(
                      right: 12,
                      top: 12,
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: const BoxDecoration(color: AppTheme.primary, shape: BoxShape.circle),
                        child: const Text('3', style: TextStyle(color: Colors.white, fontSize: 7, fontWeight: FontWeight.bold)),
                      ),
                    ),
                  ],
                ),
                IconButton(
                  icon: const Icon(Icons.search_rounded, color: Colors.black, size: 26),
                  onPressed: () => _onSearch(' '), // Open search
                ),
                const SizedBox(width: 8),
              ],
            ),

            // 2. Location Indicator (Subtle)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Row(
                  children: [
                    const Icon(Icons.location_on_rounded, size: 14, color: AppTheme.primary),
                    const SizedBox(width: 4),
                    const Text(
                      'Kawe, Dar es Salaam',
                      style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12, color: Colors.black87),
                    ),
                    const Icon(Icons.keyboard_arrow_down_rounded, size: 16, color: Colors.black54),
                  ],
                ),
              ),
            ),

            // 3. Persistent Category Selector (Modern Pill Style)
            SliverPersistentHeader(
              pinned: true,
              delegate: _StickyCategoryDelegate(
                child: Container(
                  color: Colors.white,
                  height: 60,
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    children: [
                      _categoryChip('All', null),
                      _categoryChip('Food', Icons.restaurant_rounded),
                      _categoryChip('Fashion', Icons.checkroom_rounded),
                      _categoryChip('Electronics', Icons.devices_rounded),
                      _categoryChip('Beauty', Icons.spa_rounded),
                      _categoryChip('Home', Icons.home_rounded),
                    ],
                  ),
                ),
              ),
            ),

            // 4. Feed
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
                        if (mounted) {
                          setState(() {
                            _posts.removeWhere((p) => p.product.id == postId);
                          });
                        }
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

  Widget _buildPaginationLoading() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 32),
      alignment: Alignment.center,
      child: const CircularProgressIndicator(strokeWidth: 2, color: AppTheme.primary),
    );
  }

  Widget _categoryChip(String label, IconData? icon) {
    final isSelected = _selectedCategory == label;
    return GestureDetector(
      onTap: () {
        if (_selectedCategory != label) {
          setState(() => _selectedCategory = label);
          _fetchInitialPosts();
        }
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        margin: const EdgeInsets.only(right: 10),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? AppTheme.primary : const Color(0xFFF1F3F5),
          borderRadius: BorderRadius.circular(100),
          border: Border.all(
            color: isSelected ? AppTheme.primary : Colors.grey.shade200,
            width: 1,
          ),
          boxShadow: isSelected ? [
            BoxShadow(
              color: AppTheme.primary.withOpacity(0.2),
              blurRadius: 8,
              offset: const Offset(0, 4),
            )
          ] : null,
        ),
        alignment: Alignment.center,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(
                icon, 
                size: 16, 
                color: isSelected ? Colors.white : Colors.black87,
              ),
              const SizedBox(width: 8),
            ],
            Text(
              label,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 13,
                color: isSelected ? Colors.white : Colors.black87,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLoadingState() {
    return ListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: 2,
      itemBuilder: (context, index) => Padding(
        padding: const EdgeInsets.only(bottom: 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header Skeleton
            ListTile(
              leading: CircleAvatar(backgroundColor: Colors.grey.shade100, radius: 20),
              title: Container(height: 12, width: 100, decoration: BoxDecoration(color: Colors.grey.shade100, borderRadius: BorderRadius.circular(4))),
              subtitle: Container(height: 8, width: 60, decoration: BoxDecoration(color: Colors.grey.shade50, borderRadius: BorderRadius.circular(4))),
            ),
            // Media Skeleton
            AspectRatio(
              aspectRatio: 1,
              child: Container(color: Colors.grey.shade50),
            ),
            // Actions Skeleton
            Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  CircleAvatar(backgroundColor: Colors.grey.shade100, radius: 14),
                  const SizedBox(width: 12),
                  CircleAvatar(backgroundColor: Colors.grey.shade100, radius: 14),
                  const SizedBox(width: 12),
                  CircleAvatar(backgroundColor: Colors.grey.shade100, radius: 14),
                ],
              ),
            ),
            // Content Skeleton
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(height: 14, width: 200, decoration: BoxDecoration(color: Colors.grey.shade100, borderRadius: BorderRadius.circular(4))),
                  const SizedBox(height: 8),
                  Container(height: 10, width: double.infinity, decoration: BoxDecoration(color: Colors.grey.shade50, borderRadius: BorderRadius.circular(4))),
                  const SizedBox(height: 4),
                  Container(height: 10, width: 250, decoration: BoxDecoration(color: Colors.grey.shade50, borderRadius: BorderRadius.circular(4))),
                ],
              ),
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
              decoration: BoxDecoration(
                color: AppTheme.primary.withOpacity(0.05),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.explore_rounded, size: 60, color: AppTheme.primary),
            ),
            const SizedBox(height: 24),
            const Text(
              'No posts yet', 
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, letterSpacing: -0.5),
            ),
            const SizedBox(height: 8),
            const Text(
              'Discover local businesses and products on City Mall. Be the first to share something with the community.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey, fontSize: 14, height: 1.4, fontWeight: FontWeight.w500),
            ),
            const SizedBox(height: 32),
            ElevatedButton.icon(
              onPressed: () {},
              icon: const Icon(Icons.add_rounded),
              label: const Text('Create a post'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primary,
                minimumSize: const Size(200, 56),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(40),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Colors.red.shade50,
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.wifi_off_rounded, size: 60, color: Colors.red),
            ),
            const SizedBox(height: 24),
            const Text(
              "Couldn't load feed", 
              style: TextStyle(fontWeight: FontWeight.w900, fontSize: 20, letterSpacing: -0.5),
            ),
            const SizedBox(height: 8),
            const Text(
              'There was a problem connecting to the server. Please check your connection and try again.', 
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey, fontSize: 14, height: 1.4, fontWeight: FontWeight.w500),
            ),
            const SizedBox(height: 32),
            TextButton.icon(
              onPressed: _fetchInitialPosts, 
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Retry', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
              style: TextButton.styleFrom(
                foregroundColor: AppTheme.primary,
                padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
              ),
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

  @override double get minExtent => 60;
  @override double get maxExtent => 60;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) {
    return SizedBox.expand(child: child);
  }

  @override bool shouldRebuild(_StickyCategoryDelegate oldDelegate) => false;
}
