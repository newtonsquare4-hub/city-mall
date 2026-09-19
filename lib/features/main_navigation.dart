import 'package:flutter/material.dart';
import 'home/home_screen.dart';
import 'discover/discover_screen.dart';
import 'create/create_screen.dart';
import 'map/map_screen.dart';
import 'profile/profile_screen.dart';
import '../core/app_theme.dart';
import '../core/responsive.dart';
import '../widgets/desktop_header.dart';
import '../widgets/desktop_sidebar.dart';

class MainNavigation extends StatefulWidget {
  const MainNavigation({super.key});

  @override
  State<MainNavigation> createState() => _MainNavigationState();
}

class _MainNavigationState extends State<MainNavigation> {
  int _selectedIndex = 0;

  final List<Widget> _screens = [
    const HomeScreen(),
    const DiscoverScreen(),
    const CreateScreen(),
    const MapScreen(),
    const ProfileScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    final isDesktop = Responsive.isDesktop(context);

    if (isDesktop) {
      return Scaffold(
        backgroundColor: const Color(0xFFF8F9FA),
        body: Column(
          children: [
            DesktopHeader(onNavigate: (i) => setState(() => _selectedIndex = i)),
            Expanded(
              child: Row(
                children: [
                  DesktopSidebar(selectedIndex: _selectedIndex, onNavigate: (i) => setState(() => _selectedIndex = i)),
                  Expanded(
                    child: Container(
                      color: const Color(0xFFF8F9FA),
                      child: IndexedStack(index: _selectedIndex, children: _screens),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      extendBody: true,
      body: IndexedStack(index: _selectedIndex, children: _screens),
      bottomNavigationBar: Container(
        padding: const EdgeInsets.only(top: 8),
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: Colors.grey.shade100, width: 0.5)),
        ),
        child: SafeArea(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _navItem(0, Icons.home_filled, Icons.home_outlined, 'Home'),
              _navItem(1, Icons.explore, Icons.explore_outlined, 'Discover'),
              GestureDetector(
                onTap: () => setState(() => _selectedIndex = 2),
                child: Container(
                  width: 52, height: 52,
                  decoration: BoxDecoration(
                    color: AppTheme.primary, shape: BoxShape.circle,
                    boxShadow: [BoxShadow(color: AppTheme.primary.withValues(alpha: 0.28), blurRadius: 12, offset: const Offset(0, 4))],
                  ),
                  child: const Icon(Icons.add_rounded, color: Colors.white, size: 28),
                ),
              ),
              _navItem(3, Icons.location_on, Icons.location_on_outlined, 'Map'),
              _navItem(4, Icons.person, Icons.person_outline, 'Profile'),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDesktopSidebar(BuildContext context) {
    return Container(
      width: 276,
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border(right: BorderSide(color: Colors.grey.shade200, width: 1)),
      ),
      child: Column(
        children: [
          const SizedBox(height: 20),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(color: AppTheme.primary, borderRadius: BorderRadius.circular(12)),
                  child: const Icon(Icons.shopping_bag_rounded, color: Colors.white, size: 20),
                ),
                const SizedBox(width: 12),
                const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Mova', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900, letterSpacing: -0.8, color: AppTheme.primary)),
                    Text('Shop • Connect • Support Local', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: Colors.grey, letterSpacing: 0.3)),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const Divider(height: 1, color: Color(0xFFF1F3F5)),
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Column(
              children: [
                _desktopNavItem(0, Icons.home_rounded, 'Home', 'Feed & updates'),
                _desktopNavItem(1, Icons.explore_rounded, 'Discover', 'Products & businesses'),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: SizedBox(
              width: double.infinity,
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: ElevatedButton.icon(
                  onPressed: () => setState(() => _selectedIndex = 2),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Create Post'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.primary,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Column(
              children: [
                _desktopNavItem(3, Icons.map_rounded, 'Map', 'Nearby businesses'),
                _desktopNavItem(4, Icons.person_rounded, 'Profile', 'Messages & account'),
              ],
            ),
          ),
          const Spacer(),
          const Divider(height: 1, color: Color(0xFFF1F3F5)),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: const Color(0xFFF8F9FA), borderRadius: BorderRadius.circular(14), border: Border.all(color: Colors.grey.shade100)),
              child: Row(
                children: [
                  Container(width: 36, height: 36, decoration: BoxDecoration(color: AppTheme.primary.withValues(alpha: 0.1), shape: BoxShape.circle), child: const Icon(Icons.storefront_rounded, size: 18, color: AppTheme.primary)),
                  const SizedBox(width: 10),
                  const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('Sell on Mova', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12)), Text('Reach local customers', style: TextStyle(fontSize: 11, color: Colors.grey))]) ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],
      ),
    );
  }

  Widget _desktopNavItem(int index, IconData icon, String label, String subtitle) {
    final isSelected = _selectedIndex == index;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: Material(
          color: isSelected ? AppTheme.primary.withValues(alpha: 0.08) : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            onTap: () => setState(() => _selectedIndex = index),
            borderRadius: BorderRadius.circular(12),
            hoverColor: Colors.grey.shade50,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(color: isSelected ? AppTheme.primary : const Color(0xFFF1F3F5), borderRadius: BorderRadius.circular(10)),
                    child: Icon(icon, size: 18, color: isSelected ? Colors.white : Colors.black87),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(label, style: TextStyle(fontSize: 14, fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600, color: isSelected ? AppTheme.primary : Colors.black87)),
                      Text(subtitle, style: TextStyle(fontSize: 11, color: isSelected ? AppTheme.primary.withValues(alpha: 0.68) : Colors.grey.shade500, fontWeight: FontWeight.w500)),
                    ]),
                  ),
                  if (isSelected) const Icon(Icons.chevron_right_rounded, size: 18, color: AppTheme.primary),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _navItem(int index, IconData activeIcon, IconData inactiveIcon, String label) {
    final isSelected = _selectedIndex == index;
    return GestureDetector(
      onTap: () => setState(() => _selectedIndex = index),
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        width: 60,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(isSelected ? activeIcon : inactiveIcon, color: isSelected ? AppTheme.primary : Colors.black87, size: 24),
          const SizedBox(height: 4),
          Text(label, style: TextStyle(fontSize: 11, fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600, color: isSelected ? AppTheme.primary : Colors.black87, letterSpacing: -0.2)),
        ]),
      ),
    );
  }
}
