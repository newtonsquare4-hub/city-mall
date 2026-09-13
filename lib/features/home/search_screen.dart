import 'package:flutter/material.dart';
import '../../core/app_theme.dart';

class SearchScreen extends StatelessWidget {
  const SearchScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded),
          onPressed: () => Navigator.pop(context),
        ),
        title: TextField(
          autofocus: true,
          decoration: InputDecoration(
            hintText: 'Search products, businesses...',
            hintStyle: const TextStyle(color: AppTheme.textMuted),
            fillColor: AppTheme.surface,
            filled: true,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide.none,
            ),
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Recent Searches', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
              Text('Clear All', style: TextStyle(color: AppTheme.accent, fontWeight: FontWeight.w700, fontSize: 13)),
            ],
          ),
          const SizedBox(height: 16),
          _recentSearch('Classic Leather Boots'),
          _recentSearch('Smartphones in Mbezi'),
          _recentSearch('Local furniture makers'),
          
          const SizedBox(height: 40),
          const Text('Recommended for You', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
          const SizedBox(height: 16),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              _searchChip('Fashion'),
              _searchChip('Shoes'),
              _searchChip('Tech'),
              _searchChip('Home Decor'),
              _searchChip('Art'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _recentSearch(String text) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.history_rounded, color: AppTheme.textMuted),
      title: Text(text, style: const TextStyle(fontWeight: FontWeight.w600)),
      trailing: const Icon(Icons.close_rounded, size: 18, color: AppTheme.textMuted),
      onTap: () {},
    );
  }

  Widget _searchChip(String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(100),
        border: Border.all(color: const Color(0xFFF1F5F9)),
      ),
      child: Text(label, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
    );
  }
}
