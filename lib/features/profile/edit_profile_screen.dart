import 'dart:io';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:image_picker/image_picker.dart';
import '../../core/app_theme.dart';

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final _supabase = Supabase.instance.client;
  final _picker = ImagePicker();
  final _formKey = GlobalKey<FormState>();

  final _nameController = TextEditingController();
  final _handleController = TextEditingController();
  final _bioController = TextEditingController();

  File? _avatarFile;
  String? _avatarUrl;
  bool _isLoading = true;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _handleController.dispose();
    _bioController.dispose();
    super.dispose();
  }

  Future<void> _loadProfile() async {
    try {
      final user = _supabase.auth.currentUser;
      if (user == null) {
        if (mounted) setState(() => _isLoading = false);
        return;
      }

      final meta = user.userMetadata ?? {};
      String name = meta['full_name']?.toString() ?? '';
      String handle = meta['handle']?.toString() ?? '';
      String bio = meta['bio']?.toString() ?? '';
      String? avatar = meta['avatar_url']?.toString();

      // Try profiles table if it exists - gracefully fallback if not
      try {
        final profile = await _supabase
            .from('profiles')
            .select()
            .eq('id', user.id)
            .maybeSingle();
        if (profile != null) {
          name = profile['full_name']?.toString() ?? name;
          handle = profile['handle']?.toString() ?? handle;
          bio = profile['bio']?.toString() ?? bio;
          avatar = profile['avatar_url']?.toString() ?? avatar;
        }
      } catch (_) {
        // profiles table may not exist yet - use auth metadata
      }

      if (mounted) {
        setState(() {
          _nameController.text = name;
          // store handle without @ for editing, add @ on display
          _handleController.text = handle.replaceAll('@', '');
          _bioController.text = bio;
          _avatarUrl = avatar;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _pickAvatar() async {
    try {
      final XFile? picked = await _picker.pickImage(source: ImageSource.gallery, imageQuality: 80, maxWidth: 800);
      if (picked != null) {
        setState(() => _avatarFile = File(picked.path));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not pick image: $e')));
      }
    }
  }

  Future<void> _saveProfile() async {
    if (!_formKey.currentState!.validate()) return;
    final user = _supabase.auth.currentUser;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Not authenticated')));
      return;
    }

    setState(() => _isSaving = true);
    try {
      String? avatarUrl = _avatarUrl;

      // Upload avatar if changed
      if (_avatarFile != null) {
        try {
          final path = 'avatars/${user.id}.jpg';
          await _supabase.storage.from('avatars').upload(path, _avatarFile!, fileOptions: const FileOptions(upsert: true));
          avatarUrl = _supabase.storage.from('avatars').getPublicUrl(path);
        } catch (e) {
          // Bucket may not exist - log and continue with metadata only
          debugPrint('Avatar upload failed (bucket missing?): $e');
          // Try media bucket as fallback
          try {
            final path = 'avatars/${user.id}.jpg';
            await _supabase.storage.from('media').upload(path, _avatarFile!, fileOptions: const FileOptions(upsert: true));
            avatarUrl = _supabase.storage.from('media').getPublicUrl(path);
          } catch (_) {}
        }
      }

      final cleanHandle = _handleController.text.trim().replaceAll('@', '').toLowerCase();
      final fullName = _nameController.text.trim();
      final bio = _bioController.text.trim();

      // Update auth metadata (always works)
      await _supabase.auth.updateUser(UserAttributes(data: {
        'full_name': fullName,
        'handle': cleanHandle,
        'bio': bio,
        if (avatarUrl != null) 'avatar_url': avatarUrl,
      }));

      // Try profiles table if exists
      try {
        await _supabase.from('profiles').upsert({
          'id': user.id,
          'full_name': fullName,
          'handle': cleanHandle.isEmpty ? null : cleanHandle,
          'bio': bio.isEmpty ? null : bio,
          'avatar_url': avatarUrl,
          'updated_at': DateTime.now().toIso8601String(),
        });
      } catch (_) {}

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Profile updated'), backgroundColor: Colors.green));
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed to save: $e'), backgroundColor: AppTheme.error));
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _changePassword() async {
    final email = _supabase.auth.currentUser?.email;
    if (email == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No email found for this account')));
      return;
    }
    try {
      await _supabase.auth.resetPasswordForEmail(email);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Password reset email sent to $email')));
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBar(backgroundColor: Colors.white, leading: IconButton(icon: const Icon(Icons.arrow_back_ios_new_rounded), onPressed: () => Navigator.pop(context)), title: const Text('Edit Profile', style: TextStyle(fontWeight: FontWeight.w900))),
        body: const Center(child: CircularProgressIndicator(color: AppTheme.primary)),
      );
    }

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
            onPressed: _isSaving ? null : _saveProfile,
            child: _isSaving
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.primary))
                : const Text('Save', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: AppTheme.primary)),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Form(
          key: _formKey,
          child: Column(
            children: [
              GestureDetector(
                onTap: _pickAvatar,
                child: Stack(
                  children: [
                    CircleAvatar(
                      radius: 60,
                      backgroundColor: const Color(0xFFF1F5F9),
                      backgroundImage: _avatarFile != null
                          ? FileImage(_avatarFile!)
                          : (_avatarUrl != null && _avatarUrl!.isNotEmpty ? NetworkImage(_avatarUrl!) : null) as ImageProvider?,
                      child: (_avatarFile == null && (_avatarUrl == null || _avatarUrl!.isEmpty))
                          ? const Icon(Icons.person, size: 40, color: Colors.grey)
                          : null,
                    ),
                    Positioned(
                      bottom: 0,
                      right: 0,
                      child: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: const BoxDecoration(color: AppTheme.primary, shape: BoxShape.circle),
                        child: const Icon(Icons.camera_alt_rounded, color: Colors.white, size: 20),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              TextButton(onPressed: _pickAvatar, child: const Text('Change photo', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.w700))),
              const SizedBox(height: 24),
              _label('Full Name'),
              TextFormField(
                controller: _nameController,
                decoration: const InputDecoration(hintText: 'John Doe'),
                validator: (v) => v == null || v.trim().isEmpty ? 'Name required' : null,
                textCapitalization: TextCapitalization.words,
              ),
              const SizedBox(height: 24),
              _label('User Handle'),
              TextFormField(
                controller: _handleController,
                decoration: const InputDecoration(hintText: 'johndoe', prefixText: '@ '),
                validator: (v) {
                  if (v == null || v.trim().isEmpty) return null;
                  if (!RegExp(r'^[a-zA-Z0-9_]{3,20}$').hasMatch(v.trim())) return '3-20 chars, letters/numbers/_';
                  return null;
                },
              ),
              const SizedBox(height: 24),
              _label('Bio'),
              TextFormField(
                controller: _bioController,
                maxLines: 4,
                maxLength: 160,
                decoration: const InputDecoration(hintText: 'Passionate shopper and tech enthusiast...'),
              ),
              const SizedBox(height: 24),
              OutlinedButton(
                onPressed: _changePassword,
                style: OutlinedButton.styleFrom(minimumSize: const Size(double.infinity, 48)),
                child: const Text('Change Password (send reset email)'),
              ),
            ],
          ),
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
