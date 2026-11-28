/// Participant-safe server projection. Reports and moderation details are
/// intentionally absent from this model and its backing RPC.
class PlatinumContact {
  const PlatinumContact({
    required this.id,
    required this.conversationId,
    required this.senderId,
    required this.recipientId,
    required this.status,
    required this.isSender,
    required this.canIgnore,
    this.messageId,
  });

  factory PlatinumContact.fromJson(Map<String, dynamic> row) => PlatinumContact(
    id: row['id'] as String,
    conversationId: row['conversation_id'] as String,
    senderId: row['sender_id'] as String,
    recipientId: row['recipient_id'] as String,
    messageId: row['message_id'] as String?,
    status: row['status'] as String,
    isSender: row['is_sender'] as bool,
    canIgnore: row['can_ignore'] as bool,
  );

  final String id;
  final String conversationId;
  final String senderId;
  final String recipientId;
  final String? messageId;
  final String status;
  final bool isSender;
  final bool canIgnore;

  String get label => switch (status) {
    'read' => 'Message read',
    'replied' => 'Reply received',
    'ignored' => 'Contact ignored',
    'unavailable' => 'Contact now unavailable',
    _ => 'Message sent',
  };
}
