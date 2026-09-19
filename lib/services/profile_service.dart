import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class Profile {
  final String id;
  final String? username;
  final String? displayName;
  final String? bio;
  final String? avatarUrl;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  Profile({
    required this.id,
    this.username,
    this.displayName,
    this.bio,
    this.avatarUrl,
    this.createdAt,
    this.updatedAt,
  });

  factory Profile.fromMap(Map<String, dynamic> m) => Profile(
        id: m['id'].toString(),
        username: m['username']?.toString(),
        displayName: m['display_name']?.toString() ?? m['full_name']?.toString(),
        bio: m['bio']?.toString(),
        avatarUrl: m['avatar_url']?.toString(),
        createdAt: m['created_at'] != null ? DateTime.tryParse(m['created_at'].toString()) : null,
        updatedAt: m['updated_at'] != null ? DateTime.tryParse(m['updated_at'].toString()) : null,
      );
}

class ProfileService {
  final _supabase = Supabase.instance.client;

  Future<Profile?> fetchProfile(String userId) async {
    try {
      final res = await _supabase.from('profiles').select().eq('id', userId).maybeSingle();
      if (res != null) return Profile.fromMap(res);
      return null;
    } catch (e) {
      debugPrint('fetchProfile error: $e');
      return null;
    }
  }

  Future<Profile> fetchOrCreateMyProfile() async {
    final user = _supabase.auth.currentUser;
    if (user == null) throw Exception('Not authenticated');
    final existing = await fetchProfile(user.id);
    if (existing != null) return existing;
    // Create via upsert fallback (trigger should have created, but create if missing)
    try {
      final meta = user.userMetadata ?? {};
      final display = meta['full_name']?.toString() ?? user.email?.split('@').first ?? 'Mova User';
      final handle = (meta['handle']?.toString() ?? '').replaceAll('@', '').toLowerCase();
      await _supabase.from('profiles').upsert({
        'id': user.id,
        'display_name': display,
        if (handle.isNotEmpty) 'username': handle,
      });
      final created = await fetchProfile(user.id);
      if (created != null) return created;
    } catch (e) {
      debugPrint('fetchOrCreate error: $e');
    }
    // Fallback to auth metadata
    final meta = user.userMetadata ?? {};
    return Profile(
      id: user.id,
      displayName: meta['full_name']?.toString() ?? 'Mova User',
      username: meta['handle']?.toString(),
      bio: meta['bio']?.toString(),
      avatarUrl: meta['avatar_url']?.toString(),
    );
  }

  Future<String?> uploadAvatar(XFile file) async {
    final user = _supabase.auth.currentUser;
    if (user == null) throw Exception('Not authenticated');
    final bytes = await file.readAsBytes();
    final ext = file.name.split('.').last.toLowerCase();
    final mime = ext == 'png' ? 'image/png' : 'image/jpeg';
    final path = '${user.id}/avatar-${DateTime.now().millisecondsSinceEpoch}.$ext';
    try {
      await _supabase.storage.from('avatars').uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(contentType: mime, upsert: true),
          );
      final url = _supabase.storage.from('avatars').getPublicUrl(path);
      // Cache-bust
      return '$url?t=${DateTime.now().millisecondsSinceEpoch}';
    } catch (e) {
      // Fallback to media bucket
      try {
        await _supabase.storage.from('media').uploadBinary(
              'avatars/$path',
              bytes,
              fileOptions: FileOptions(contentType: mime, upsert: true),
            );
        final url = _supabase.storage.from('media').getPublicUrl('avatars/$path');
        return '$url?t=${DateTime.now().millisecondsSinceEpoch}';
      } catch (e2) {
        debugPrint('avatar upload failed: $e / $e2');
        rethrow;
      }
    }
  }

  Future<void> updateProfile({
    String? displayName,
    String? username,
    String? bio,
    String? avatarUrl,
  }) async {
    final user = _supabase.auth.currentUser;
    if (user == null) throw Exception('Not authenticated');
    final payload = <String, dynamic>{
      'id': user.id,
      if (displayName != null) 'display_name': displayName.trim().isEmpty ? null : displayName.trim(),
      if (username != null) 'username': username.trim().replaceAll('@','').toLowerCase().isEmpty ? null : username.trim().replaceAll('@','').toLowerCase(),
      if (bio != null) 'bio': bio.trim().isEmpty ? null : bio.trim(),
      if (avatarUrl != null) 'avatar_url': avatarUrl,
      'updated_at': DateTime.now().toIso8601String(),
    };
    // For legacy full_name column support
    if (displayName != null) payload['full_name'] = payload['display_name'];
    if (username != null) payload['handle'] = payload['username'];

    await _supabase.from('profiles').upsert(payload, onConflict: 'id');

    // Also sync to auth metadata for everywhere that still reads it
    final meta = <String, dynamic>{};
    if (displayName != null) meta['full_name'] = displayName.trim();
    if (username != null) meta['handle'] = username.trim().replaceAll('@','').toLowerCase();
    if (bio != null) meta['bio'] = bio.trim();
    if (avatarUrl != null) meta['avatar_url'] = avatarUrl;
    if (meta.isNotEmpty) {
      try {
        await _supabase.auth.updateUser(UserAttributes(data: meta));
      } catch (_) {}
    }
  }

  Stream<Profile?> watchMyProfile() {
    final user = _supabase.auth.currentUser;
    if (user == null) return Stream.value(null);
    return _supabase.from('profiles').stream(primaryKey: ['id']).eq('id', user.id).map((rows) {
      if (rows.isEmpty) return null;
      return Profile.fromMap(rows.first);
    });
  }
}
