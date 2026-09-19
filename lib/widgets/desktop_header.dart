import 'package:flutter/material.dart';
import 'package:badges/badges.dart' as badges;
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/app_theme.dart';
import '../core/location_hierarchy.dart';
import '../services/notification_service.dart';
import '../services/cart_service.dart';
import '../services/profile_service.dart';
import '../services/app_location.dart';
import '../features/home/search_screen.dart';
import '../features/home/ai_assistant_screen.dart';
import '../features/home/smart_search_results_screen.dart';
import '../features/profile/notifications_screen.dart';
import '../features/cart/cart_screen.dart';
import '../features/profile/profile_screen.dart';

class DesktopHeader extends StatefulWidget {
  final void Function(int index)? onNavigate;
  const DesktopHeader({super.key, this.onNavigate});

  @override
  State<DesktopHeader> createState() => _DesktopHeaderState();
}

class _DesktopHeaderState extends State<DesktopHeader> {
  final _searchController = TextEditingController();
  final _notifService = NotificationService();
  final _cartService = CartService();
  String? _avatarUrl;
  String _displayName = '';

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) return;
      final p = await ProfileService().fetchOrCreateMyProfile();
      if (mounted) setState(() {
        _avatarUrl = p.avatarUrl ?? user.userMetadata?['avatar_url']?.toString();
        _displayName = p.displayName ?? user.userMetadata?['full_name']?.toString() ?? user.email?.split('@').first ?? '';
      });
    } catch (_) {}
  }

  void _submitSearch(String query) {
    if (query.trim().isEmpty) {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const SearchScreen()));
      return;
    }
    Navigator.push(context, MaterialPageRoute(builder: (_) => SmartSearchResultsScreen(query: query.trim())));
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 64,
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: Colors.grey.shade200)),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 12, offset: const Offset(0, 4))],
      ),
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        children: [
          // Left: Mova brand
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              onTap: () => widget.onNavigate?.call(0),
              child: Row(children: [
                Container(padding: const EdgeInsets.all(8), decoration: BoxDecoration(color: AppTheme.primary, borderRadius: BorderRadius.circular(10)), child: const Icon(Icons.shopping_bag_rounded, color: Colors.white, size: 18)),
                const SizedBox(width: 10),
                const Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                  Text('Mova', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900, letterSpacing: -0.8, color: AppTheme.primary, height: 1)),
                  Text('Shop • Connect • Support', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: Colors.grey, letterSpacing: 0.2)),
                ]),
              ]),
            ),
          ),
          const SizedBox(width: 12),
          ValueListenableBuilder<String>(
            valueListenable: AppLocation.selected,
            builder: (context, loc, _) => InkWell(
              onTap: () => _showLocationPicker(context, loc),
              borderRadius: BorderRadius.circular(100),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(color: const Color(0xFFF1F3F5), borderRadius: BorderRadius.circular(100), border: Border.all(color: Colors.grey.shade200)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.location_on_rounded, size: 14, color: AppTheme.primary),
                  const SizedBox(width: 4),
                  Text(loc == 'All' ? 'All Tanzania' : loc, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                  const Icon(Icons.keyboard_arrow_down_rounded, size: 14, color: Colors.black54),
                ]),
              ),
            ),
          ),
          const SizedBox(width: 16),
          // Center: large search bar
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Container(
                  height: 42,
                  decoration: BoxDecoration(color: const Color(0xFFF1F3F5), borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.grey.shade200)),
                  child: Row(children: [
                    const SizedBox(width: 12),
                    const Icon(Icons.search_rounded, color: Colors.grey, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _searchController,
                        onSubmitted: _submitSearch,
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
                        decoration: const InputDecoration(hintText: 'Search products, businesses, categories...', hintStyle: TextStyle(color: Colors.grey, fontSize: 13), border: InputBorder.none, isDense: true, contentPadding: EdgeInsets.symmetric(vertical: 10)),
                      ),
                    ),
                    if (_searchController.text.isNotEmpty)
                      IconButton(icon: const Icon(Icons.close_rounded, size: 16), onPressed: () => setState(() => _searchController.clear()), padding: EdgeInsets.zero, constraints: const BoxConstraints()),
                    InkWell(
                      onTap: () => _submitSearch(_searchController.text),
                      borderRadius: BorderRadius.circular(8),
                      child: Container(margin: const EdgeInsets.all(4), padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8), decoration: BoxDecoration(color: AppTheme.primary, borderRadius: BorderRadius.circular(8)), child: const Text('Search', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12))),
                    ),
                  ]),
                ),
              ),
            ),
          ),
          const SizedBox(width: 20),
          // Right: AI, Notifications, Cart, Profile
          _headerIconButton(icon: Icons.auto_awesome_rounded, bg: AppTheme.peach.withValues(alpha: 0.12), color: AppTheme.peach, onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AiAssistantScreen())), tooltip: 'AI Shopping'),
          const SizedBox(width: 8),
          StreamBuilder<int>(
            stream: _notifService.watchUnreadCount(),
            builder: (context, snap) {
              final count = snap.data ?? 0;
              return badges.Badge(
                position: badges.BadgePosition.topEnd(top: 2, end: 2),
                showBadge: count > 0,
                badgeContent: Text(count > 99 ? '99+' : count.toString(), style: const TextStyle(color: Colors.white, fontSize: 8, fontWeight: FontWeight.bold)),
                badgeStyle: const badges.BadgeStyle(badgeColor: AppTheme.primary, padding: EdgeInsets.all(4)),
                child: _headerIconButton(icon: Icons.notifications_none_rounded, onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const NotificationsScreen())), tooltip: 'Notifications'),
              );
            },
          ),
          const SizedBox(width: 8),
          StreamBuilder<int>(
            stream: _cartService.watchCartCount(),
            builder: (context, snap) {
              final count = snap.data ?? 0;
              final btn = _headerIconButton(icon: Icons.shopping_cart_outlined, onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CartScreen())), tooltip: 'Cart');
              if (count == 0) return btn;
              return badges.Badge(
                position: badges.BadgePosition.topEnd(top: 2, end: 2),
                showBadge: true,
                badgeContent: Text(count > 99 ? '99+' : count.toString(), style: const TextStyle(color: Colors.white, fontSize: 8, fontWeight: FontWeight.bold)),
                badgeStyle: const badges.BadgeStyle(badgeColor: AppTheme.primary, padding: EdgeInsets.all(4)),
                child: btn,
              );
            },
          ),
          const SizedBox(width: 10),
          // Profile avatar
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              onTap: () => widget.onNavigate?.call(4),
              child: Container(
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.grey.shade200)),
                child: CircleAvatar(
                  radius: 16,
                  backgroundColor: Colors.grey.shade100,
                  backgroundImage: _avatarUrl != null && _avatarUrl!.isNotEmpty ? NetworkImage(_avatarUrl!) : null,
                  child: _avatarUrl == null || _avatarUrl!.isEmpty ? Text(_displayName.isNotEmpty ? _displayName[0].toUpperCase() : 'M', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12)) : null,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _headerIconButton({required IconData icon, Color? bg, Color? color, required VoidCallback onTap, String? tooltip}) {
    return Tooltip(
      message: tooltip ?? '',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(width: 38, height: 38, decoration: BoxDecoration(color: bg ?? const Color(0xFFF1F3F5), borderRadius: BorderRadius.circular(12)), child: Icon(icon, size: 20, color: color ?? Colors.black87)),
      ),
    );
  }

  void _showLocationPicker(BuildContext context, String current) {
    final content = Column(mainAxisSize: MainAxisSize.min, children: [
      const SizedBox(height: 12),
      Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(2))),
      const SizedBox(height: 16),
      const Padding(padding: EdgeInsets.symmetric(horizontal: 20), child: Align(alignment: Alignment.centerLeft, child: Text('Select Location', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)))),
      const SizedBox(height: 8),
      Flexible(child: ConstrainedBox(constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.6), child: ListView.builder(shrinkWrap: true, itemCount: LocationHierarchy.selectableLocations.length, itemBuilder: (context, index) {
        final loc = LocationHierarchy.selectableLocations[index];
        final isSelected = current == loc;
        return ListTile(leading: Icon(Icons.place_rounded, color: isSelected ? AppTheme.primary : Colors.grey.shade400, size: 20), title: Text(loc, style: TextStyle(fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600, color: isSelected ? AppTheme.primary : Colors.black87)), trailing: isSelected ? const Icon(Icons.check_rounded, color: AppTheme.primary) : null, onTap: () { Navigator.pop(context); AppLocation.set(loc); });
      }))),
      const SizedBox(height: 12),
    ]);
    showDialog(context: context, builder: (ctx) => Dialog(backgroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)), child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 420), child: Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: content))));
  }
}
