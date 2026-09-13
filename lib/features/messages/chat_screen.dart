import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/app_theme.dart';
import '../../models/message.dart';
import '../../services/chat_service.dart';
import '../../services/presence_service.dart';

class ChatScreen extends StatefulWidget {
  final String? conversationId;
  final String otherParticipantName;
  final String? otherParticipantId;

  const ChatScreen({
    super.key, 
    this.conversationId, 
    required this.otherParticipantName,
    this.otherParticipantId,
  });

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _supabase = Supabase.instance.client;
  final _chatService = ChatService();
  final _presenceService = PresenceService();
  final TextEditingController _controller = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  
  final List<Message> _messages = [];
  bool _isLoading = true;
  String? _activeConversationId;
  RealtimeChannel? _messageChannel;
  final Map<String, dynamic> _otherPresence = {};

  @override
  void initState() {
    super.initState();
    _activeConversationId = widget.conversationId;
    if (_activeConversationId != null) {
      _loadInitialData();
    } else if (widget.otherParticipantId != null) {
      _startNewConversation();
    } else {
      _isLoading = false;
    }
  }

  @override
  void dispose() {
    if (_messageChannel != null) _supabase.removeChannel(_messageChannel!);
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadInitialData() async {
    await _fetchMessages();
    _setupRealtime();
    _markRead();
  }

  Future<void> _startNewConversation() async {
    try {
      final conv = await _chatService.getOrCreateConversation(widget.otherParticipantId!);
      if (mounted) {
        setState(() {
          _activeConversationId = conv.id;
        });
        _loadInitialData();
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
      debugPrint('Error starting conversation: $e');
    }
  }

  Future<void> _fetchMessages() async {
    if (_activeConversationId == null) return;

    try {
      final messages = await _chatService.getMessages(_activeConversationId!);
      if (mounted) {
        setState(() {
          _messages.clear();
          _messages.addAll(messages.reversed);
          _isLoading = false;
        });
        _scrollToBottom();
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
      debugPrint('Error fetching messages: $e');
    }
  }

  void _setupRealtime() {
    if (_activeConversationId == null) return;

    _messageChannel = _chatService.subscribeToMessages(_activeConversationId!, (message) {
      if (mounted) {
        setState(() {
          final index = _messages.indexWhere((m) => m.id == message.id);
          if (index != -1) {
            _messages[index] = message;
          } else {
            _messages.add(message);
          }
        });
        _scrollToBottom();
        if (message.senderId != _supabase.auth.currentUser?.id) {
          _markRead();
        }
      }
    });
  }

  Future<void> _markRead() async {
    if (_activeConversationId == null) return;
    await _chatService.markAsRead(_activeConversationId!);
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _sendMessage() async {
    final text = _controller.text.trim();
    if (text.isEmpty || _activeConversationId == null) return;

    final user = _supabase.auth.currentUser;
    if (user == null) return;

    _controller.clear();

    // Optimistic UI
    final tempId = DateTime.now().millisecondsSinceEpoch.toString();
    final tempMsg = Message(
      id: tempId,
      conversationId: _activeConversationId!,
      senderId: user.id,
      content: text,
      createdAt: DateTime.now(),
      status: MessageStatus.sending,
    );

    setState(() => _messages.add(tempMsg));
    _scrollToBottom();

    try {
      final realMsg = await _chatService.sendMessage(_activeConversationId!, text);
      setState(() {
        final index = _messages.indexWhere((m) => m.id == tempId);
        if (index != -1) _messages[index] = realMsg;
      });
    } catch (e) {
      setState(() {
        final index = _messages.indexWhere((m) => m.id == tempId);
        if (index != -1) _messages[index] = tempMsg.copyWith(status: MessageStatus.failed);
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed to send: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentUserId = _supabase.auth.currentUser?.id;

    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FA),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, color: AppTheme.textPrimary, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
        title: Row(
          children: [
            CircleAvatar(
              radius: 18,
              backgroundColor: Colors.grey.shade100,
              backgroundImage: NetworkImage('https://i.pravatar.cc/150?u=${widget.otherParticipantId ?? widget.conversationId}'),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.otherParticipantName,
                    style: const TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w900, fontSize: 16),
                  ),
                  StreamBuilder<Map<String, dynamic>>(
                    stream: widget.otherParticipantId != null 
                        ? _presenceService.getUserPresence(widget.otherParticipantId!) 
                        : null,
                    builder: (context, snapshot) {
                      final data = snapshot.data;
                      final isOnline = data?['is_online'] == true;
                      final lastSeen = data?['last_seen_at'];
                      
                      return Text(
                        isOnline ? 'Online' : (lastSeen != null ? _formatLastSeen(lastSeen) : 'Offline'),
                        style: TextStyle(
                          color: isOnline ? Colors.green : Colors.grey,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator(color: AppTheme.primary))
                : ListView.builder(
                    controller: _scrollController,
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
                    itemCount: _messages.length,
                    itemBuilder: (context, index) {
                      final msg = _messages[index];
                      final isMe = msg.senderId == currentUserId;
                      final showTime = index == 0 || 
                          msg.createdAt.difference(_messages[index-1].createdAt).inMinutes > 5;
                      
                      return Column(
                        children: [
                          if (showTime) _timeDivider(msg.createdAt),
                          _messageBubble(msg, isMe),
                        ],
                      );
                    },
                  ),
          ),
          _inputArea(),
        ],
      ),
    );
  }

  String _formatLastSeen(String timestamp) {
    final date = DateTime.parse(timestamp).toLocal();
    final now = DateTime.now();
    final diff = now.difference(date);
    
    if (diff.inMinutes < 1) return 'Last seen just now';
    if (diff.inHours < 1) return 'Last seen ${diff.inMinutes}m ago';
    if (diff.inDays == 0) return 'Last seen at ${date.hour}:${date.minute.toString().padLeft(2, '0')}';
    
    return 'Last seen recently';
  }

  Widget _timeDivider(DateTime date) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Center(
        child: Text(
          '${date.day}/${date.month} ${date.hour}:${date.minute.toString().padLeft(2, '0')}',
          style: TextStyle(fontSize: 10, color: Colors.grey.shade400, fontWeight: FontWeight.w800),
        ),
      ),
    );
  }

  Widget _messageBubble(Message msg, bool isMe) {
    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: Column(
        crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          Container(
            margin: const EdgeInsets.only(bottom: 4),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.75),
            decoration: BoxDecoration(
              color: isMe ? AppTheme.primary : Colors.white,
              borderRadius: BorderRadius.only(
                topLeft: const Radius.circular(20),
                topRight: const Radius.circular(20),
                bottomLeft: Radius.circular(isMe ? 20 : 4),
                bottomRight: Radius.circular(isMe ? 4 : 20),
              ),
              boxShadow: [
                BoxShadow(color: Colors.black.withOpacity(0.03), blurRadius: 8, offset: const Offset(0, 4))
              ],
            ),
            child: Text(
              msg.content,
              style: TextStyle(
                color: isMe ? Colors.white : AppTheme.textPrimary,
                fontSize: 15,
                fontWeight: FontWeight.w500,
                height: 1.4,
              ),
            ),
          ),
          if (isMe) Padding(
            padding: const EdgeInsets.only(bottom: 12, right: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (msg.status == MessageStatus.sending)
                  const SizedBox(width: 10, height: 10, child: CircularProgressIndicator(strokeWidth: 1, color: Colors.grey)),
                if (msg.status == MessageStatus.sent)
                  const Icon(Icons.check, size: 14, color: Colors.grey),
                if (msg.status == MessageStatus.delivered)
                  const Icon(Icons.done_all, size: 14, color: Colors.grey),
                if (msg.status == MessageStatus.seen)
                  const Icon(Icons.done_all, size: 14, color: AppTheme.peach),
                if (msg.status == MessageStatus.failed)
                  const Icon(Icons.error_outline, size: 14, color: Colors.red),
              ],
            ),
          ) else const SizedBox(height: 12),
        ],
      ),
    );
  }

  Widget _inputArea() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 36),
      decoration: const BoxDecoration(
        color: Colors.white,
        boxShadow: [BoxShadow(color: Colors.black12, blurRadius: 10, offset: Offset(0, -2))],
      ),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _controller,
              textCapitalization: TextCapitalization.sentences,
              maxLines: null,
              decoration: InputDecoration(
                hintText: 'Type your message...',
                hintStyle: const TextStyle(color: Colors.grey, fontSize: 14),
                fillColor: const Color(0xFFF8F9FA),
                filled: true,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
                contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              ),
            ),
          ),
          const SizedBox(width: 12),
          GestureDetector(
            onTap: _sendMessage,
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: const BoxDecoration(color: AppTheme.primary, shape: BoxShape.circle),
              child: const Icon(Icons.send_rounded, color: Colors.white, size: 24),
            ),
          ),
        ],
      ),
    );
  }
}
