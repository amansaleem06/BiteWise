import 'package:equatable/equatable.dart';

enum NotificationType {
  like,
  comment,
  follow,
  reservation,
  connect;

  static NotificationType fromKey(String? key) => NotificationType.values
      .firstWhere((t) => t.name == key, orElse: () => NotificationType.like);
}

class AppNotification extends Equatable {
  const AppNotification({
    required this.id,
    required this.type,
    required this.actorId,
    required this.actorName,
    this.actorPhotoUrl,
    this.postId,
    this.postMediaUrl,
    this.text,
    this.connectId,
    this.read = false,
    this.createdAt,
  });

  final String id;
  final NotificationType type;
  final String actorId;
  final String actorName;
  final String? actorPhotoUrl;
  final String? postId;
  final String? postMediaUrl;
  final String? text;

  /// The Connect plan this is about.
  final String? connectId;
  final bool read;
  final DateTime? createdAt;

  String get message => switch (type) {
        NotificationType.like => 'liked your post',
        NotificationType.comment => 'commented: ${text ?? ''}'.trimRight(),
        NotificationType.follow => 'started following you',
        NotificationType.reservation => text ?? 'updated your reservation',
        NotificationType.connect => text ?? 'sent you a Connect invite',
      };

  @override
  List<Object?> get props => [id, read];
}
