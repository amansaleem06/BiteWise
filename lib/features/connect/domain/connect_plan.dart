import 'package:equatable/equatable.dart';

enum ConnectStatus {
  pending,
  accepted,
  declined,
  cancelled,
  completed;

  static ConnectStatus fromKey(String? key) => ConnectStatus.values.firstWhere(
        (s) => s.name == key,
        orElse: () => ConnectStatus.cancelled,
      );
}

/// What a plan needs from the person looking at it.
enum ConnectStage {
  /// They have to answer.
  answer,

  /// The other person has to answer.
  waiting,

  /// Nobody answered before the planned time.
  expired,

  /// Both are going.
  going,

  /// The planned time has passed and nobody has shared it yet.
  share,
  declined,
  cancelled,
  completed,
}

/// Two people planning to eat at one restaurant.
///
/// The id is fixed for the pair and place, so asking again reuses the plan.
class ConnectPlan extends Equatable {
  const ConnectPlan({
    required this.id,
    required this.fromId,
    required this.fromName,
    required this.toId,
    required this.toName,
    required this.restaurantId,
    required this.restaurantName,
    this.restaurantPhotoUrl,
    required this.proposedAt,
    this.note = '',
    this.status = ConnectStatus.pending,
    required this.awaitingId,
    this.updatedAt,
  });

  static String idFor(String fromId, String toId, String restaurantId) =>
      '${fromId}_${toId}_$restaurantId';

  /// How long to wait before asking the same friend to the same place again.
  static const askAgainAfter = Duration(days: 7);

  final String id;
  final String fromId;
  final String fromName;
  final String toId;
  final String toName;
  final String restaurantId;
  final String restaurantName;
  final String? restaurantPhotoUrl;
  final DateTime proposedAt;
  final String note;
  final ConnectStatus status;

  /// Who has to answer while the plan is pending.
  final String awaitingId;
  final DateTime? updatedAt;

  String otherId(String me) => me == fromId ? toId : fromId;
  String otherName(String me) => me == fromId ? toName : fromName;

  ConnectStage stageFor(String me, {DateTime? now}) {
    final passed = !proposedAt.isAfter(now ?? DateTime.now());
    return switch (status) {
      ConnectStatus.pending when passed => ConnectStage.expired,
      ConnectStatus.pending =>
        awaitingId == me ? ConnectStage.answer : ConnectStage.waiting,
      ConnectStatus.accepted =>
        passed ? ConnectStage.share : ConnectStage.going,
      ConnectStatus.declined => ConnectStage.declined,
      ConnectStatus.cancelled => ConnectStage.cancelled,
      ConnectStatus.completed => ConnectStage.completed,
    };
  }

  /// Why [me] cannot send this invite again yet, or null if they can.
  String? askAgainBlock(String me, {DateTime? now}) {
    final time = now ?? DateTime.now();
    final name = otherName(me);
    return switch (stageFor(me, now: time)) {
      ConnectStage.answer => '$name already invited you here. Answer that one.',
      ConnectStage.waiting => 'You already asked. Waiting for $name to answer.',
      ConnectStage.going => 'You and $name already have a plan here.',
      ConnectStage.declined
          when updatedAt == null ||
              time.difference(updatedAt!) < askAgainAfter =>
        '$name can\'t make it this time. You can ask again in a week.',
      _ => null,
    };
  }

  @override
  List<Object?> get props => [
        id,
        restaurantName,
        restaurantPhotoUrl,
        proposedAt,
        note,
        status,
        awaitingId,
        updatedAt,
      ];
}

/// A friend asking to name you on a post from a shared visit.
class TagRequest extends Equatable {
  const TagRequest({
    required this.postId,
    required this.authorId,
    required this.authorName,
    required this.restaurantName,
    this.mediaUrl,
  });

  final String postId;
  final String authorId;
  final String authorName;
  final String restaurantName;
  final String? mediaUrl;

  @override
  List<Object?> get props => [postId, authorId, authorName, mediaUrl];
}
