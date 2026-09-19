import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/app_theme.dart';
import '../core/location_hierarchy.dart';
import '../models/business.dart';
import '../models/product.dart';
import '../features/profile/business_profile_screen.dart';
import '../features/discover/product_detail_screen.dart';

class DesktopRightSidebar extends StatefulWidget {
  final String selectedLocation;
  final VoidCallback? onLocationTap;
  const DesktopRightSidebar({super.key, required this.selectedLocation, this.onLocationTap});

  @override
  State<DesktopRightSidebar> createState() => _DesktopRightSidebarState();
}

class _DesktopRightSidebarState extends State<DesktopRightSidebar> {
  final _supabase = Supabase.instance.client;
  List<Business> _nearbyBusinesses = [];
  List<Business> _suggested = [];
  Map<String, int> _categoryCounts = {};
  List<Product> _recentProducts = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _fetch();
  }

  @override
  void didUpdateWidget(covariant DesktopRightSidebar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedLocation != widget.selectedLocation) _fetch();
  }

  Future<void> _fetch() async {
    setState(() => _loading = true);
    try {
      // Nearby businesses – filter by location hierarchy if not All
      List<dynamic> nearbyRaw = [];
      try {
        var q = _supabase.from('businesses').select();
        if (widget.selectedLocation != 'All') {
          final vals = LocationHierarchy.getFilterValues(widget.selectedLocation);
          if (vals.isNotEmpty) {
            final orFilter = vals.map((v) => 'location.ilike.%$v%').join(',');
            q = q.or(orFilter);
          } else {
            q = q.ilike('location', '%${widget.selectedLocation}%');
          }
        }
        nearbyRaw = await q.limit(6);
      } catch (_) {}
      // Suggested – random 5
      List<dynamic> suggestedRaw = [];
      try {
        suggestedRaw = await _supabase.from('businesses').select().limit(5);
      } catch (_) {}
      // Popular categories – count products per category
      Map<String, int> counts = {};
      List<Product> recent = [];
      try {
        final prods = await _supabase.from('products').select('category, created_at, title, image_url, id, business_name, location, business_id, price, description').order('created_at', ascending: false).limit(30);
        for (var p in prods as List) {
          final cat = (p['category'] ?? 'Other').toString();
          counts[cat] = (counts[cat] ?? 0) + 1;
        }
        // Recent products for recently viewed placeholder – use recent 3
        recent = (prods as List).take(3).map((e) => Product.fromMap(e)).toList();
      } catch (_) {}

      if (mounted) setState(() {
        _nearbyBusinesses = nearbyRaw.map((b) => Business.fromMap(b)).toList();
        _suggested = suggestedRaw.map((b) => Business.fromMap(b)).toList();
        _categoryCounts = counts;
        _recentProducts = recent;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 340,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          // Location card
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.grey.shade100), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 12, offset: const Offset(0, 4))]),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [Container(padding: const EdgeInsets.all(8), decoration: BoxDecoration(color: AppTheme.primary.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(10)), child: const Icon(Icons.location_on_rounded, size: 18, color: AppTheme.primary)), const SizedBox(width: 10), const Text('Your location', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13))]),
              const SizedBox(height: 12),
              InkWell(
                onTap: widget.onLocationTap,
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(color: const Color(0xFFF1F3F5), borderRadius: BorderRadius.circular(12)),
                  child: Row(children: [
                    const Icon(Icons.place_rounded, size: 16, color: AppTheme.primary),
                    const SizedBox(width: 6),
                    Expanded(child: Text(widget.selectedLocation == 'All' ? 'All Tanzania' : widget.selectedLocation, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13))),
                    const Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: Colors.black54),
                  ]),
                ),
              ),
              if (widget.selectedLocation != 'All') Padding(padding: const EdgeInsets.only(top: 8), child: Text('Showing businesses near ${widget.selectedLocation}', style: TextStyle(color: Colors.grey.shade600, fontSize: 11))),
            ]),
          ),
          const SizedBox(height: 16),
          // Nearby businesses
          if (_loading)
            const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator(strokeWidth: 2)))
          else ...[
            if (_nearbyBusinesses.isNotEmpty) ...[
              _sectionHeader('Nearby businesses', Icons.storefront_rounded),
              const SizedBox(height: 8),
              Container(
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.grey.shade100)),
                child: Column(children: _nearbyBusinesses.take(5).map((b) => _businessTile(b)).toList()),
              ),
              const SizedBox(height: 16),
            ],
            if (_categoryCounts.isNotEmpty) ...[
              _sectionHeader('Popular categories', Icons.category_rounded),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.grey.shade100)),
                child: Wrap(spacing: 8, runSpacing: 8, children: _categoryCounts.entries.take(6).map((e) => _categoryChip(e.key, e.value)).toList()),
              ),
              const SizedBox(height: 16),
            ],
            if (_suggested.isNotEmpty) ...[
              _sectionHeader('Suggested businesses', Icons.recommend_rounded),
              const SizedBox(height: 8),
              Container(
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.grey.shade100)),
                child: Column(children: _suggested.take(4).map((b) => _businessTile(b, subtitle: b.category)).toList()),
              ),
              const SizedBox(height: 16),
            ],
            if (_recentProducts.isNotEmpty) ...[
              _sectionHeader('Recently added', Icons.history_rounded),
              const SizedBox(height: 8),
              Container(
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.grey.shade100)),
                child: Column(children: _recentProducts.map((p) => _productTile(p)).toList()),
              ),
            ],
          ],
        ]),
      ),
    );
  }

  Widget _sectionHeader(String title, IconData icon) => Row(children: [Icon(icon, size: 16, color: Colors.black87), const SizedBox(width: 6), Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13))]);

  Widget _businessTile(Business b, {String? subtitle}) {
    return InkWell(
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => BusinessProfileScreen(business: b))),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(children: [
          CircleAvatar(radius: 20, backgroundColor: Colors.grey.shade100, backgroundImage: b.logoUrl.isNotEmpty ? NetworkImage(b.logoUrl) : null, child: b.logoUrl.isEmpty ? Text(b.name.isNotEmpty ? b.name[0].toUpperCase() : '?', style: const TextStyle(fontWeight: FontWeight.w800)) : null),
          const SizedBox(width: 10),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(b.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13), maxLines: 1, overflow: TextOverflow.ellipsis), Text(subtitle ?? b.location, style: TextStyle(color: Colors.grey.shade600, fontSize: 11), maxLines: 1, overflow: TextOverflow.ellipsis)])),
          const Icon(Icons.chevron_right_rounded, size: 16, color: Colors.grey),
        ]),
      ),
    );
  }

  Widget _productTile(Product p) {
    return InkWell(
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ProductDetailScreen(product: p))),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(children: [
          ClipRRect(borderRadius: BorderRadius.circular(8), child: p.imageUrl.isNotEmpty ? Image.network(p.imageUrl, width: 48, height: 48, fit: BoxFit.cover, errorBuilder: (_, __, ___) => Container(width: 48, height: 48, color: Colors.grey.shade100, child: const Icon(Icons.image_outlined, size: 16))) : Container(width: 48, height: 48, color: Colors.grey.shade100, child: const Icon(Icons.image_outlined, size: 16))),
          const SizedBox(width: 10),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(p.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12), maxLines: 1, overflow: TextOverflow.ellipsis), Text('${p.businessName} • ${AppTheme.formatCurrency(p.price)}', style: TextStyle(color: Colors.grey.shade600, fontSize: 11), maxLines: 1, overflow: TextOverflow.ellipsis)])),
        ]),
      ),
    );
  }

  Widget _categoryChip(String label, int count) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(color: const Color(0xFFF1F3F5), borderRadius: BorderRadius.circular(100), border: Border.all(color: Colors.grey.shade200)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [Text(label, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 11)), const SizedBox(width: 6), Container(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2), decoration: BoxDecoration(color: AppTheme.primary, borderRadius: BorderRadius.circular(100)), child: Text('$count', style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w800)))]),
      );
}
