import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/post.dart';
import '../models/comment.dart';

class SocialInteractionService {
  final _supabase = Supabase.instance.client;

  // LIKES
  Future<bool> toggleLike(String productId) async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) return false;

    try {
      final existing = await _supabase
          .from('product_likes')
          .select()
          .match({'product_id': productId, 'user_id': userId})
          .maybeSingle();

      if (existing != null) {
        await _supabase
            .from('product_likes')
            .delete()
            .match({'product_id': productId, 'user_id': userId});
        return false; // Now unliked
      } else {
        await _supabase
            .from('product_likes')
            .insert({
          'product_id': productId,
          'user_id': userId,
        });
        return true; // Now liked
      }
    } catch (e) {
      debugPrint('SocialInteractionService.toggleLike error: $e');
      rethrow;
    }
  }

  Future<bool> isLiked(String productId) async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) return false;
    
    try {
      final res = await _supabase
          .from('product_likes')
          .select()
          .match({'product_id': productId, 'user_id': userId})
          .maybeSingle();
      return res != null;
    } catch (e) {
      debugPrint('SocialInteractionService.isLiked error: $e');
      return false;
    }
  }

  Future<int> getLikeCount(String productId) async {
    try {
      final response = await _supabase
          .from('product_likes')
          .select('id')
          .eq('product_id', productId);
      
      return (response as List).length;
    } catch (e) {
      debugPrint('SocialInteractionService.getLikeCount error: $e');
      return 0;
    }
  }

  Stream<int> getLikesCountStream(String productId) {
    try {
      return _supabase
          .from('product_likes')
          .stream(primaryKey: ['id'])
          .eq('product_id', productId)
          .map((event) => event.length);
    } catch (e) {
      debugPrint('SocialInteractionService.getLikesCountStream error: $e');
      return Stream.value(0);
    }
  }

  // SAVES
  Future<bool> toggleSave(String productId) async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) return false;

    try {
      final existing = await _supabase
          .from('saved_products')
          .select()
          .match({'product_id': productId, 'user_id': userId})
          .maybeSingle();

      if (existing != null) {
        await _supabase
            .from('saved_products')
            .delete()
            .match({'product_id': productId, 'user_id': userId});
        return false;
      } else {
        await _supabase
            .from('saved_products')
            .insert({'product_id': productId, 'user_id': userId});
        return true;
      }
    } catch (e) {
      debugPrint('SocialInteractionService.toggleSave error: $e');
      rethrow;
    }
  }

  Future<bool> isSaved(String productId) async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) return false;
    
    try {
      final res = await _supabase
          .from('saved_products')
          .select()
          .match({'product_id': productId, 'user_id': userId})
          .maybeSingle();
      return res != null;
    } catch (e) {
      debugPrint('SocialInteractionService.isSaved error: $e');
      return false;
    }
  }

  // COMMENTS
  Future<void> addComment(String productId, String content) async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) throw Exception('Login required');
    if (content.trim().isEmpty) return;

    try {
      await _supabase.from('product_comments').insert({
        'product_id': productId,
        'user_id': userId,
        'content': content.trim(),
      });
    } catch (e) {
      debugPrint('SocialInteractionService.addComment error: $e');
      rethrow;
    }
  }

  Future<void> deleteComment(String commentId) async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) return;

    try {
      await _supabase
          .from('product_comments')
          .delete()
          .match({'id': commentId, 'user_id': userId});
    } catch (e) {
      debugPrint('SocialInteractionService.deleteComment error: $e');
      rethrow;
    }
  }

  Future<List<Comment>> getComments(String productId) async {
    try {
      final response = await _supabase
          .from('product_comments')
          .select('*, profiles:user_id(*)') // Assuming a profiles table
          .eq('product_id', productId)
          .order('created_at', ascending: false);
      
      return (response as List).map((c) => Comment.fromMap(c)).toList();
    } catch (e) {
      debugPrint('SocialInteractionService.getComments error: $e');
      return [];
    }
  }

  Stream<List<Comment>> getCommentsStream(String productId) {
    try {
      return _supabase
          .from('product_comments')
          .stream(primaryKey: ['id'])
          .eq('product_id', productId)
          .map((event) {
            final comments = event.map((e) => Comment.fromMap(e)).toList();
            // Sort manually as .stream() doesn't support .order()
            comments.sort((a, b) => b.createdAt.compareTo(a.createdAt));
            return comments;
          });
    } catch (e) {
      debugPrint('SocialInteractionService.getCommentsStream error: $e');
      return Stream.value([]);
    }
  }

  Stream<int> getCommentsCountStream(String productId) {
    try {
      return _supabase
          .from('product_comments')
          .stream(primaryKey: ['id'])
          .eq('product_id', productId)
          .map((event) => event.length);
    } catch (e) {
      debugPrint('SocialInteractionService.getCommentsCountStream error: $e');
      return Stream.value(0);
    }
  }
}
