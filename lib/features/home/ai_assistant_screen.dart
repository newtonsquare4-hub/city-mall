import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:image_picker/image_picker.dart';
import '../../core/app_theme.dart';
import '../../models/product.dart';
import '../../models/ai_search_result.dart';
import '../../models/search_result.dart';
import '../../core/responsive.dart';
import '../../services/ai_search_service.dart';
import '../../services/location_service.dart';
import '../discover/product_detail_screen.dart';

class AiAssistantScreen extends StatefulWidget {
  const AiAssistantScreen({super.key});

  @override
  State<AiAssistantScreen> createState() => _AiAssistantScreenState();
}

class _AiAssistantScreenState extends State<AiAssistantScreen> {
  final TextEditingController _controller = TextEditingController();
  final _aiSearchService = AiSearchService();
  final _supabase = Supabase.instance.client;
  final _locationService = LocationService();
  final _picker = ImagePicker();

  SearchResultSet? _searchResult;
  List<Product> _recentProducts = [];
  bool _isSearching = false;
  String _loadingStatus = '';
  final List<String> _recentSearches = [];

  @override
  void initState() {
    super.initState();
    _fetchRecentlyAdded();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _fetchRecentlyAdded() async {
    try {
      final response = await _supabase
          .from('products')
          .select()
          .order('created_at', ascending: false)
          .limit(10);
      
      if (mounted) {
        setState(() {
          _recentProducts = (response as List).map((p) => Product.fromMap(p)).toList();
        });
      }
    } catch (e) {
      debugPrint('Error fetching recent products for AI: $e');
    }
  }

  Future<void> _handleSearch(String query) async {
    if (query.trim().isEmpty) return;
    
    setState(() {
      _isSearching = true;
      _searchResult = null;
      _loadingStatus = 'Understanding your request...';
      if (!_recentSearches.contains(query)) {
        _recentSearches.insert(0, query);
      }
    });

    try {
      final currentLocation = _locationService.getCurrentLocation();
      
      if (mounted) setState(() => _loadingStatus = 'Searching Mova products...');
      
      final results = await _aiSearchService.search(
        query: query,
        locationContext: {
          'address': currentLocation.name,
          'area': currentLocation.name.split(',')[0],
          'latitude': currentLocation.latitude,
          'longitude': currentLocation.longitude,
        },
      );
      
      if (mounted) {
        setState(() {
          _searchResult = results;
          _isSearching = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isSearching = false;
          _searchResult = SearchResultSet(
            movaResults: [],
            webResults: [],
            aiSummary: "I encountered an error connecting to our search engines. Please try again.",
          );
        });
      }
    }
  }

  Future<void> _handleImageSearch() async {
    final XFile? image = await _picker.pickImage(source: ImageSource.gallery);
    if (image == null) return;

    setState(() {
      _isSearching = true;
      _searchResult = null;
      _loadingStatus = 'Analyzing your image...';
    });

    try {
      final results = await _aiSearchService.searchByImage(image.path);
      if (mounted) {
        setState(() {
          _searchResult = results;
          _isSearching = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isSearching = false;
          _searchResult = SearchResultSet(
            movaResults: [],
            webResults: [],
            aiSummary: "I couldn't analyze the image. Please try again with a clearer photo.",
          );
        });
      }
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
          icon: const Icon(Icons.close_rounded, color: Colors.black),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text('Ask Mova AI', style: TextStyle(color: Colors.black, fontWeight: FontWeight.w900, fontSize: 20)),
        centerTitle: true,
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: isDesktop ? 860 : double.infinity),
          child: Container(
            margin: isDesktop ? const EdgeInsets.all(24) : EdgeInsets.zero,
            decoration: isDesktop ? BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: Colors.grey.shade100), boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 16, offset: const Offset(0, 4))]) : null,
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              child: Padding(
                padding: isDesktop ? const EdgeInsets.all(24) : EdgeInsets.zero,
                child: Column(
                  children: [
                    if (!_isSearching && _searchResult == null) _buildHero(),
                    if (!_isSearching) _buildSearchBox(),
                    if (_isSearching) _buildLoadingState(),
                    if (!_isSearching && _searchResult != null) _buildSearchResults(),
                    if (!_isSearching && _searchResult == null) ...[
                      _buildSuggestedSearches(),
                      _buildRecentSearches(),
                    ],
                    const SizedBox(height: 40),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHero() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(24, 40, 24, 0),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppTheme.primary.withValues(alpha: 0.05),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.auto_awesome_rounded, size: 48, color: AppTheme.primary),
          ),
          const SizedBox(height: 24),
          const Text(
            'What are you looking for?',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, letterSpacing: -0.8),
          ),
          const SizedBox(height: 8),
          Text(
            'Find any product or business in your city instantly.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.grey.shade600, fontSize: 16, fontWeight: FontWeight.w500),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchBox() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFF8F9FA),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.grey.shade200),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.02), blurRadius: 15, offset: const Offset(0, 5))
        ],
      ),
      child: Row(
        children: [
          const Icon(Icons.search_rounded, color: AppTheme.primary, size: 24),
          const SizedBox(width: 12),
          Expanded(
            child: TextField(
              controller: _controller,
              onSubmitted: _handleSearch,
              autofocus: false,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              decoration: const InputDecoration(
                hintText: 'Try "Red shoes under 100,000"',
                hintStyle: TextStyle(color: Colors.grey, fontSize: 14, fontWeight: FontWeight.w500),
                border: InputBorder.none,
                focusedBorder: InputBorder.none,
                enabledBorder: InputBorder.none,
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.camera_alt_outlined, color: Colors.grey, size: 22),
            onPressed: _handleImageSearch,
          ),
          if (_controller.text.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.send_rounded, color: AppTheme.primary),
              onPressed: () => _handleSearch(_controller.text),
            ),
        ],
      ),
    );
  }

  Widget _buildSuggestedSearches() {
    final suggestions = [
      'Black sneakers under 80,000',
      'Bakery near me',
      'iPhone 13 prices',
      'Blue shirts in Kawe',
      'Laptop repair shops',
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(24, 0, 24, 16),
          child: Text('Suggested searches', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: Colors.grey)),
        ),
        SizedBox(
          height: 40,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            itemCount: suggestions.length,
            itemBuilder: (context, index) => Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ActionChip(
                label: Text(suggestions[index], style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
                onPressed: () {
                  _controller.text = suggestions[index];
                  _handleSearch(suggestions[index]);
                },
                backgroundColor: Colors.white,
                side: BorderSide(color: Colors.grey.shade100),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(100)),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildRecentSearches() {
    if (_recentSearches.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(24, 40, 24, 16),
          child: Text('Recent', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: Colors.grey)),
        ),
        ..._recentSearches.take(3).map((s) => ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 24),
          leading: const Icon(Icons.history_rounded, color: Colors.grey, size: 20),
          title: Text(s, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
          onTap: () {
            _controller.text = s;
            _handleSearch(s);
          },
          trailing: const Icon(Icons.north_west_rounded, size: 16, color: Colors.grey),
        )),
      ],
    );
  }

  Widget _buildSearchResults() {
    final results = _searchResult!;
    final isDesktop = Responsive.isDesktop(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // AI Narrative Summary
        Padding(
          padding: EdgeInsets.symmetric(horizontal: isDesktop ? 0 : 24),
          child: Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppTheme.primary.withValues(alpha: 0.04),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: AppTheme.primary.withValues(alpha: 0.1)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.auto_awesome_rounded, color: AppTheme.peach, size: 18),
                    const SizedBox(width: 10),
                    Text('MOVA AI RESPONSE', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 11, color: Colors.grey.shade700, letterSpacing: 1.0)),
                  ],
                ),
                const SizedBox(height: 12),
                Text(results.aiSummary, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, height: 1.5, color: Colors.black87)),
              ],
            ),
          ),
        ),
        const SizedBox(height: 32),
        // Results Section
        if (results.movaResults.isNotEmpty) ...[
          Padding(
            padding: EdgeInsets.symmetric(horizontal: isDesktop ? 0 : 24, vertical: 8),
            child: const Text('Available on Mova', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
          ),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: isDesktop ? 0 : 12),
            child: GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: isDesktop ? 3 : 2,
                childAspectRatio: isDesktop ? 0.78 : 0.72,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
              ),
              itemCount: results.movaResults.length,
              itemBuilder: (context, index) => _buildProductCard(results.movaResults[index]),
            ),
          ),
        ],

        if (results.movaResults.isEmpty)
           Padding(
            padding: const EdgeInsets.all(40),
            child: Center(
              child: Column(
                children: [
                  const Icon(Icons.search_off_rounded, size: 48, color: Colors.grey),
                  const SizedBox(height: 16),
                  const Text('No exact matches on Mova', style: TextStyle(fontWeight: FontWeight.w800, color: Colors.grey)),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: () => setState(() => _searchResult = null), 
                    child: const Text('Try a different search')
                  ),
                ],
              ),
            ),
          ),

        // Web Recommendations (Clearly separated)
        if (results.webResults.isNotEmpty) ...[
          const Padding(
            padding: EdgeInsets.fromLTRB(24, 40, 24, 16),
            child: Text('Additional Web Insights', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: Colors.grey)),
          ),
          ...results.webResults.map((r) => _buildWebResultRow(r)),
        ],

        Padding(
          padding: const EdgeInsets.all(24),
          child: ElevatedButton(
            onPressed: () => setState(() => _searchResult = null),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.black,
              minimumSize: const Size(double.infinity, 56),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            ),
            child: const Text('New Search', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ),
      ],
    );
  }

  Widget _buildProductCard(AiSearchResult result) {
    return GestureDetector(
      onTap: () {
        if (result.productId != null) _navigateToProduct(result.productId!);
      },
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.grey.shade100),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
                child: Image.network(
                  result.imageUrl ?? '', 
                  fit: BoxFit.cover, 
                  width: double.infinity,
                  errorBuilder: (c, e, s) => Container(color: Colors.grey.shade50, child: const Icon(Icons.image_outlined, color: Colors.grey)),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _buildMatchBadge(result.matchType),
                      const SizedBox(width: 4),
                      Expanded(child: Text(result.sourceName, style: const TextStyle(fontSize: 10, color: Colors.grey, fontWeight: FontWeight.w700), maxLines: 1, overflow: TextOverflow.ellipsis)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(result.title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13, height: 1.2), maxLines: 2, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 4),
                  Text(result.price ?? 'Price on ask', style: const TextStyle(color: AppTheme.primary, fontWeight: FontWeight.w900, fontSize: 14)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildWebResultRow(AiSearchResult result) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFFF8F9FA),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10)),
              child: const Icon(Icons.public_rounded, color: Colors.blue, size: 20),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(result.title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13), maxLines: 1, overflow: TextOverflow.ellipsis),
                  Text(result.sourceName, style: const TextStyle(color: Colors.grey, fontSize: 11, fontWeight: FontWeight.w600)),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: Colors.grey),
          ],
        ),
      ),
    );
  }

  Widget _buildMatchBadge(MatchType type) {
    Color color;
    String label;
    switch (type) {
      case MatchType.exact:
        color = Colors.green;
        label = 'EXACT MATCH';
        break;
      case MatchType.close:
        color = Colors.blue;
        label = 'CLOSE MATCH';
        break;
      case MatchType.related:
        color = Colors.orange;
        label = 'RELATED';
        break;
      default:
        return const SizedBox.shrink();
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Text(
        label,
        style: TextStyle(color: color, fontSize: 8, fontWeight: FontWeight.w900),
      ),
    );
  }

  Future<void> _navigateToProduct(String id) async {
    try {
      final res = await _supabase.from('products').select().eq('id', id).single();
      if (mounted) {
        Navigator.push(context, MaterialPageRoute(builder: (c) => ProductDetailScreen(product: Product.fromMap(res))));
      }
    } catch (e) {
      debugPrint('Failed to navigate to product: $e');
    }
  }

  Widget _buildLoadingState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 80, horizontal: 40),
        child: Column(
          children: [
            const SizedBox(
              width: 60,
              height: 60,
              child: CircularProgressIndicator(color: AppTheme.primary, strokeWidth: 3),
            ),
            const SizedBox(height: 32),
            const Text('Processing search...', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
            const SizedBox(height: 12),
            Text(
              _loadingStatus, 
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey.shade600, fontWeight: FontWeight.w600, fontSize: 14),
            ),
          ],
        ),
      ),
    );
  }
}
