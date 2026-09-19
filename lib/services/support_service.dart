import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SupportService {
  final _supabase = Supabase.instance.client;

  Future<void> submitReport({required String category, required String message}) async {
    final me = _supabase.auth.currentUser?.id;
    if (me == null) throw Exception('Not authenticated');
    final clean = message.trim();
    if (clean.length < 10) throw Exception('Please provide at least 10 characters');
    if (category.trim().isEmpty) throw Exception('Category required');
    try {
      await _supabase.from('support_requests').insert({
        'user_id': me,
        'category': category.trim(),
        'message': clean,
      });
    } catch (e) {
      debugPrint('submitReport error: $e');
      rethrow;
    }
  }

  Future<List<Map<String, dynamic>>> myReports() async {
    final me = _supabase.auth.currentUser?.id;
    if (me == null) return [];
    try {
      final res = await _supabase.from('support_requests').select().eq('user_id', me).order('created_at', ascending: false);
      return (res as List).cast<Map<String, dynamic>>();
    } catch (e) {
      debugPrint('myReports error: $e');
      return [];
    }
  }
}
