import 'package:flutter/material.dart';
import '../core/app_theme.dart';
import '../features/home/search_screen.dart';
import '../features/home/ai_assistant_screen.dart';
import '../features/profile/saved_screen.dart';
import '../features/profile/notifications_screen.dart';

class DesktopSidebar extends StatelessWidget {
  final int selectedIndex;
  final ValueChanged<int> onNavigate;
  const DesktopSidebar({super.key, required this.selectedIndex, required this.onNavigate});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 276,
      decoration: BoxDecoration(color: Colors.white, border: Border(right: BorderSide(color: Colors.grey.shade200))),
      child: Column(children: [
        const SizedBox(height: 16),
        // Brand is now in header, keep compact Mova hint here
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(children: [
            Container(width: 36, height: 36, decoration: BoxDecoration(color: AppTheme.primary.withValues(alpha: 0.1), shape: BoxShape.circle), child: const Icon(Icons.storefront_rounded, size: 18, color: AppTheme.primary)),
            const SizedBox(width: 10),
            const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('Discover Local', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12)), Text('Mova • Tanzania', style: TextStyle(fontSize: 11, color: Colors.grey))])),
          ]),
        ),
        const SizedBox(height: 16),
        const Divider(height: 1, color: Color(0xFFF1F3F5)),
        const SizedBox(height: 12),
        // Primary navigation
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Column(children: [
            _navItem(context, 0, Icons.home_rounded, Icons.home_outlined, 'Home', 'Feed & updates'),
            _navItem(context, 1, Icons.explore_rounded, Icons.explore_outlined, 'Discover', 'Products & businesses'),
            _pushItem(context, Icons.search_rounded, 'Search', 'Find products & businesses', () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SearchScreen()))),
            _pushItem(context, Icons.auto_awesome_rounded, 'AI Shopping', 'Smart assistant', () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AiAssistantScreen()))),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: () => onNavigate(2),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Create Post'),
              style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primary, foregroundColor: Colors.white, elevation: 0, padding: const EdgeInsets.symmetric(vertical: 13), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)), textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Column(children: [
            _navItem(context, 3, Icons.map_rounded, Icons.map_outlined, 'Map', 'Nearby businesses'),
            _pushItem(context, Icons.bookmark_rounded, 'Saved', 'Wishlist & saved', () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SavedScreen()))),
            _pushItem(context, Icons.notifications_rounded, 'Notifications', 'Updates & alerts', () => Navigator.push(context, MaterialPageRoute(builder: (_) => const NotificationsScreen()))),
            _navItem(context, 4, Icons.person_rounded, Icons.person_outline_rounded, 'Profile', 'Messages & account'),
          ]),
        ),
        const Spacer(),
        const Divider(height: 1, color: Color(0xFFF1F3F5)),
        Padding(
          padding: const EdgeInsets.all(14),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: const Color(0xFFF8F9FA), borderRadius: BorderRadius.circular(14), border: Border.all(color: Colors.grey.shade100)),
            child: Row(children: [
              Container(width: 36, height: 36, decoration: BoxDecoration(color: AppTheme.primary.withValues(alpha: 0.1), shape: BoxShape.circle), child: const Icon(Icons.storefront_rounded, size: 18, color: AppTheme.primary)),
              const SizedBox(width: 10),
              const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('Sell on Mova', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12)), Text('Reach local customers', style: TextStyle(fontSize: 11, color: Colors.grey))])),
            ]),
          ),
        ),
        const SizedBox(height: 12),
      ]),
    );
  }

  Widget _navItem(BuildContext context, int index, IconData activeIcon, IconData inactiveIcon, String label, String subtitle) {
    final isSelected = selectedIndex == index;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: Material(
          color: isSelected ? AppTheme.primary.withValues(alpha: 0.08) : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            onTap: () => onNavigate(index),
            borderRadius: BorderRadius.circular(12),
            hoverColor: Colors.grey.shade50,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              child: Row(children: [
                Container(padding: const EdgeInsets.all(8), decoration: BoxDecoration(color: isSelected ? AppTheme.primary : const Color(0xFFF1F3F5), borderRadius: BorderRadius.circular(10)), child: Icon(isSelected ? activeIcon : inactiveIcon, size: 18, color: isSelected ? Colors.white : Colors.black87)),
                const SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(label, style: TextStyle(fontSize: 14, fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600, color: isSelected ? AppTheme.primary : Colors.black87)), Text(subtitle, style: TextStyle(fontSize: 11, color: isSelected ? AppTheme.primary.withValues(alpha: 0.68) : Colors.grey.shade500))])), 
                if (isSelected) const Icon(Icons.chevron_right_rounded, size: 18, color: AppTheme.primary),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  Widget _pushItem(BuildContext context, IconData icon, String label, String subtitle, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(12),
            hoverColor: Colors.grey.shade50,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              child: Row(children: [
                Container(padding: const EdgeInsets.all(8), decoration: BoxDecoration(color: const Color(0xFFF1F3F5), borderRadius: BorderRadius.circular(10)), child: Icon(icon, size: 18, color: Colors.black87)),
                const SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(label, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)), Text(subtitle, style: TextStyle(fontSize: 11, color: Colors.grey.shade500))])),
                Icon(Icons.open_in_new_rounded, size: 14, color: Colors.grey.shade400),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
