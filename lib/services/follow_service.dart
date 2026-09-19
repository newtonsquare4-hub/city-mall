import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class FollowService {
  final _supabase = Supabase.instance.client;

  Future<bool> isFollowing(String targetUserId) async {
    final me = _supabase.auth.currentUser?.id;
    if (me == null || targetUserId.isEmpty || me == targetUserId) return false;
    try {
      final res = await _supabase.from('follows').select('id').match({'follower_id': me, 'following_id': targetUserId}).maybeSingle();
      return res != null;
    } catch (e) {
      debugPrint('isFollowing error: $e');
      return false;
    }
  }

  Future<bool> toggleFollow(String targetUserId) async {
    final me = _supabase.auth.currentUser?.id;
    if (me == null) throw Exception('Not authenticated');
    if (targetUserId.isEmpty) throw Exception('Invalid user');
    if (me == targetUserId) throw Exception('Cannot follow yourself');
    final following = await isFollowing(targetUserId);
    if (following) {
      await _supabase.from('follows').delete().match({'follower_id': me, 'following_id': targetUserId});
      return false;
    } else {
      await _supabase.from('follows').insert({'follower_id': me, 'following_id': targetUserId});
      return true;
    }
  }

  Future<int> followersCount(String userId) async {
    try {
      final res = await _supabase.from('follows').select('id').eq('following_id', userId);
      return (res as List).length;
    } catch (e) {
      debugPrint('followersCount error: $e');
      return 0;
    }
  }

  Future<int> followingCount(String userId) async {
    try {
      final res = await _supabase.from('follows').select('id').eq('follower_id', userId);
      return (res as List).length;
    } catch (e) {
      debugPrint('followingCount error: $e');
      return 0;
    }
  }

  Future<List<String>> followerIds(String userId) async {
    try {
      final res = await _supabase.from('follows').select('follower_id').eq('following_id', userId);
      return (res as List).map((e) => e['follower_id'].toString()).toList();
    } catch (_) { return []; }
  }

  Future<List<String>> followingIds(String userId) async {
    try {
      final res = await _supabase.from('follows').select('following_id').eq('follower_id', userId);
      return (res as List).map((e) => e['following_id'].toString()).toList();
    } catch (_) { return []; }
  }

  Stream<int> watchFollowersCount(String userId) {
    try {
      return _supabase.from('follows').stream(primaryKey: ['id']).eq('following_id', userId).map((rows) => rows.length);
    } catch (e) {
      return Stream.value(0);
    }
  }

  Stream<int> watchFollowingCount(String userId) {
    try {
      return _supabase.from('follows').stream(primaryKey: ['id']).eq('follower_id', userId).map((rows) => rows.length);
    } catch (e) {
      return Stream.value(0);
    }
  }

  Stream<bool> watchIsFollowing(String targetUserId) {
    final me = _supabase.auth.currentUser?.id;
    if (me == null) return Stream.value(false);
    try {
      return _supabase.from('follows').stream(primaryKey: ['id']).eq('follower_id', me).eq('following_id', targetUserId).map((rows) => rows.isNotEmpty);
    } catch (_) {
      return Stream.value(false);
    }
  }
}
