import 'package:equatable/equatable.dart';

enum MessageType {
  text,
  image,
  audio,
  connect;

  static MessageType fromKey(String? key) => switch (key) {
        'image' => MessageType.image,
        'audio' => MessageType.audio,
        'connect' => MessageType.connect,
        _ => MessageType.text,
      };
}

class Message extends Equatable {
  const Message({
    required this.id,
    required this.senderId,
    required this.type,
    this.text,
    this.imageUrl,
    this.audioUrl,
    this.durationMs,
    this.connectId,
    this.createdAt,
    this.isDeleted = false,
  });

  final String id;
  final String senderId;
  final MessageType type;
  final String? text;
  final String? imageUrl;
  final String? audioUrl;
  final int? durationMs;

  /// The plan shown by a [MessageType.connect] message.
  final String? connectId;
  final DateTime? createdAt;
  final bool isDeleted;

  @override
  List<Object?> get props => [id, isDeleted];
}
