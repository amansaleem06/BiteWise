import 'package:image_picker/image_picker.dart';

import '../entities/chat.dart';
import '../entities/message.dart';

abstract interface class ChatRepository {
  /// The viewer's conversations, most recent first (live).
  Stream<List<Chat>> watchChats();

  /// One conversation (live — typing, read receipts, peer info).
  Stream<Chat?> watchChat(String chatId);

  /// Latest [limit] messages, newest first (live).
  Stream<List<Message>> watchMessages(String chatId, {int limit});

  /// Checks whether a conversation can be opened without writing a chat.
  Future<String> openChatWith(String peerUid);

  Future<void> sendText(String chatId, String text, {ChatPeer? peer});

  Future<void> sendImage(String chatId, XFile image, {ChatPeer? peer});

  Future<void> sendAudio(
    String chatId, {
    required String filePath,
    required int durationMs,
    ChatPeer? peer,
  });

  /// Adds a Connect invite card. [text] is what older app versions show.
  Future<void> sendConnectInvite(
    String chatId, {
    required String connectId,
    required String text,
    required ChatPeer peer,
  });

  Future<void> deleteMessage(String chatId, String messageId);

  /// Updates the viewer's lastReadAt (read receipt + clears unread).
  Future<void> markRead(String chatId);

  /// Refreshes the viewer's typing timestamp (call throttled while typing).
  Future<void> setTyping(String chatId);
}
