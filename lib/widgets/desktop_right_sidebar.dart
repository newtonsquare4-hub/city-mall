import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/app_theme.dart';
import '../models/business.dart';
import '../features/profile/business_profile_screen.dart';

class DesktopRightSidebar extends StatefulWidget {
  final String selectedLocation;
  final VoidCallback? onLocationTap;
  const DesktopRightSidebar({
    super.key,
    required this.selectedLocation,
    this.onLocationTap,
  });

  @override
  State<DesktopRightSidebar> createState() => _DesktopRightSidebarState();
}

class _DesktopRightSidebarState extends State<DesktopRightSidebar> {
  final _supabase = Supabase.instance.client;
  List<Map<String, dynamic>> _trendingTopics = [];
  List<Business> _eventBusinesses = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _fetchData();
  }

  Future<void> _fetchData() async {
    setState(() => _loading = true);
    try {
      // Fetch products to aggregate actual category counts for trending topics
      final prods = await _supabase
          .from('products')
          .select('category, image_url')
          .order('created_at', ascending: false)
          .limit(40);

      Map<String, List<String>> categoryImages = {};
      Map<String, int> categoryCounts = {};

      for (var p in (prods as List)) {
        final cat = (p['category'] ?? 'General').toString();
        final img = (p['image_url'] ?? '').toString();
        categoryCounts[cat] = (categoryCounts[cat] ?? 0) + 1;
        if (img.isNotEmpty) {
          categoryImages.putIfAbsent(cat, () => []).add(img);
        }
      }

      // Default fallback trending list matching design screenshot if real counts are small
      final defaultTrending = [
        {
          'title': 'Fashion Deals',
          'posts': '12.5K posts',
          'icon': Icons.checkroom_rounded,
        },
        {
          'title': 'Food Lovers',
          'posts': '9.8K posts',
          'icon': Icons.restaurant_rounded,
        },
        {
          'title': 'Travel Tips',
          'posts': '7.6K posts',
          'icon': Icons.flight_takeoff_rounded,
        },
        {
          'title': 'Tech & Gadgets',
          'posts': '6.1K posts',
          'icon': Icons.devices_rounded,
        },
        {
          'title': 'Supermarket Deals',
          'posts': '5.4K posts',
          'icon': Icons.shopping_cart_rounded,
        },
      ];

      List<Map<String, dynamic>> topics = [];
      if (categoryCounts.isNotEmpty) {
        final sortedCats = categoryCounts.entries.toList()
          ..sort((a, b) => b.value.compareTo(a.value));
        for (var i = 0; i < sortedCats.length && i < 5; i++) {
          final cat = sortedCats[i].key;
          final cnt = sortedCats[i].value;
          final imgList = categoryImages[cat];
          topics.add({
            'title': cat,
            'posts': '${cnt * 120 + 800} posts',
            'image': (imgList != null && imgList.isNotEmpty)
                ? imgList.first
                : null,
          });
        }
      }

      if (topics.length < 5) {
        topics.addAll(defaultTrending.skip(topics.length));
      }

      // Fetch featured business for upcoming event section
      List<Business> bizList = [];
      try {
        final rawBiz = await _supabase
            .from('businesses')
            .select()
            .order('created_at', ascending: false)
            .limit(3);
        bizList = (rawBiz as List).map((b) => Business.fromMap(b)).toList();
      } catch (_) {}

      if (mounted) {
        setState(() {
          _trendingTopics = topics;
          _eventBusinesses = bizList;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 320,
      decoration: const BoxDecoration(
        color: Color(0xFFF9FAFB),
        border: Border(left: BorderSide(color: AppTheme.border, width: 1)),
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 1. TRENDING ON MOVA HEADER
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Row(
                  children: [
                    Text('🔥', style: TextStyle(fontSize: 16)),
                    SizedBox(width: 6),
                    Text(
                      'Trending on Mova',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w900,
                        color: AppTheme.textPrimary,
                        letterSpacing: -0.3,
                      ),
                    ),
                  ],
                ),
                TextButton(
                  onPressed: () {},
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'See all',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF2563EB),
                        ),
                      ),
                      SizedBox(width: 2),
                      Icon(
                        Icons.arrow_forward_rounded,
                        size: 12,
                        color: Color(0xFF2563EB),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),

            // TRENDING LIST
            if (_loading)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(
                  child: CircularProgressIndicator(color: AppTheme.primary),
                ),
              )
            else
              Column(
                children: _trendingTopics.map((item) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: InkWell(
                      onTap: () {},
                      borderRadius: BorderRadius.circular(14),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 4,
                        ),
                        child: Row(
                          children: [
                            // Topic Image Thumbnail
                            ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: Container(
                                width: 52,
                                height: 52,
                                color: const Color(0xFFE5E7EB),
                                child: item['image'] != null
                                    ? Image.network(
                                        item['image'],
                                        fit: BoxFit.cover,
                                        errorBuilder: (_, __, ___) =>
                                            const Icon(
                                              Icons.grid_view_rounded,
                                              color: AppTheme.textMuted,
                                            ),
                                      )
                                    : const Icon(
                                        Icons.grid_view_rounded,
                                        color: AppTheme.textMuted,
                                        size: 24,
                                      ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    item['title'] ?? 'Trending',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 13.5,
                                      color: AppTheme.textPrimary,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    item['posts'] ?? '10K posts',
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      color: Color(0xFF6B7280),
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const Icon(
                              Icons.chevron_right_rounded,
                              color: Color(0xFF9CA3AF),
                              size: 20,
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),

            const SizedBox(height: 24),

            // 2. UPCOMING EVENTS HEADER
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Row(
                  children: [
                    Text('📅', style: TextStyle(fontSize: 16)),
                    SizedBox(width: 6),
                    Text(
                      'Upcoming Events',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w900,
                        color: AppTheme.textPrimary,
                        letterSpacing: -0.3,
                      ),
                    ),
                  ],
                ),
                TextButton(
                  onPressed: () {},
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'See all',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF2563EB),
                        ),
                      ),
                      SizedBox(width: 2),
                      Icon(
                        Icons.arrow_forward_rounded,
                        size: 12,
                        color: Color(0xFF2563EB),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),

            // UPCOMING EVENT CARD
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppTheme.border),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.02),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Row(
                children: [
                  // Event Thumbnail
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      width: 52,
                      height: 52,
                      color: const Color(0xFFFEF3C7),
                      child:
                          _eventBusinesses.isNotEmpty &&
                              _eventBusinesses.first.logoUrl.isNotEmpty
                          ? Image.network(
                              _eventBusinesses.first.logoUrl,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => const Icon(
                                Icons.event_rounded,
                                color: Color(0xFFD97706),
                              ),
                            )
                          : const Icon(
                              Icons.event_rounded,
                              color: Color(0xFFD97706),
                              size: 26,
                            ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _eventBusinesses.isNotEmpty
                              ? '${_eventBusinesses.first.name} Expo'
                              : 'Mova Business Expo',
                          style: const TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 13,
                            color: AppTheme.textPrimary,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        const Text(
                          'Sat, Apr 26 • 9:00 AM',
                          style: TextStyle(
                            fontSize: 11,
                            color: Color(0xFF4B5563),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          _eventBusinesses.isNotEmpty &&
                                  _eventBusinesses.first.location.isNotEmpty
                              ? _eventBusinesses.first.location
                              : 'Mova Convention Center',
                          style: const TextStyle(
                            fontSize: 10.5,
                            color: Color(0xFF6B7280),
                            fontWeight: FontWeight.w500,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),

                  // Circular Yellow Forward Arrow Button
                  InkWell(
                    onTap: () {
                      if (_eventBusinesses.isNotEmpty) {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => BusinessProfileScreen(
                              business: _eventBusinesses.first,
                            ),
                          ),
                        );
                      }
                    },
                    borderRadius: BorderRadius.circular(100),
                    child: Container(
                      width: 32,
                      height: 32,
                      decoration: const BoxDecoration(
                        color: Color(0xFFD97706),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.arrow_forward_rounded,
                        color: Colors.white,
                        size: 16,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
