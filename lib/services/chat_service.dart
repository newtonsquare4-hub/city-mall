import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/message.dart';

class ChatService {
  final _supabase = Supabase.instance.client;

  // --- Conversations ---

  Future<List<Conversation>> getConversations() async {
    final user = _supabase.auth.currentUser;
    if (user == null) return [];

    final response = await _supabase
        .from('conversations')
        .select('*, conversation_participants!inner(*, profiles(*), businesses(*)), last_message:messages(*)')
        .order('updated_at', ascending: false);

    return (response as List).map((c) => Conversation.fromMap(c, user.id)).toList();
  }

  Future<Conversation> getOrCreateConversation(String otherUserId) async {
    final user = _supabase.auth.currentUser;
    if (user == null) throw Exception('User not authenticated');

    // 1. Check for existing conversation
    final existing = await _supabase
        .from('conversations')
        .select('*, conversation_participants!inner(*)')
        .eq('conversation_participants.user_id', user.id)
        .filter('id', 'in', 
           _supabase.from('conversation_participants').select('conversation_id').eq('user_id', otherUserId)
        )
        .maybeSingle();

    if (existing != null) {
      return Conversation.fromMap(existing, user.id);
    }

    // 2. Create new conversation
    final newConv = await _supabase.from('conversations').insert({
      'updated_at': DateTime.now().toIso8601String(),
    }).select().single();

    final convId = newConv['id'];

    // 3. Add participants
    await _supabase.from('conversation_participants').insert([
      {'conversation_id': convId, 'user_id': user.id},
      {'conversation_id': convId, 'user_id': otherUserId},
    ]);

    return getConversationById(convId);
  }

  Future<Conversation> getConversationById(String id) async {
    final user = _supabase.auth.currentUser;
    final response = await _supabase
        .from('conversations')
        .select('*, conversation_participants!inner(*, profiles(*), businesses(*)), last_message:messages(*)')
        .eq('id', id)
        .single();
    return Conversation.fromMap(response, user?.id ?? '');
  }

  // --- Messages ---

  Future<List<Message>> getMessages(String conversationId, {int limit = 20, int offset = 0}) async {
    final response = await _supabase
        .from('messages')
        .select()
        .eq('conversation_id', conversationId)
        .order('created_at', ascending: false)
        .range(offset, offset + limit - 1);

    return (response as List).map((m) => Message.fromMap(m)).toList();
  }

  Future<Message> sendMessage(String conversationId, String content) async {
    final user = _supabase.auth.currentUser;
    if (user == null) throw Exception('Not authenticated');

    final response = await _supabase.from('messages').insert({
      'conversation_id': conversationId,
      'sender_id': user.id,
      'content': content,
    }).select().single();

    // Update conversation timestamp
    await _supabase.from('conversations').update({
      'updated_at': DateTime.now().toIso8601String(),
    }).eq('id', conversationId);

    return Message.fromMap(response);
  }

  Future<void> markAsRead(String conversationId) async {
    final user = _supabase.auth.currentUser;
    if (user == null) return;

    await _supabase
        .from('messages')
        .update({'read_at': DateTime.now().toIso8601String()})
        .eq('conversation_id', conversationId)
        .neq('sender_id', user.id)
        .filter('read_at', 'is', null);
  }

  RealtimeChannel subscribeToMessages(String conversationId, Function(Message) onNewMessage) {
    return _supabase
        .channel('chat:$conversationId')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'messages',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'conversation_id',
            value: conversationId,
          ),
          callback: (payload) {
            onNewMessage(Message.fromMap(payload.newRecord));
          },
        )
        .subscribe();
  }

  RealtimeChannel subscribeToPresence(String conversationId, Function(PostgresChangeEvent, Map<String, dynamic>) onPresenceChange) {
      // In a real app, you'd subscribe to the user_presence table for participants
      return _supabase.channel('presence:$conversationId')
        .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'user_presence',
            callback: (payload) {
                onPresenceChange(payload.eventType, payload.newRecord);
            }
        ).subscribe();
  }
}
