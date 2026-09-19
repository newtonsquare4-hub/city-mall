import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AppNotification {
  final String id;
  final String recipientId;
  final String actorId;
  final String type;
  final String? referenceId;
  final String? title;
  final String? body;
  final bool read;
  final DateTime createdAt;
  final Map<String, dynamic>? actorProfile;

  AppNotification({
    required this.id,
    required this.recipientId,
    required this.actorId,
    required this.type,
    this.referenceId,
    this.title,
    this.body,
    required this.read,
    required this.createdAt,
    this.actorProfile,
  });

  // Backward compat for older UI that expects `message`
  String? get message => body ?? title;

  factory AppNotification.fromMap(Map<String, dynamic> m) => AppNotification(
        id: m['id'].toString(),
        recipientId: m['recipient_id'].toString(),
        actorId: m['actor_id'].toString(),
        type: m['type'].toString(),
        referenceId: m['reference_id']?.toString(),
        title: m['title']?.toString() ?? (m['type'] == 'message' ? 'New Message' : 'Notification'),
        body: m['body']?.toString() ?? m['message']?.toString(),
        read: m['read'] == true,
        createdAt: DateTime.tryParse(m['created_at'].toString()) ?? DateTime.now(),
        actorProfile: m['profiles'] is Map ? Map<String, dynamic>.from(m['profiles']) : null,
      );
}

class NotificationService {
  final _supabase = Supabase.instance.client;

  Future<List<AppNotification>> fetchNotifications({int limit = 30}) async {
    final me = _supabase.auth.currentUser?.id;
    if (me == null) return [];
    try {
      final res = await _supabase
          .from('notifications')
          .select('*, profiles:actor_id(id, username, display_name, avatar_url)')
          .eq('recipient_id', me)
          .order('created_at', ascending: false)
          .limit(limit);
      return (res as List).map((e) => AppNotification.fromMap(e)).toList();
    } catch (e) {
      debugPrint('fetchNotifications error: $e');
      return [];
    }
  }

  Future<int> unreadCount() async {
    final me = _supabase.auth.currentUser?.id;
    if (me == null) return 0;
    try {
      final res = await _supabase
          .from('notifications')
          .select('id')
          .eq('recipient_id', me)
          .eq('read', false);
      return (res as List).length;
    } catch (e) {
      debugPrint('unreadCount error: $e');
      return 0;
    }
  }

  Stream<int> watchUnreadCount() {
    final me = _supabase.auth.currentUser?.id;
    if (me == null) return Stream.value(0);
    
    // We use a broadcast stream to allow multiple listeners (e.g. badge in Home and potentially other places)
    return _supabase
        .from('notifications')
        .stream(primaryKey: ['id'])
        .eq('recipient_id', me)
        .map((rows) => rows.where((r) => r['read'] == false).length);
  }

  Stream<List<AppNotification>> watchNotifications() {
    final me = _supabase.auth.currentUser?.id;
    if (me == null) return Stream.value([]);
    
    // To include profile data in the stream, we might need a more complex subscription 
    // or just fetch profiles separately if they aren't changing much.
    // For now, we fetch the latest with profiles when the stream fires.
    return _supabase
        .from('notifications')
        .stream(primaryKey: ['id'])
        .eq('recipient_id', me)
        .asyncMap((rows) async {
          // Re-fetch with join to get profile data for the UI
          return await fetchNotifications();
        });
  }

  Future<void> markAsRead(String id) async {
    final me = _supabase.auth.currentUser?.id;
    if (me == null) return;
    try {
      await _supabase.from('notifications').update({'read': true}).eq('id', id).eq('recipient_id', me);
    } catch (e) {
      debugPrint('markAsRead error: $e');
    }
  }

  Future<void> markAllRead() async {
    final me = _supabase.auth.currentUser?.id;
    if (me == null) return;
    try {
      await _supabase.from('notifications').update({'read': true}).eq('recipient_id', me).eq('read', false);
    } catch (e) {
      debugPrint('markAllRead error: $e');
    }
  }

  RealtimeChannel subscribe(void Function() onChange) {
    final me = _supabase.auth.currentUser?.id;
    if (me == null) return _supabase.channel('noop-notif');
    return _supabase
        .channel('notifs-sub:$me')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'notifications',
          filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'recipient_id', value: me),
          callback: (_) => onChange(),
        )
        .subscribe();
  }
}
