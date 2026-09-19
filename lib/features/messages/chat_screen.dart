import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/app_theme.dart';
import '../../models/message.dart';
import '../../services/chat_service.dart';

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
  final TextEditingController _controller = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  final List<Message> _messages = [];
  bool _isLoading = true;
  bool _isSending = false;
  String? _activeConversationId;
  RealtimeChannel? _messageChannel;
  String? _headerError;
  String? _otherAvatar;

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
    _fetchOtherAvatar();
  }

  Future<void> _fetchOtherAvatar() async {
    if (widget.otherParticipantId == null) return;
    try {
      final biz = await _supabase.from('businesses').select('logo_url').eq('user_id', widget.otherParticipantId!).maybeSingle();
      if (biz != null && biz['logo_url'] != null && mounted) {
        setState(() => _otherAvatar = biz['logo_url'].toString());
      }
    } catch (_) {}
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
    final user = _supabase.auth.currentUser;
    if (user == null) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _headerError = 'Please sign in to start a conversation';
        });
      }
      return;
    }
    try {
      final conv = await _chatService.getOrCreateConversation(widget.otherParticipantId!);
      if (mounted) {
        setState(() => _activeConversationId = conv.id);
        _loadInitialData();
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        final msg = e.toString().contains('Cannot message yourself')
            ? 'You cannot message yourself'
            : 'Could not start conversation: $e';
        setState(() => _headerError = msg);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
      }
      debugPrint('Error starting conversation: $e');
    }
  }

  Future<void> _fetchMessages() async {
    if (_activeConversationId == null) return;
    final user = _supabase.auth.currentUser;
    if (user == null) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _headerError = 'Please sign in to view messages';
        });
      }
      return;
    }
    try {
      final messages = await _chatService.getMessages(_activeConversationId!);
      if (mounted) {
        setState(() {
          _messages.clear();
          _messages.addAll(messages.reversed);
          _isLoading = false;
          _headerError = null;
        });
        _scrollToBottom();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _headerError = 'Failed to load messages: $e';
        });
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed to load messages: $e')));
      }
      debugPrint('Error fetching messages: $e');
    }
  }

  void _setupRealtime() {
    if (_activeConversationId == null) return;
    if (_messageChannel != null) {
      _supabase.removeChannel(_messageChannel!);
    }
    _messageChannel = _chatService.subscribeToMessages(_activeConversationId!, (message) {
      if (!mounted) return;
      // Prevent duplicate: if we already have this id (optimistic replaced) or same content recently sent by us
      final existsById = _messages.any((m) => m.id == message.id);
      if (existsById) return;

      // Check optimistic temp message to replace (same sender, same content, within 10s)
      final currentUserId = _supabase.auth.currentUser?.id;
      final isOwnRealtime = message.senderId == currentUserId;
      if (isOwnRealtime) {
        final tempIndex = _messages.indexWhere((m) => m.status == MessageStatus.sending && m.content == message.content && m.senderId == message.senderId);
        if (tempIndex != -1) {
          setState(() => _messages[tempIndex] = message);
          _scrollToBottom();
          return;
        }
      }

      setState(() => _messages.add(message));
      _scrollToBottom();
      if (message.senderId != currentUserId) {
        _markRead();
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
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _sendMessage() async {
    final text = _controller.text.trim();
    if (text.isEmpty || _activeConversationId == null || _isSending) return;

    final user = _supabase.auth.currentUser;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please sign in')));
      return;
    }

    _controller.clear();
    final tempId = 'temp_${DateTime.now().millisecondsSinceEpoch}';
    final tempMsg = Message(
      id: tempId,
      conversationId: _activeConversationId!,
      senderId: user.id,
      content: text,
      createdAt: DateTime.now(),
      status: MessageStatus.sending,
    );

    setState(() {
      _messages.add(tempMsg);
      _isSending = true;
    });
    _scrollToBottom();

    try {
      final realMsg = await _chatService.sendMessage(_activeConversationId!, text);
      if (!mounted) return;
      setState(() {
        final index = _messages.indexWhere((m) => m.id == tempId);
        if (index != -1) {
          _messages[index] = realMsg;
        } else {
          // Already replaced via realtime, ensure no duplicate
          if (!_messages.any((m) => m.id == realMsg.id)) _messages.add(realMsg);
        }
        _isSending = false;
      });
      _scrollToBottom();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        final index = _messages.indexWhere((m) => m.id == tempId);
        if (index != -1) _messages[index] = tempMsg.copyWith(status: MessageStatus.failed);
        _isSending = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Failed to send: $e'),
        action: SnackBarAction(
          label: 'Retry',
          onPressed: () {
            // Remove failed and retry
            setState(() => _messages.removeWhere((m) => m.id == tempId));
            _controller.text = text;
            _sendMessage();
          },
        ),
      ));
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
              backgroundImage: _otherAvatar != null && _otherAvatar!.isNotEmpty
                  ? NetworkImage(_otherAvatar!)
                  : (_otherAvatar == null ? NetworkImage('https://i.pravatar.cc/150?u=${widget.otherParticipantId ?? widget.conversationId}') : null) as ImageProvider?,
              onBackgroundImageError: (_, __) {},
              child: _otherAvatar != null && _otherAvatar!.isEmpty ? Text(widget.otherParticipantName.isNotEmpty ? widget.otherParticipantName[0].toUpperCase() : '?') : null,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.otherParticipantName,
                    style: const TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w900, fontSize: 16),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (_activeConversationId != null)
                    const Text('Tap to view profile', style: TextStyle(color: Colors.grey, fontSize: 11, fontWeight: FontWeight.w600))
                  else
                    const Text('Starting conversation...', style: TextStyle(color: Colors.grey, fontSize: 11, fontWeight: FontWeight.w600)),
                ],
              ),
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          if (_headerError != null)
            Container(
              width: double.infinity,
              color: Colors.orange.shade50,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Text(_headerError!, style: TextStyle(color: Colors.orange.shade900, fontSize: 12, fontWeight: FontWeight.w600)),
            ),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator(color: AppTheme.primary))
                : _messages.isEmpty
                    ? _buildEmptyChat()
                    : ListView.builder(
                        controller: _scrollController,
                        physics: const BouncingScrollPhysics(),
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                        itemCount: _messages.length,
                        itemBuilder: (context, index) {
                          final msg = _messages[index];
                          final isMe = msg.senderId == currentUserId;
                          final prev = index > 0 ? _messages[index - 1] : null;
                          final showTime = prev == null || msg.createdAt.difference(prev.createdAt).inMinutes > 5 || !_isSameDay(msg.createdAt, prev.createdAt);
                          final isLastInGroup = index == _messages.length - 1 || _messages[index + 1].senderId != msg.senderId || _messages[index + 1].createdAt.difference(msg.createdAt).inMinutes > 2;

                          return Column(
                            children: [
                              if (showTime) _timeDivider(msg.createdAt),
                              _messageBubble(msg, isMe, isLastInGroup),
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

  bool _isSameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

  Widget _buildEmptyChat() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(color: AppTheme.primary.withValues(alpha: 0.08), shape: BoxShape.circle),
              child: const Icon(Icons.chat_bubble_rounded, color: AppTheme.primary, size: 32),
            ),
            const SizedBox(height: 16),
            Text('Chat with ${widget.otherParticipantName}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            const SizedBox(height: 8),
            const Text('Messages are end-to-end with Supabase Realtime. Send a message to start.', textAlign: TextAlign.center, style: TextStyle(color: Colors.grey, fontSize: 13)),
          ],
        ),
      ),
    );
  }

  Widget _timeDivider(DateTime date) {
    final now = DateTime.now();
    final isToday = _isSameDay(date, now);
    final isYesterday = _isSameDay(date, now.subtract(const Duration(days: 1)));
    String label;
    if (isToday) {
      label = 'Today ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
    } else if (isYesterday) {
      label = 'Yesterday ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
    } else {
      label = '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')} ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.grey.shade200)),
          child: Text(label, style: TextStyle(fontSize: 11, color: Colors.grey.shade600, fontWeight: FontWeight.w700)),
        ),
      ),
    );
  }

  Widget _messageBubble(Message msg, bool isMe, bool isLastInGroup) {
    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: Column(
        crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          Container(
            margin: EdgeInsets.only(bottom: isLastInGroup ? 6 : 2, left: isMe ? 40 : 0, right: isMe ? 0 : 40),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: isMe ? AppTheme.primary : Colors.white,
              borderRadius: BorderRadius.only(
                topLeft: const Radius.circular(18),
                topRight: const Radius.circular(18),
                bottomLeft: Radius.circular(isMe ? 18 : 4),
                bottomRight: Radius.circular(isMe ? 4 : 18),
              ),
              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 6, offset: const Offset(0, 2))],
              border: isMe ? null : Border.all(color: Colors.grey.shade100),
            ),
            child: Text(
              msg.content,
              style: TextStyle(
                color: isMe ? Colors.white : AppTheme.textPrimary,
                fontSize: 14,
                fontWeight: FontWeight.w500,
                height: 1.35,
              ),
            ),
          ),
          if (isLastInGroup)
            Padding(
              padding: EdgeInsets.only(bottom: 10, left: isMe ? 0 : 4, right: isMe ? 4 : 0),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${msg.createdAt.hour.toString().padLeft(2, '0')}:${msg.createdAt.minute.toString().padLeft(2, '0')}',
                    style: TextStyle(fontSize: 10, color: Colors.grey.shade500, fontWeight: FontWeight.w600),
                  ),
                  if (isMe) ...[
                    const SizedBox(width: 6),
                    if (msg.status == MessageStatus.sending)
                      const SizedBox(width: 10, height: 10, child: CircularProgressIndicator(strokeWidth: 1.2, color: Colors.grey))
                    else if (msg.status == MessageStatus.failed)
                      const Icon(Icons.error_outline, size: 12, color: Colors.red)
                    else if (msg.status == MessageStatus.seen)
                      const Icon(Icons.done_all, size: 12, color: AppTheme.primary)
                    else if (msg.status == MessageStatus.delivered)
                      const Icon(Icons.done_all, size: 12, color: Colors.grey)
                    else
                      const Icon(Icons.check, size: 12, color: Colors.grey),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _inputArea() {
    return Container(
      padding: EdgeInsets.fromLTRB(12, 8, 12, MediaQuery.of(context).padding.bottom + 10),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Color(0xFFF1F3F5))),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: TextField(
              controller: _controller,
              textCapitalization: TextCapitalization.sentences,
              maxLines: 5,
              minLines: 1,
              onSubmitted: (_) => _sendMessage(),
              decoration: InputDecoration(
                hintText: 'Type a message...',
                hintStyle: const TextStyle(color: Colors.grey, fontSize: 14),
                fillColor: const Color(0xFFF8F9FA),
                filled: true,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
                contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
              ),
            ),
          ),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: _sendMessage,
            child: Container(
              padding: const EdgeInsets.all(11),
              decoration: const BoxDecoration(color: AppTheme.primary, shape: BoxShape.circle),
              child: const Icon(Icons.send_rounded, color: Colors.white, size: 20),
            ),
          ),
        ],
      ),
    );
  }
}
