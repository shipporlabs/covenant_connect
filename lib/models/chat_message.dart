class ChatMessage {
  const ChatMessage({
    required this.text,
    required this.isMe,
    required this.time,
    this.read = false,
  });

  final String text;
  final bool isMe;
  final String time;
  final bool read;
}

class Conversation {
  const Conversation({
    required this.id,
    required this.name,
    required this.online,
    required this.lastMessage,
    required this.time,
    this.avatarSeed = 0,
  });

  final String id;
  final String name;
  final bool online;
  final String lastMessage;
  final String time;
  final int avatarSeed;
}
