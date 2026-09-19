enum MessageStatus { sending, sent, delivered, seen, failed }

class Message {
  final String id;
  final String conversationId;
  final String senderId;
  final String receiverId;
  final String content;
  final String messageType;
  final DateTime createdAt;
  final DateTime? deliveredAt;
  final DateTime? readAt;
  final MessageStatus status;

  Message({
    required this.id,
    required this.conversationId,
    required this.senderId,
    this.receiverId = '',
    required this.content,
    this.messageType = 'text',
    required this.createdAt,
    this.deliveredAt,
    this.readAt,
    this.status = MessageStatus.sent,
  });

  bool get isMe => false; // This is usually determined in the UI/ViewModel

  factory Message.fromMap(Map<String, dynamic> map) {
    MessageStatus status = MessageStatus.sent;
    if (map['read_at'] != null) {
      status = MessageStatus.seen;
    } else if (map['delivered_at'] != null) {
      status = MessageStatus.delivered;
    }
    final convId = map['conversation_id']?.toString() ?? '';
    final recv = map['receiver_id']?.toString() ?? '';
    // For direct messages, conversationId may be empty; keep receiverId separate
    final effectiveConv = convId.isNotEmpty ? convId : recv;

    return Message(
      id: map['id']?.toString() ?? '',
      conversationId: effectiveConv,
      senderId: map['sender_id']?.toString() ?? '',
      receiverId: recv,
      content: map['content'] ?? map['message'] ?? map['text'] ?? '',
      messageType: map['message_type'] ?? 'text',
      createdAt: map['created_at'] != null 
          ? DateTime.tryParse(map['created_at'].toString())?.toLocal() ?? DateTime.now()
          : DateTime.now(),
      deliveredAt: map['delivered_at'] != null ? DateTime.tryParse(map['delivered_at'].toString())?.toLocal() : null,
      readAt: map['read_at'] != null ? DateTime.tryParse(map['read_at'].toString())?.toLocal() : null,
      status: status,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'conversation_id': conversationId,
      'sender_id': senderId,
      'receiver_id': receiverId,
      'content': content,
      'message_type': messageType,
    };
  }

  Message copyWith({
    MessageStatus? status,
    DateTime? readAt,
    DateTime? deliveredAt,
  }) {
    return Message(
      id: id,
      conversationId: conversationId,
      senderId: senderId,
      receiverId: receiverId,
      content: content,
      messageType: messageType,
      createdAt: createdAt,
      readAt: readAt ?? this.readAt,
      deliveredAt: deliveredAt ?? this.deliveredAt,
      status: status ?? this.status,
    );
  }
}

class Conversation {
  final String id;
  final List<String> participantIds;
  final DateTime updatedAt;
  final Message? lastMessage;
  final Map<String, dynamic>? otherParticipant;
  final int unreadCount;

  Conversation({
    required this.id,
    required this.participantIds,
    required this.updatedAt,
    this.lastMessage,
    this.otherParticipant,
    this.unreadCount = 0,
  });

  factory Conversation.fromMap(Map<String, dynamic> map, String currentUserId) {
    final List<dynamic> participantsData = map['conversation_participants'] ?? [];
    final participantIds = participantsData.map((p) => p['user_id'].toString()).toList();
    
    Map<String, dynamic>? otherParticipant;
    if (participantsData.isNotEmpty) {
      final other = participantsData.firstWhere(
        (p) => p['user_id'].toString() != currentUserId,
        orElse: () => participantsData.isNotEmpty ? participantsData.first : null,
      );
      if (other != null) {
        // Prefer businesses join (since profiles table may not exist), fallback to raw user_id
        final raw = other['businesses'] ?? other['profiles'];
        if (raw is Map<String, dynamic> && raw.isNotEmpty) {
          otherParticipant = Map<String, dynamic>.from(raw);
        } else if (raw is Map) {
          otherParticipant = Map<String, dynamic>.from(raw);
        } else {
          otherParticipant = {};
        }
        // Preserve business id separately, store user id as otherParticipantId
        otherParticipant['other_user_id'] = other['user_id']?.toString();
        // Keep business id if present
        if (raw is Map && raw['id'] != null) otherParticipant['business_id'] = raw['id'].toString();
        // Ensure name/logo fallbacks
        otherParticipant['id'] = other['user_id']?.toString();
      }
    }

    // last_message may be array (if no limit) or object
    Message? last;
    final lm = map['last_message'];
    if (lm is Map<String, dynamic>) {
      last = Message.fromMap(lm);
    } else if (lm is List && lm.isNotEmpty) {
      last = Message.fromMap(lm.first as Map<String, dynamic>);
    } else if (map['last_message_at'] != null) {
      // fallback from trigger?
      last = null;
    }

    return Conversation(
      id: map['id']?.toString() ?? '',
      participantIds: participantIds,
      updatedAt: map['updated_at'] != null 
          ? DateTime.tryParse(map['updated_at'].toString())?.toLocal() ?? DateTime.now()
          : DateTime.now(),
      lastMessage: last,
      otherParticipant: otherParticipant,
      unreadCount: map['unread_count'] is int ? map['unread_count'] : 0,
    );
  }
}
