import 'package:flutter/material.dart';
import '../../core/app_theme.dart';

class ActivityScreen extends StatelessWidget {
  const ActivityScreen({super.key});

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
        title: const Text('Activity', style: TextStyle(fontWeight: FontWeight.w900)),
      ),
      body: ListView.separated(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.symmetric(vertical: 16),
        itemCount: 15,
        separatorBuilder: (context, index) => const Divider(height: 1, indent: 80, color: Color(0xFFF1F5F9)),
        itemBuilder: (context, index) {
          return ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
            leading: Container(
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: index < 3 ? AppTheme.accent : Colors.transparent, width: 2),
              ),
              child: const CircleAvatar(
                radius: 24,
                backgroundImage: NetworkImage('https://images.unsplash.com/photo-1535713875002-d1d0cf377fde?w=200'),
              ),
            ),
            title: RichText(
              text: TextSpan(
                style: const TextStyle(color: AppTheme.textPrimary, fontSize: 14, height: 1.4),
                children: [
                  const TextSpan(text: 'Urban Trends ', style: TextStyle(fontWeight: FontWeight.w900)),
                  TextSpan(text: index % 2 == 0 ? 'posted a new product in ' : 'liked your comment on '),
                  const TextSpan(text: 'Shoes', style: TextStyle(fontWeight: FontWeight.w700, color: AppTheme.accent)),
                ],
              ),
            ),
            subtitle: const Text('2 hours ago', style: TextStyle(color: AppTheme.textMuted, fontSize: 12, fontWeight: FontWeight.w600)),
            trailing: index % 3 == 0 ? Container(
              width: 48,
              height: 48,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                color: Colors.grey.shade50,
              ),
              child: Image.network(
                'https://images.unsplash.com/photo-1542291026-7eec264c27ff?w=100',
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) => const Icon(Icons.image_outlined, color: Colors.grey, size: 20),
              ),
            ) : null,
          );
        },
      ),
    );
  }
}
