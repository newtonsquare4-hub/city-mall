import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/app_theme.dart';
import '../../models/business.dart';
import 'edit_business_screen.dart';
import 'register_business_screen.dart';

class MyBusinessesScreen extends StatefulWidget {
  const MyBusinessesScreen({super.key});

  @override
  State<MyBusinessesScreen> createState() => _MyBusinessesScreenState();
}

class _MyBusinessesScreenState extends State<MyBusinessesScreen> {
  final _supabase = Supabase.instance.client;
  List<Business> _businesses = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _fetchMyBusinesses();
  }

  Future<void> _fetchMyBusinesses() async {
    try {
      final user = _supabase.auth.currentUser;
      if (user == null) {
        if (mounted) setState(() => _isLoading = false);
        return;
      }

      final response = await _supabase
          .from('businesses')
          .select()
          .eq('user_id', user.id);

      if (mounted) {
        setState(() {
          _businesses = (response as List).map((b) => Business.fromMap(b)).toList();
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
      debugPrint('Error fetching my businesses: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        title: const Text('My Businesses', style: TextStyle(fontWeight: FontWeight.w900)),
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.add_circle_outline_rounded, color: AppTheme.primary),
            onPressed: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const RegisterBusinessScreen()),
              );
              _fetchMyBusinesses();
            },
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _businesses.isEmpty
              ? _buildEmptyState()
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: _businesses.length,
                  itemBuilder: (context, index) {
                    final business = _businesses[index];
                    return ListTile(
                      leading: CircleAvatar(
                        backgroundColor: Colors.grey.shade100,
                        backgroundImage: business.logoUrl.isNotEmpty ? NetworkImage(business.logoUrl) : null,
                        onBackgroundImageError: business.logoUrl.isNotEmpty ? (_, __) {} : null,
                        child: business.logoUrl.isEmpty ? Text(business.name.isNotEmpty ? business.name[0].toUpperCase() : '?') : null,
                      ),
                      title: Text(business.name, style: const TextStyle(fontWeight: FontWeight.bold)),
                      subtitle: Text(business.category.isNotEmpty ? business.category : 'General'),
                      trailing: const Icon(Icons.edit_outlined),
                      onTap: () async {
                        await Navigator.push(
                          context,
                          MaterialPageRoute(builder: (context) => EditBusinessScreen(business: business))
                        );
                        _fetchMyBusinesses();
                      },
                    );
                  },
                ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.storefront_rounded, size: 80, color: Colors.grey.shade200),
          const SizedBox(height: 24),
          const Text('No businesses yet', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
          const SizedBox(height: 8),
          const Text('Register your shop to start selling on Mova.', style: TextStyle(color: Colors.grey)),
          const SizedBox(height: 32),
          ElevatedButton(
            onPressed: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const RegisterBusinessScreen()),
              );
              _fetchMyBusinesses();
            },
            child: const Text('Register Business'),
          ),
        ],
      ),
    );
  }
}
