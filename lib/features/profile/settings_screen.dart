import 'package:flutter/material.dart';
import '../../core/app_theme.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.surface,
      appBar: AppBar(
        backgroundColor: Colors.white,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text('Settings', style: TextStyle(fontWeight: FontWeight.w900)),
      ),
      body: ListView(
        physics: const BouncingScrollPhysics(),
        children: [
          const SizedBox(height: 12),
          _group('Account Settings', [
            _tile(Icons.person_outline_rounded, 'Personal Information'),
            _tile(Icons.lock_outline_rounded, 'Password & Security'),
            _tile(Icons.notifications_none_rounded, 'Notifications'),
          ]),
          _group('Preferences', [
            _tile(Icons.language_rounded, 'Language'),
            _tile(Icons.dark_mode_outlined, 'Appearance'),
            _tile(Icons.location_on_outlined, 'Location Services'),
          ]),
          _group('Support', [
            _tile(Icons.help_outline_rounded, 'Help Center'),
            _tile(Icons.info_outline_rounded, 'About City Mall'),
          ]),
          const SizedBox(height: 40),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: TextButton(
              onPressed: () {},
              child: const Text('Delete Account', style: TextStyle(color: AppTheme.error, fontWeight: FontWeight.w700)),
            ),
          ),
          const Center(child: Text('Version 2.4.0', style: TextStyle(color: AppTheme.textMuted, fontSize: 12))),
          const SizedBox(height: 60),
        ],
      ),
    );
  }

  Widget _group(String title, List<Widget> items) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      color: Colors.white,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 12),
            child: Text(
              title,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppTheme.textMuted, letterSpacing: 1),
            ),
          ),
          ...items,
        ],
      ),
    );
  }

  Widget _tile(IconData icon, String title) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 4),
      leading: Icon(icon, color: AppTheme.textPrimary, size: 24),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
      trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 14, color: AppTheme.textMuted),
      onTap: () {},
    );
  }
}
