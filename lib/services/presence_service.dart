import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class PresenceService extends WidgetsBindingObserver {
  static final PresenceService _instance = PresenceService._internal();
  factory PresenceService() => _instance;
  PresenceService._internal();

  final _supabase = Supabase.instance.client;
  RealtimeChannel? _presenceChannel;
  bool _initialized = false;

  void initialize() {
    if (_initialized) return;
    WidgetsBinding.instance.addObserver(this);
    _initialized = true;
    _updatePresence(true);
  }

  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _updatePresence(false);
    if (_presenceChannel != null) {
      _supabase.removeChannel(_presenceChannel!);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _updatePresence(true);
    } else if (state == AppLifecycleState.paused || state == AppLifecycleState.inactive) {
      _updatePresence(false);
    }
  }

  Future<void> _updatePresence(bool isOnline) async {
    final user = _supabase.auth.currentUser;
    if (user == null) return;

    try {
      // 1. Update Database (Last Seen)
      await _supabase.from('user_presence').upsert({
        'user_id': user.id,
        'last_seen_at': DateTime.now().toIso8601String(),
        'is_online': isOnline,
      });

      // 2. Use Realtime Presence for live updates
      if (isOnline) {
        if (_presenceChannel == null) {
          _presenceChannel = _supabase.channel('online-users');
          await _presenceChannel!.subscribe();
        }
        await _presenceChannel!.track({
          'user_id': user.id,
          'online_at': DateTime.now().toIso8601String(),
        });
      } else {
        if (_presenceChannel != null) {
          await _presenceChannel!.untrack();
        }
      }
    } catch (e) {
      debugPrint('Error updating presence: $e');
    }
  }

  Stream<Map<String, dynamic>> getUserPresence(String userId) {
    return _supabase
        .from('user_presence')
        .stream(primaryKey: ['user_id'])
        .eq('user_id', userId)
        .map((data) => data.isNotEmpty ? data.first : {});
  }
}
