enum MessageStatus { sending, sent, delivered, seen, failed }

class Message {
  final String id;
  final String conversationId;
  final String senderId;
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

    return Message(
      id: map['id']?.toString() ?? '',
      conversationId: map['conversation_id']?.toString() ?? '',
      senderId: map['sender_id']?.toString() ?? '',
      content: map['content'] ?? '',
      messageType: map['message_type'] ?? 'text',
      createdAt: map['created_at'] != null 
          ? DateTime.parse(map['created_at']).toLocal() 
          : DateTime.now(),
      deliveredAt: map['delivered_at'] != null ? DateTime.parse(map['delivered_at']).toLocal() : null,
      readAt: map['read_at'] != null ? DateTime.parse(map['read_at']).toLocal() : null,
      status: status,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'conversation_id': conversationId,
      'sender_id': senderId,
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
    // Participants might be in a join 'conversation_participants'
    final List<dynamic> participantsData = map['conversation_participants'] ?? [];
    final participantIds = participantsData.map((p) => p['user_id'].toString()).toList();
    
    // Attempt to extract other participant info from joins
    Map<String, dynamic>? otherParticipant;
    if (participantsData.isNotEmpty) {
      final other = participantsData.firstWhere(
        (p) => p['user_id'].toString() != currentUserId,
        orElse: () => participantsData.first,
      );
      otherParticipant = other['profiles'] ?? other['businesses'];
      if (otherParticipant != null) {
        otherParticipant['id'] = other['user_id'];
      }
    }

    return Conversation(
      id: map['id']?.toString() ?? '',
      participantIds: participantIds,
      updatedAt: map['updated_at'] != null 
          ? DateTime.parse(map['updated_at']).toLocal() 
          : DateTime.now(),
      lastMessage: map['last_message'] != null ? Message.fromMap(map['last_message']) : null,
      otherParticipant: otherParticipant,
      unreadCount: map['unread_count'] ?? 0,
    );
  }
}
