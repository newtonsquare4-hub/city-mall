import 'dart:async';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/app_theme.dart';
import '../../core/responsive.dart';
import '../../models/business.dart';
import '../../models/product.dart';
import '../discover/product_detail_screen.dart';
import '../profile/business_profile_screen.dart';
import '../../services/follow_service.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> with SingleTickerProviderStateMixin {
  final _supabase = Supabase.instance.client;
  final _followService = FollowService();
  final _controller = TextEditingController();
  Timer? _debounce;
  
  List<Business> _businesses = [];
  List<Product> _products = [];
  bool _isLoading = false;
  String _error = '';
  String _query = '';

  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    _tabController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String query) {
    if (_debounce?.isActive ?? false) _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 500), () {
      if (query.trim().isNotEmpty) {
        _performSearch(query.trim());
      } else {
        setState(() {
          _businesses = [];
          _products = [];
          _query = '';
          _error = '';
        });
      }
    });
  }

  Future<void> _performSearch(String query) async {
    setState(() {
      _isLoading = true;
      _query = query;
      _error = '';
    });

    try {
      // 1. Search Businesses
      final businessRes = await _supabase
          .from('businesses')
          .select()
          .or('name.ilike.%$query%,handle.ilike.%$query%,category.ilike.%$query%,location.ilike.%$query%,description.ilike.%$query%')
          .limit(20);

      // 2. Search Products
      final productRes = await _supabase
          .from('products')
          .select()
          .or('title.ilike.%$query%,name.ilike.%$query%,category.ilike.%$query%,business_name.ilike.%$query%,description.ilike.%$query%')
          .limit(20);

      if (mounted) {
        setState(() {
          _businesses = (businessRes as List).map((e) => Business.fromMap(e)).toList();
          _products = (productRes as List).map((e) => Product.fromMap(e)).toList();
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = 'Search failed. Please try again.';
          _isLoading = false;
        });
      }
      debugPrint('Search Error: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDesktop = Responsive.isDesktop(context);
    
    return Scaffold(
      backgroundColor: isDesktop ? const Color(0xFFF8F9FA) : Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.black, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
        title: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: isDesktop ? 600 : double.infinity),
          child: Container(
            height: 42,
            decoration: BoxDecoration(
              color: const Color(0xFFF1F3F5),
              borderRadius: BorderRadius.circular(12),
            ),
            child: TextField(
              controller: _controller,
              autofocus: true,
              onChanged: _onSearchChanged,
              decoration: const InputDecoration(
                hintText: 'Search businesses or products...',
                hintStyle: TextStyle(color: AppTheme.textMuted, fontSize: 14),
                border: InputBorder.none,
                prefixIcon: Icon(Icons.search_rounded, color: AppTheme.textMuted, size: 20),
                contentPadding: EdgeInsets.symmetric(vertical: 10),
              ),
              style: const TextStyle(fontSize: 15),
            ),
          ),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(48),
          child: Container(
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: Colors.grey.shade100)),
            ),
            child: TabBar(
              controller: _tabController,
              indicatorColor: AppTheme.primary,
              indicatorWeight: 3,
              labelColor: AppTheme.primary,
              unselectedLabelColor: Colors.grey,
              labelStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
              tabs: const [
                Tab(text: 'Accounts'),
                Tab(text: 'Products'),
              ],
            ),
          ),
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildBusinessResults(),
          _buildProductResults(),
        ],
      ),
    );
  }

  Widget _buildBusinessResults() {
    if (_isLoading) return _buildLoading();
    if (_error.isNotEmpty) return _buildError();
    if (_query.isEmpty) return _buildInitialState('Search for business accounts');
    if (_businesses.isEmpty) return _buildNoResults('No businesses found for "$_query"');

    return ListView.separated(
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: _businesses.length,
      separatorBuilder: (context, index) => const Divider(height: 1, indent: 80),
      itemBuilder: (context, index) {
        final biz = _businesses[index];
        return _BusinessResultTile(business: biz, followService: _followService);
      },
    );
  }

  Widget _buildProductResults() {
    if (_isLoading) return _buildLoading();
    if (_error.isNotEmpty) return _buildError();
    if (_query.isEmpty) return _buildInitialState('Search for products');
    if (_products.isEmpty) return _buildNoResults('No products found for "$_query"');

    return GridView.builder(
      padding: const EdgeInsets.all(16),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: Responsive.isDesktop(context) ? 4 : 2,
        crossAxisSpacing: 16,
        mainAxisSpacing: 16,
        childAspectRatio: 0.7,
      ),
      itemCount: _products.length,
      itemBuilder: (context, index) {
        final product = _products[index];
        return _ProductResultCard(product: product);
      },
    );
  }

  Widget _buildLoading() {
    return const Center(child: CircularProgressIndicator(color: AppTheme.primary));
  }

  Widget _buildError() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.error_outline_rounded, size: 48, color: Colors.red),
          const SizedBox(height: 16),
          Text(_error, style: const TextStyle(color: Colors.grey)),
          TextButton(
            onPressed: () => _performSearch(_controller.text),
            child: const Text('Retry'),
          ),
        ],
      ),
    );
  }

  Widget _buildInitialState(String message) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.search_rounded, size: 64, color: Colors.grey.shade200),
          const SizedBox(height: 16),
          Text(message, style: TextStyle(color: Colors.grey.shade400, fontWeight: FontWeight.w500)),
        ],
      ),
    );
  }

  Widget _buildNoResults(String message) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.search_off_rounded, size: 64, color: Colors.grey.shade200),
          const SizedBox(height: 16),
          Text(message, style: const TextStyle(color: Colors.grey, fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          const Text('Check the spelling or try generic keywords', style: TextStyle(color: Colors.grey, fontSize: 12)),
        ],
      ),
    );
  }
}

class _BusinessResultTile extends StatelessWidget {
  final Business business;
  final FollowService followService;

  const _BusinessResultTile({required this.business, required this.followService});

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      leading: CircleAvatar(
        radius: 28,
        backgroundColor: Colors.grey.shade100,
        backgroundImage: business.logoUrl.isNotEmpty ? NetworkImage(business.logoUrl) : null,
        child: business.logoUrl.isEmpty 
            ? Text(business.name[0].toUpperCase(), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 20, color: Colors.grey))
            : null,
      ),
      title: Row(
        children: [
          Text(business.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
          if (business.isVerified) ...[
            const SizedBox(width: 4),
            const Icon(Icons.verified_rounded, color: Colors.blue, size: 14),
          ],
        ],
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (business.handle != null)
            Text('@${business.handle}', style: TextStyle(color: Colors.grey.shade600, fontSize: 13)),
          const SizedBox(height: 2),
          Text('${business.category} • ${business.location}', style: TextStyle(color: Colors.grey.shade500, fontSize: 12)),
        ],
      ),
      trailing: OutlinedButton(
        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => BusinessProfileScreen(business: business))),
        style: OutlinedButton.styleFrom(
          side: BorderSide(color: AppTheme.primary.withOpacity(0.5)),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          padding: const EdgeInsets.symmetric(horizontal: 16),
        ),
        child: const Text('View', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.w800, fontSize: 12)),
      ),
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => BusinessProfileScreen(business: business))),
    );
  }
}

class _ProductResultCard extends StatelessWidget {
  final Product product;

  const _ProductResultCard({required this.product});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ProductDetailScreen(product: product))),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.grey.shade100),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
                child: Image.network(
                  product.imageUrl,
                  fit: BoxFit.cover,
                  width: double.infinity,
                  errorBuilder: (context, error, stackTrace) => Container(color: Colors.grey.shade50, child: const Icon(Icons.broken_image_outlined, color: Colors.grey)),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(product.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13), maxLines: 1, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 2),
                  Text('Tsh ${product.price.toInt()}', style: const TextStyle(color: AppTheme.primary, fontWeight: FontWeight.w900, fontSize: 14)),
                  const SizedBox(height: 4),
                  Text(product.businessName, style: TextStyle(color: Colors.grey.shade600, fontSize: 11, fontWeight: FontWeight.w600), maxLines: 1, overflow: TextOverflow.ellipsis),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
