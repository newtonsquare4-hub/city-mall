import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/app_theme.dart';
import '../../models/ai_search_result.dart';
import '../../models/search_result.dart';
import '../../services/ai_search_service.dart';
import '../discover/product_detail_screen.dart';
import '../../models/product.dart';

class SmartSearchResultsScreen extends StatefulWidget {
  final String query;

  const SmartSearchResultsScreen({
    super.key,
    required this.query,
  });

  @override
  State<SmartSearchResultsScreen> createState() => _SmartSearchResultsScreenState();
}

class _SmartSearchResultsScreenState extends State<SmartSearchResultsScreen> {
  final _aiSearchService = AiSearchService();
  late Future<SearchResultSet> _resultsFuture;
  final _supabase = Supabase.instance.client;

  @override
  void initState() {
    super.initState();
    _resultsFuture = _aiSearchService.search(query: widget.query);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.black, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          widget.query.trim().isEmpty ? 'AI Smart Search' : '"${widget.query}"',
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: Colors.black),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        centerTitle: true,
      ),
      body: FutureBuilder<SearchResultSet>(
        future: _resultsFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return _buildLoadingState();
          }

          if (snapshot.hasError) {
            return _buildErrorState();
          }

          final results = snapshot.data!;

          if (results.isEmpty) {
            return _buildEmptyState();
          }

          return SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.only(bottom: 40),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // AI Summary Card
                Padding(
                  padding: const EdgeInsets.all(20),
                  child: Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: AppTheme.primary.withValues(alpha: 0.05),
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: AppTheme.primary.withValues(alpha: 0.1)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.auto_awesome_rounded, color: AppTheme.peach, size: 18),
                            const SizedBox(width: 8),
                            Text('MOVA AI INSIGHT', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 11, color: Colors.grey.shade700, letterSpacing: 0.5)),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Text(
                          results.aiSummary,
                          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, height: 1.5, color: Colors.black87),
                        ),
                      ],
                    ),
                  ),
                ),

                if (results.movaResults.isNotEmpty) ...[
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 24, vertical: 8),
                    child: Text('On Mova', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 2,
                        childAspectRatio: 0.72,
                        crossAxisSpacing: 12,
                        mainAxisSpacing: 12,
                      ),
                      itemCount: results.movaResults.length,
                      itemBuilder: (context, index) => _buildProductCard(results.movaResults[index]),
                    ),
                  ),
                ],

                if (results.webResults.isNotEmpty) ...[
                  const Padding(
                    padding: EdgeInsets.fromLTRB(24, 40, 24, 16),
                    child: Text('Web Recommendations', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: Colors.grey)),
                  ),
                  ...results.webResults.map((r) => _buildWebResultRow(r)),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildProductCard(AiSearchResult result) {
    return GestureDetector(
      onTap: () {
        if (result.productId != null) {
          _supabase.from('products').select().eq('id', result.productId!).single().then((res) {
            if (mounted) {
              Navigator.push(context, MaterialPageRoute(builder: (c) => ProductDetailScreen(product: Product.fromMap(res))));
            }
          });
        }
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
                  Text(result.price ?? 'Contact for price', style: const TextStyle(color: AppTheme.primary, fontWeight: FontWeight.w900, fontSize: 14)),
                ],
              ),
            ),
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

  Widget _buildWebResultRow(AiSearchResult result) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFFF8F9FA),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10)),
              child: const Icon(Icons.public_rounded, color: Colors.blue, size: 18),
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
            const Icon(Icons.arrow_forward_ios_rounded, size: 14, color: Colors.grey),
          ],
        ),
      ),
    );
  }

  Widget _buildLoadingState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const CircularProgressIndicator(color: AppTheme.primary),
          const SizedBox(height: 24),
          const Text('Asking Mova AI...', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
          const SizedBox(height: 8),
          Text('Finding the best matches for you', style: TextStyle(color: Colors.grey.shade600, fontWeight: FontWeight.w500)),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(child: Padding(
      padding: const EdgeInsets.all(40),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.search_off_rounded, size: 64, color: Colors.grey),
          const SizedBox(height: 24),
          const Text('No products found', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 20)),
          const SizedBox(height: 8),
          const Text(
            'We couldn\'t find any matching products on Mova. Try a different search or browse Discover.', 
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.grey, height: 1.4),
          ),
          const SizedBox(height: 32),
          ElevatedButton(
            onPressed: () => Navigator.pop(context),
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primary, minimumSize: const Size(200, 56)),
            child: const Text('Go back'),
          ),
        ],
      ),
    ));
  }

  Widget _buildErrorState() {
    return Center(child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Icon(Icons.error_outline_rounded, size: 60, color: Colors.red),
        const SizedBox(height: 16),
        const Text('Search failed', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
        const Text('Please check your connection and try again.'),
        const SizedBox(height: 24),
        TextButton(onPressed: () => setState(() {
          _resultsFuture = _aiSearchService.search(query: widget.query);
        }), child: const Text('Retry')),
      ],
    ));
  }
}
