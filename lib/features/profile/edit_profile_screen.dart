import 'package:flutter/material.dart';
import '../../core/app_theme.dart';

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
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
        title: const Text('Edit Profile', style: TextStyle(fontWeight: FontWeight.w900)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Save', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: AppTheme.accent)),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          children: [
            Stack(
              children: [
                const CircleAvatar(
                  radius: 60,
                  backgroundColor: Color(0xFFF1F5F9),
                  child: Icon(Icons.person, size: 40, color: Colors.grey),
                ),
                Positioned(
                  bottom: 0,
                  right: 0,
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: const BoxDecoration(color: AppTheme.accent, shape: BoxShape.circle),
                    child: const Icon(Icons.camera_alt_rounded, color: Colors.white, size: 20),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 48),
            _label('Full Name'),
            const TextField(decoration: InputDecoration(hintText: 'John Doe')),
            const SizedBox(height: 24),
            _label('User Handle'),
            const TextField(decoration: InputDecoration(hintText: '@johndoe')),
            const SizedBox(height: 24),
            _label('Bio'),
            const TextField(
              maxLines: 4,
              decoration: InputDecoration(hintText: 'Passionate shopper and tech enthusiast...'),
            ),
            const SizedBox(height: 40),
            OutlinedButton(
              onPressed: () {},
              child: const Text('Change Password'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _label(String text) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 8, left: 4),
        child: Text(
          text,
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: AppTheme.textSecondary),
        ),
      ),
    );
  }
}
