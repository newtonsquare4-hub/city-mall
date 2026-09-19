import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/message.dart';

/// ChatService now validates against the ACTUAL schema:
/// public.messages (sender_id, receiver_id, content, created_at, read_at) with realtime.
/// No requirement for conversations / conversation_participants tables or custom RPC.
/// It respects RLS and handles auth safely.
class ChatService {
  final _supabase = Supabase.instance.client;

  // --- Helpers ---
  Future<String?> getBusinessOwnerId(String businessId) async {
    try {
      final res = await _supabase.from('businesses').select('user_id').eq('id', businessId).maybeSingle();
      return res?['user_id']?.toString();
    } catch (_) {
      return null;
    }
  }

  Future<String?> resolveOtherUserId({String? businessId, String? userId}) async {
    if (userId != null && userId.isNotEmpty) return userId;
    if (businessId != null && businessId.isNotEmpty) {
      return await getBusinessOwnerId(businessId);
    }
    return null;
  }

  // --- Conversations (derived from public.messages) ---

  Future<List<Conversation>> getConversations() async {
    final user = _supabase.auth.currentUser;
    if (user == null) return [];

    // Validate messages table exists by attempting a lightweight query.
    // If it fails with a real error, propagate it — do not hide behind generic migration warning.
    final List<dynamic> rows;
    try {
      final res = await _supabase
          .from('messages')
          .select('id, sender_id, receiver_id, content, created_at, read_at')
          .or('sender_id.eq.${user.id},receiver_id.eq.${user.id}')
          .order('created_at', ascending: false)
          .limit(200);
      rows = res as List;
    } catch (e) {
      // Show real error; only return empty for auth case already handled.
      // Re-throw to let UI show useful error
      rethrow;
    }

    if (rows.isEmpty) return [];

    // Group by other participant
    final Map<String, List<Map<String, dynamic>>> grouped = {};
    for (final r in rows) {
      final map = r as Map<String, dynamic>;
      final sender = map['sender_id']?.toString();
      final receiver = map['receiver_id']?.toString();
      if (sender == null || receiver == null) continue;
      final otherId = sender == user.id ? receiver : sender;
      if (otherId == null || otherId.isEmpty) continue;
      grouped.putIfAbsent(otherId, () => []).add(map);
    }

    final List<Conversation> convs = [];
    for (final entry in grouped.entries) {
      final otherId = entry.key;
      final msgs = entry.value;
      // msgs already ordered descending by created_at from query
      final lastMap = msgs.first;
      final lastMsg = Message.fromMap(lastMap);
      // Unread = messages from other where read_at is null
      final unread = msgs.where((m) => m['sender_id']?.toString() == otherId && m['receiver_id']?.toString() == user.id && m['read_at'] == null).length;

      // Enrich other participant profile/business
      Map<String, dynamic> otherParticipant = {'id': otherId, 'other_user_id': otherId};
      try {
        final prof = await _supabase.from('profiles').select('username, display_name, avatar_url, bio').eq('id', otherId).maybeSingle();
        if (prof != null) {
          otherParticipant['name'] = prof['display_name'] ?? prof['username'] ?? otherParticipant['name'];
          otherParticipant['logo_url'] = prof['avatar_url'] ?? otherParticipant['logo_url'];
          otherParticipant['username'] = prof['username'];
        }
      } catch (_) {}
      try {
        final biz = await _supabase.from('businesses').select('name, logo_url').eq('user_id', otherId).maybeSingle();
        if (biz != null) {
          if ((otherParticipant['name'] == null || (otherParticipant['name'] as String).isEmpty) && biz['name'] != null) {
            otherParticipant['name'] = biz['name'];
          }
          if ((otherParticipant['logo_url'] == null || (otherParticipant['logo_url'] as String).isEmpty) && biz['logo_url'] != null) {
            otherParticipant['logo_url'] = biz['logo_url'];
          }
        }
      } catch (_) {}
      otherParticipant['name'] ??= 'User';

      // UpdatedAt = last message time
      final updatedAt = lastMsg.createdAt;

      convs.add(Conversation(
        id: otherId, // Use otherUserId as conversation id for direct messages
        participantIds: [user.id, otherId],
        updatedAt: updatedAt,
        otherParticipant: otherParticipant,
        lastMessage: lastMsg,
        unreadCount: unread,
      ));
    }

    convs.sort((a, b) {
      final aTime = a.lastMessage?.createdAt ?? a.updatedAt;
      final bTime = b.lastMessage?.createdAt ?? b.updatedAt;
      return bTime.compareTo(aTime);
    });

    return convs;
  }

  // In direct message mode, conversation is just the other user.
  Future<Conversation> getOrCreateConversation(String otherUserId) async {
    final user = _supabase.auth.currentUser;
    if (user == null) throw Exception('User not authenticated');
    if (otherUserId.isEmpty) throw Exception('Invalid recipient');
    if (otherUserId == user.id) throw Exception('Cannot message yourself');

    // Validate that other user exists (profiles or business) — but don't block if not found, just allow messaging
    // Verify messages table is accessible (real validation)
    try {
      await _supabase.from('messages').select('id').limit(1);
    } catch (e) {
      // Propagate real Supabase error, do not hide behind migration warning
      rethrow;
    }

    // Enrich other participant
    Map<String, dynamic> otherParticipant = {'id': otherUserId, 'other_user_id': otherUserId};
    try {
      final prof = await _supabase.from('profiles').select('username, display_name, avatar_url').eq('id', otherUserId).maybeSingle();
      if (prof != null) {
        otherParticipant['name'] = prof['display_name'] ?? prof['username'] ?? 'User';
        otherParticipant['logo_url'] = prof['avatar_url'];
      }
    } catch (_) {}
    try {
      final biz = await _supabase.from('businesses').select('name, logo_url').eq('user_id', otherUserId).maybeSingle();
      if (biz != null) {
        if (otherParticipant['name'] == null || otherParticipant['name'] == 'User') otherParticipant['name'] = biz['name'];
        if (otherParticipant['logo_url'] == null) otherParticipant['logo_url'] = biz['logo_url'];
      }
    } catch (_) {}
    otherParticipant['name'] ??= 'User';

    // Try to find last message to set updatedAt
    DateTime updatedAt = DateTime.now();
    Message? last;
    try {
      final res = await _supabase
          .from('messages')
          .select()
          .or('and(sender_id.eq.${user.id},receiver_id.eq.$otherUserId),and(sender_id.eq.$otherUserId,receiver_id.eq.${user.id})')
          .order('created_at', ascending: false)
          .limit(1)
          .maybeSingle();
      if (res != null) {
        last = Message.fromMap(res);
        updatedAt = last.createdAt;
      }
    } catch (_) {}

    return Conversation(
      id: otherUserId,
      participantIds: [user.id, otherUserId],
      updatedAt: updatedAt,
      otherParticipant: otherParticipant,
      lastMessage: last,
      unreadCount: 0,
    );
  }

  Future<Conversation> _createConversation(String otherUserId) async {
    // No-op for direct messages — just delegate
    return getOrCreateConversation(otherUserId);
  }

  Future<Conversation> getConversationById(String id) async {
    // id is otherUserId in direct mode
    return getOrCreateConversation(id);
  }

  Future<Conversation> getOrCreateConversationForBusiness(String businessId) async {
    final ownerId = await getBusinessOwnerId(businessId);
    if (ownerId == null || ownerId.isEmpty) throw Exception('Business owner not found');
    return getOrCreateConversation(ownerId);
  }

  // --- Messages ---

  Future<List<Message>> getMessages(String conversationId, {int limit = 30, int offset = 0}) async {
    final user = _supabase.auth.currentUser;
    if (user == null) throw Exception('User not authenticated');
    // conversationId is otherUserId
    final otherId = conversationId;
    if (otherId.isEmpty) return [];
    try {
      final res = await _supabase
          .from('messages')
          .select()
          .or('and(sender_id.eq.${user.id},receiver_id.eq.$otherId),and(sender_id.eq.$otherId,receiver_id.eq.${user.id})')
          .order('created_at', ascending: false)
          .range(offset, offset + limit - 1);
      return (res as List).map((m) => Message.fromMap(m)).toList();
    } catch (e) {
      rethrow;
    }
  }

  Future<Message> sendMessage(String conversationId, String content) async {
    final user = _supabase.auth.currentUser;
    if (user == null) throw Exception('Not authenticated');
    if (content.trim().isEmpty) throw Exception('Empty message');
    final otherId = conversationId;
    if (otherId.isEmpty) throw Exception('Invalid recipient');
    if (otherId == user.id) throw Exception('Cannot message yourself');

    final res = await _supabase
        .from('messages')
        .insert({
          'sender_id': user.id,
          'receiver_id': otherId,
          'content': content.trim(),
        })
        .select()
        .single();
    return Message.fromMap(res);
  }

  Future<void> markAsRead(String conversationId) async {
    final user = _supabase.auth.currentUser;
    if (user == null) return;
    final otherId = conversationId;
    if (otherId.isEmpty) return;
    try {
      await _supabase
          .from('messages')
          .update({'read_at': DateTime.now().toIso8601String()})
          .eq('receiver_id', user.id)
          .eq('sender_id', otherId)
          .filter('read_at', 'is', null);
    } catch (_) {}
  }

  RealtimeChannel subscribeToMessages(String conversationId, Function(Message) onNewMessage) {
    final user = _supabase.auth.currentUser;
    // Subscribe to INSERT on public.messages, filter client-side
    return _supabase
        .channel('chat:$conversationId:${user?.id}')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'messages',
          callback: (payload) {
            final map = payload.newRecord;
            final sender = map['sender_id']?.toString();
            final receiver = map['receiver_id']?.toString();
            final otherId = conversationId;
            // Only forward messages for this conversation (either direction)
            if ((sender == user?.id && receiver == otherId) || (sender == otherId && receiver == user?.id)) {
              onNewMessage(Message.fromMap(map));
            }
          },
        )
        .subscribe();
  }

  RealtimeChannel subscribeToConversationList(void Function() onChange) {
    final user = _supabase.auth.currentUser;
    if (user == null) return _supabase.channel('noop');
    return _supabase
        .channel('inbox:${user.id}')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'messages',
          callback: (payload) {
            final map = payload.newRecord;
            final sender = map['sender_id']?.toString();
            final receiver = map['receiver_id']?.toString();
            if (sender == user.id || receiver == user.id) onChange();
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'messages',
          callback: (payload) {
            final map = payload.newRecord;
            final sender = map['sender_id']?.toString();
            final receiver = map['receiver_id']?.toString();
            if (sender == user.id || receiver == user.id) onChange();
          },
        )
        .subscribe();
  }
}
