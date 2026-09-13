import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/app_theme.dart';
import 'settings_screen.dart';
import 'edit_profile_screen.dart';
import 'saved_screen.dart';
import 'my_products_screen.dart';
import '../messages/inbox_screen.dart';
import '../auth/welcome_screen.dart';
import '../../models/business.dart';
import 'my_businesses_screen.dart';
import 'package:geolocator/geolocator.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _supabase = Supabase.instance.client;
  int _postCount = 0;
  int _productCount = 0;
  int _unreadMessages = 0;
  bool _isLoadingStats = true;
  Business? _myBusiness;
  late final RealtimeChannel _accountChannel;
  String _currentCity = 'Detecting location...';

  @override
  void initState() {
    super.initState();
    _fetchAccountStats();
    _setupRealtime();
    _detectLocation();
  }

  Future<void> _detectLocation() async {
    try {
      final pos = await Geolocator.getCurrentPosition();
      final url = 'https://api.geoapify.com/v1/geocode/reverse?lat=${pos.latitude}&lon=${pos.longitude}&apiKey=ada6ca4d4bd94ab9b5995b3684ff1c41';
      final res = await http.get(Uri.parse(url));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        if (data['features'] != null && data['features'].isNotEmpty) {
          final city = data['features'][0]['properties']['city'] ?? data['features'][0]['properties']['name'] ?? 'Dar es Salaam';
          if (mounted) setState(() => _currentCity = city);
        }
      }
    } catch (e) {
      if (mounted) setState(() => _currentCity = 'Location offline');
    }
  }

  @override
  void dispose() {
    _supabase.removeChannel(_accountChannel);
    super.dispose();
  }

  void _setupRealtime() {
    _accountChannel = _supabase.channel('public:account_updates').onPostgresChanges(
      event: PostgresChangeEvent.all,
      schema: 'public',
      table: 'products',
      callback: (payload) {
        if (mounted) _fetchAccountStats();
      },
    )..subscribe();
  }

  Future<void> _fetchAccountStats() async {
    try {
      final user = _supabase.auth.currentUser;
      if (user == null) return;

      // 1. Fetch My Business
      final businessResponse = await _supabase
          .from('businesses')
          .select()
          .eq('user_id', user.id)
          .maybeSingle();
      
      if (businessResponse != null) {
        _myBusiness = Business.fromMap(businessResponse);
      }

      // 2. Fetch Counts
      final productsResponse = await _supabase
          .from('products')
          .select('id')
          .eq('user_id', user.id);
      
      _productCount = (productsResponse as List).length;
      _postCount = _productCount; 

      final unreadResponse = await _supabase
          .from('messages')
          .select('id')
          .neq('sender_id', user.id)
          .filter('read_at', 'is', null);
      
      _unreadMessages = (unreadResponse as List).length;

      if (mounted) {
        setState(() => _isLoadingStats = false);
      }
    } catch (e) {
      if (mounted) setState(() => _isLoadingStats = false);
      debugPrint('Error fetching account stats: $e');
    }
  }

  Future<void> _signOut() async {
    await _supabase.auth.signOut();
    if (mounted) {
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (context) => const WelcomeScreen()),
        (route) => false,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = _supabase.auth.currentUser;
    final fullName = user?.userMetadata?['full_name'] ?? 'City Mall User';

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        title: const Text('My Account', style: TextStyle(fontWeight: FontWeight.w900, color: Colors.black)),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings_outlined, color: Colors.black),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (context) => const SettingsScreen())),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _fetchAccountStats,
        color: AppTheme.primary,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
          child: Column(
            children: [
              // Profile Header
              Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(24, 20, 24, 32),
                child: Column(
                  children: [
                    Stack(
                      children: [
                        Container(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: AppTheme.primary.withValues(alpha: 0.1), width: 4),
                          ),
                          child: CircleAvatar(
                            radius: 50,
                            backgroundColor: Colors.grey.shade100,
                            backgroundImage: _myBusiness?.logoUrl != null ? NetworkImage(_myBusiness!.logoUrl) : null,
                            child: _myBusiness?.logoUrl == null 
                                ? Text(fullName.substring(0, 1).toUpperCase(), style: const TextStyle(fontSize: 32, fontWeight: FontWeight.bold))
                                : null,
                          ),
                        ),
                        Positioned(
                          bottom: 0,
                          right: 0,
                          child: Container(
                            padding: const EdgeInsets.all(4),
                            decoration: const BoxDecoration(color: AppTheme.primary, shape: BoxShape.circle),
                            child: const Icon(Icons.edit, color: Colors.white, size: 16),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Text(
                      _myBusiness?.name ?? fullName,
                      style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, letterSpacing: -0.5),
                    ),
                    if (_myBusiness?.handle != null)
                      Text(
                        '@${_myBusiness!.handle}',
                        style: const TextStyle(color: Colors.grey, fontSize: 14, fontWeight: FontWeight.w600),
                      ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.location_on, size: 14, color: AppTheme.primary),
                        const SizedBox(width: 4),
                        Text(
                          _currentCity,
                          style: const TextStyle(color: Colors.grey, fontSize: 13, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    
                    // Stats Row
                    Container(
                      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 24),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8F9FA),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          _buildStat(_isLoadingStats ? '...' : _postCount.toString(), 'Posts'),
                          _buildDivider(),
                          _buildStat(_isLoadingStats ? '...' : _productCount.toString(), 'Products'),
                          _buildDivider(),
                          _buildStat(_isLoadingStats ? '...' : (_myBusiness?.followers ?? 0).toString(), 'Followers'),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              
              // Action Grid
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Row(
                  children: [
                    Expanded(
                      child: _dashboardAction(
                        Icons.chat_bubble_outline_rounded,
                        'Messages',
                        badge: _unreadMessages > 0 ? _unreadMessages.toString() : null,
                        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => const InboxScreen())),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: _dashboardAction(
                        Icons.edit_note_rounded,
                        'Edit Profile',
                        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => const EditProfileScreen())),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 32),
              
              // Menu Groups
              _buildMenuGroup(context, 'Business Management', [
                _menuItem(Icons.shopping_bag_outlined, 'My Products', () => Navigator.push(context, MaterialPageRoute(builder: (context) => MyProductsScreen()))),
                _menuItem(Icons.storefront_rounded, 'My Businesses', () => Navigator.push(context, MaterialPageRoute(builder: (context) => MyBusinessesScreen()))),
                _menuItem(Icons.analytics_outlined, 'Business Insights', () {}),
              ]),
              
              _buildMenuGroup(context, 'Personal', [
                _menuItem(Icons.bookmark_outline_rounded, 'Saved Items', () => Navigator.push(context, MaterialPageRoute(builder: (context) => const SavedScreen()))),
                _menuItem(Icons.notifications_none_rounded, 'Notifications', () {}),
              ]),
              
              _buildMenuGroup(context, 'Support', [
                _menuItem(Icons.help_outline_rounded, 'Help Center', () {}),
                _menuItem(Icons.logout_rounded, 'Logout', _signOut, color: AppTheme.primary),
              ]),
              
              const SizedBox(height: 120),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStat(String value, String label) {
    return Column(
      children: [
        Text(value, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
        Text(label, style: const TextStyle(color: Colors.grey, fontSize: 11, fontWeight: FontWeight.w700)),
      ],
    );
  }

  Widget _buildDivider() {
    return Container(height: 24, width: 1, color: Colors.grey.shade300);
  }

  Widget _dashboardAction(IconData icon, String label, {String? badge, required VoidCallback onTap}) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          border: Border.all(color: Colors.grey.shade200),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          children: [
            Stack(
              children: [
                Icon(icon, color: AppTheme.primary, size: 28),
                if (badge != null)
                  Positioned(
                    right: 0,
                    top: 0,
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: const BoxDecoration(color: AppTheme.primary, shape: BoxShape.circle),
                      child: Text(badge, style: const TextStyle(color: Colors.white, fontSize: 8, fontWeight: FontWeight.bold)),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(label, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
          ],
        ),
      ),
    );
  }

  Widget _buildMenuGroup(BuildContext context, String title, List<Widget> items) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
          child: Text(
            title.toUpperCase(),
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: Colors.grey.shade400, letterSpacing: 1.2),
          ),
        ),
        ...items,
      ],
    );
  }

  Widget _menuItem(IconData icon, String title, VoidCallback onTap, {Color? color}) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 24),
      leading: Icon(icon, color: color ?? Colors.black87, size: 22),
      title: Text(title, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: color ?? Colors.black87)),
      trailing: const Icon(Icons.chevron_right, size: 18, color: Colors.grey),
      onTap: onTap,
    );
  }
}
