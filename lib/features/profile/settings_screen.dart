import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/app_theme.dart';
import 'edit_profile_screen.dart';
import 'help_center_screen.dart';
import '../auth/welcome_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  void _comingSoon(BuildContext context, String feature) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$feature coming soon')));
  }

  Future<void> _signOut(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Sign out?', style: TextStyle(fontWeight: FontWeight.w900)),
        content: const Text('Are you sure you want to sign out?'),
        actions: [
          TextButton(onPressed: ()=> Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(onPressed: ()=> Navigator.pop(ctx, true), style: ElevatedButton.styleFrom(backgroundColor: AppTheme.error, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))), child: const Text('Sign Out')),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await Supabase.instance.client.auth.signOut();
    } catch (e) {
      debugPrint('signOut error: $e');
    }
    if (!context.mounted) return;
    Navigator.pushAndRemoveUntil(context, MaterialPageRoute(builder: (_)=> const WelcomeScreen()), (r)=> false);
  }

  Future<void> _confirmDelete(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Account?'),
        content: const Text('This will permanently delete your account and data. This action cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Delete', style: TextStyle(color: AppTheme.error))),
        ],
      ),
    );
    if (confirmed != true) return;
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Account deletion requires support. Contact help@mova.co.tz')));
  }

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
            _tile(context, Icons.person_outline_rounded, 'Personal Information', () {
              Navigator.push(context, MaterialPageRoute(builder: (context) => const EditProfileScreen()));
            }),
            _tile(context, Icons.lock_outline_rounded, 'Password & Security', () async {
              final email = Supabase.instance.client.auth.currentUser?.email;
              if (email == null) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No email found')));
                return;
              }
              try {
                await Supabase.instance.client.auth.resetPasswordForEmail(email);
                if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Reset email sent to $email')));
              } catch (e) {
                if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
              }
            }),
            _tile(context, Icons.notifications_none_rounded, 'Notifications', () => _comingSoon(context, 'Notifications')),
          ]),
          _group('Preferences', [
            _tile(context, Icons.language_rounded, 'Language', () => _comingSoon(context, 'Language')),
            _tile(context, Icons.dark_mode_outlined, 'Appearance', () => _comingSoon(context, 'Appearance')),
            _tile(context, Icons.location_on_outlined, 'Location Services', () => _comingSoon(context, 'Location Services')),
          ]),
          _group('Support', [
            _tile(context, Icons.help_outline_rounded, 'Help Center', () => Navigator.push(context, MaterialPageRoute(builder: (_)=> const HelpCenterScreen()))),
            _tile(context, Icons.info_outline_rounded, 'About mova', () => _comingSoon(context, 'About mova v2.4.0')),
          ]),
          _group('Session', [
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 4),
              leading: Container(padding: const EdgeInsets.all(8), decoration: BoxDecoration(color: AppTheme.error.withValues(alpha: 0.1), shape: BoxShape.circle), child: const Icon(Icons.logout_rounded, color: AppTheme.error, size: 20)),
              title: const Text('Sign Out', style: TextStyle(fontWeight: FontWeight.w800, color: AppTheme.error)),
              subtitle: const Text('Sign out of your Mova account', style: TextStyle(fontSize: 12, color: Colors.grey)),
              trailing: const Icon(Icons.chevron_right_rounded, color: AppTheme.error),
              onTap: ()=> _signOut(context),
            ),
          ]),
          const SizedBox(height: 20),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: TextButton(
              onPressed: () => _confirmDelete(context),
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

  Widget _tile(BuildContext context, IconData icon, String title, VoidCallback onTap) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 4),
      leading: Icon(icon, color: AppTheme.textPrimary, size: 24),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
      trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 14, color: AppTheme.textMuted),
      onTap: onTap,
    );
  }
}
