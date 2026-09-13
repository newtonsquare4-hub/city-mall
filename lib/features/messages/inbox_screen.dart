import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/app_theme.dart';
import '../../models/message.dart';
import '../../services/chat_service.dart';
import 'chat_screen.dart';

class InboxScreen extends StatefulWidget {
  const InboxScreen({super.key});

  @override
  State<InboxScreen> createState() => _InboxScreenState();
}

class _InboxScreenState extends State<InboxScreen> {
  final _chatService = ChatService();
  final _supabase = Supabase.instance.client;
  bool _isLoading = true;
  List<Conversation> _conversations = [];
  RealtimeChannel? _convChannel;

  @override
  void initState() {
    super.initState();
    _loadConversations();
    _setupRealtime();
  }

  @override
  void dispose() {
    if (_convChannel != null) _supabase.removeChannel(_convChannel!);
    super.dispose();
  }

  Future<void> _loadConversations() async {
    try {
      final conversations = await _chatService.getConversations();
      if (mounted) {
        setState(() {
          _conversations = conversations;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
      debugPrint('Error loading conversations: $e');
    }
  }

  void _setupRealtime() {
    final user = _supabase.auth.currentUser;
    if (user == null) return;

    _convChannel = _supabase
        .channel('public:conversations:inbox')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'conversations',
          callback: (payload) => _loadConversations(),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'messages',
          callback: (payload) => _loadConversations(),
        )
        .subscribe();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.black),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'Messages',
          style: TextStyle(fontWeight: FontWeight.w900, color: Colors.black, fontSize: 20),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: _loadConversations,
        color: AppTheme.primary,
        child: _isLoading
            ? const Center(child: CircularProgressIndicator(color: AppTheme.primary))
            : _conversations.isEmpty
                ? _buildEmptyState()
                : ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                    padding: const EdgeInsets.only(top: 8),
                    itemCount: _conversations.length,
                    separatorBuilder: (context, index) => const Divider(height: 1, indent: 88, color: Color(0xFFF1F3F5)),
                    itemBuilder: (context, index) => _conversationItem(context, _conversations[index]),
                  ),
      ),
    );
  }

  Widget _conversationItem(BuildContext context, Conversation conversation) {
    final other = conversation.otherParticipant;
    final otherName = other?['name'] ?? other?['full_name'] ?? 'City Mall User';
    final otherLogo = other?['logo_url'] ?? 'https://i.pravatar.cc/150?u=${conversation.id}';
    final lastMsg = conversation.lastMessage;
    
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      leading: Stack(
        children: [
          CircleAvatar(
            radius: 28,
            backgroundColor: Colors.grey.shade100,
            backgroundImage: NetworkImage(otherLogo),
          ),
          // Online indicator could be added here if we had a combined stream
        ],
      ),
      title: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              otherName,
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Text(
            _formatTime(conversation.updatedAt),
            style: TextStyle(
              fontSize: 11, 
              color: conversation.unreadCount > 0 ? AppTheme.primary : Colors.grey.shade500, 
              fontWeight: FontWeight.w700
            ),
          ),
        ],
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Row(
          children: [
            Expanded(
              child: Text(
                lastMsg?.content ?? 'New conversation',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: conversation.unreadCount > 0 ? Colors.black87 : Colors.grey.shade600,
                  fontSize: 14,
                  fontWeight: conversation.unreadCount > 0 ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
            ),
            if (conversation.unreadCount > 0)
              Container(
                margin: const EdgeInsets.only(left: 8),
                padding: const EdgeInsets.all(6),
                decoration: const BoxDecoration(color: AppTheme.primary, shape: BoxShape.circle),
                child: Text(
                  conversation.unreadCount.toString(),
                  style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                ),
              ),
          ],
        ),
      ),
      onTap: () async {
        await Navigator.push(
          context, 
          MaterialPageRoute(
            builder: (context) => ChatScreen(
              conversationId: conversation.id,
              otherParticipantName: otherName,
              otherParticipantId: other?['id'],
            )
          ),
        );
        _loadConversations();
      },
    );
  }

  String _formatTime(DateTime date) {
    final now = DateTime.now();
    final diff = now.difference(date);
    if (diff.inDays == 0) {
      return '${date.hour}:${date.minute.toString().padLeft(2, '0')}';
    } else if (diff.inDays < 7) {
      final days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
      return days[date.weekday - 1];
    }
    return '${date.day}/${date.month}';
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(40),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(color: const Color(0xFFF8F9FA), shape: BoxShape.circle),
              child: Icon(Icons.chat_bubble_outline_rounded, size: 64, color: Colors.grey.shade300),
            ),
            const SizedBox(height: 24),
            const Text('No messages yet', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
            const SizedBox(height: 8),
            const Text(
              'Your conversations with businesses and customers will appear here.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey, fontSize: 15),
            ),
          ],
        ),
      ),
    );
  }
}
