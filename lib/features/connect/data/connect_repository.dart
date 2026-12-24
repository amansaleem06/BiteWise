import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:flutter/foundation.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/services/social_notification_writer.dart';
import '../../auth/domain/entities/app_user.dart';
import '../../messages/domain/entities/chat.dart';
import '../../messages/domain/repositories/chat_repository.dart';
import '../domain/connect_plan.dart';

/// Connect invites, plans and tag requests.
///
/// Firestore layout:
///   connects/{fromId_toId_restaurantId}  readable by the two people only
///   tagRequests/{postId}                 readable by the two people only
///   posts/{postId}.companionId           set by the friend once they agree
class ConnectRepository {
  ConnectRepository({
    required ChatRepository chats,
    FirebaseFirestore? firestore,
    fb.FirebaseAuth? auth,
    SocialNotificationWriter? notifications,
  })  : _chats = chats,
        _firestore = firestore ?? FirebaseFirestore.instance,
        _auth = auth ?? fb.FirebaseAuth.instance,
        _notifications = notifications ?? SocialNotificationWriter();

  final ChatRepository _chats;
  final FirebaseFirestore _firestore;
  final fb.FirebaseAuth _auth;
  final SocialNotificationWriter _notifications;

  static const companionFields = [
    'companionId',
    'companionName',
    'tableMembers',
  ];

  String get _uid {
    final uid = _auth.currentUser?.uid;
    if (uid == null) throw const AppException('Not signed in');
    return uid;
  }

  CollectionReference<Map<String, dynamic>> get _connects =>
      _firestore.collection('connects');
  CollectionReference<Map<String, dynamic>> get _tagRequests =>
      _firestore.collection('tagRequests');
  DocumentReference<Map<String, dynamic>> get _settings =>
      _firestore.doc('users/$_uid/private/connect');

  /// The viewer's latest plans, most recently changed first.
  Stream<List<ConnectPlan>> watchPlans() => _connects
      .where('members', arrayContains: _uid)
      .orderBy('updatedAt', descending: true)
      .limit(50)
      .snapshots()
      .map((snap) => snap.docs.map(_planFromDoc).toList());

  Stream<ConnectPlan?> watchPlan(String id) => _connects
      .doc(id)
      .snapshots()
      .map((doc) => doc.exists ? _planFromDoc(doc) : null);

  /// Sends the invite, then an alert and a card in the chat.
  Future<void> invite({
    required AppUser friend,
    required String restaurantId,
    required DateTime at,
    String note = '',
  }) async {
    final me = _uid;
    // The rules check these names against the same documents.
    final docs = await Future.wait([
      _firestore.doc('publicProfiles/$me').get(),
      _firestore.doc('publicProfiles/${friend.uid}').get(),
      _firestore.doc('restaurants/$restaurantId').get(),
    ]);
    if (docs.any((doc) => !doc.exists)) {
      throw const AppException(
        'This invite can\'t be sent right now. Please try again later.',
      );
    }
    final [mine, theirs, place] = docs;
    final placeName = place['name'] as String;
    final photo =
        place.data()?['coverUrl'] as String? ?? place.data()?['logoUrl'];
    final id = ConnectPlan.idFor(me, friend.uid, restaurantId);
    try {
      await _connects.doc(id).set({
        'members': [me, friend.uid],
        'fromId': me,
        'fromName': mine['displayName'],
        'toId': friend.uid,
        'toName': theirs['displayName'],
        'restaurantId': restaurantId,
        'restaurantName': placeName,
        'restaurantPhotoUrl': photo,
        'proposedAt': Timestamp.fromDate(at),
        'note': note.trim(),
        'status': ConnectStatus.pending.name,
        'awaitingId': friend.uid,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } on FirebaseException catch (e) {
      if (e.code != 'permission-denied') rethrow;
      throw AppException(
        '${friend.displayName} can\'t be invited right now.',
        code: e.code,
      );
    }
    await _alert(friend.uid, id, 'invited you to $placeName');
    try {
      await _chats.sendConnectInvite(
        Chat.idFor(me, friend.uid),
        connectId: id,
        // Older app versions show this line instead of the card.
        text: 'Let\'s go to $placeName together! Update TasteBump to answer.',
        peer: ChatPeer(
          uid: friend.uid,
          name: friend.displayName,
          photoUrl: friend.photoUrl,
        ),
      );
    } catch (e) {
      // The friend may have new chats closed. They still get the alert.
      debugPrint('Connect chat card not sent: $e');
    }
  }

  Future<void> accept(ConnectPlan plan) => _change(
        plan,
        {'status': ConnectStatus.accepted.name},
        alert: 'is in for ${plan.restaurantName}',
      );

  Future<void> decline(ConnectPlan plan) => _change(
        plan,
        {'status': ConnectStatus.declined.name},
        alert: 'can\'t make it to ${plan.restaurantName} this time',
      );

  Future<void> suggestTime(ConnectPlan plan, DateTime at) => _change(
        plan,
        {
          'proposedAt': Timestamp.fromDate(at),
          'awaitingId': plan.otherId(_uid),
        },
        alert: 'suggested another time for ${plan.restaurantName}',
      );

  /// [quietly] is for a visit that did not happen, where no alert is needed.
  Future<void> cancel(ConnectPlan plan, {bool quietly = false}) => _change(
        plan,
        {'status': ConnectStatus.cancelled.name},
        alert: quietly ? null : 'cancelled the plan for ${plan.restaurantName}',
      );

  Future<void> _change(
    ConnectPlan plan,
    Map<String, dynamic> changes, {
    String? alert,
  }) async {
    await _connects.doc(plan.id).update({
      ...changes,
      'updatedAt': FieldValue.serverTimestamp(),
    });
    if (alert != null) await _alert(plan.otherId(_uid), plan.id, alert);
  }

  /// Posts waiting for the viewer to agree to be named.
  Stream<List<TagRequest>> watchTagRequests() => _tagRequests
      .where('companionId', isEqualTo: _uid)
      .where('status', isEqualTo: 'pending')
      .limit(20)
      .snapshots()
      .map(
        (snap) => [
          for (final doc in snap.docs)
            TagRequest(
              postId: doc.id,
              authorId: (doc.data()['authorId'] as String?) ?? '',
              authorName: (doc.data()['authorName'] as String?) ?? '',
              restaurantName: (doc.data()['restaurantName'] as String?) ?? '',
              mediaUrl: doc.data()['mediaUrl'] as String?,
            ),
        ],
      );

  Future<void> answerTag(TagRequest request, {required bool approve}) async {
    final me = _uid;
    final requestRef = _tagRequests.doc(request.postId);
    if (!approve) {
      await requestRef.update({'status': 'declined'});
      return;
    }
    final post = _firestore.doc('posts/${request.postId}');
    if (!(await post.get()).exists) {
      await requestRef.update({'status': 'declined'});
      throw const AppException('This post was deleted.');
    }
    final profile = await _firestore.doc('publicProfiles/$me').get();
    final batch = _firestore.batch()
      ..update(requestRef, {'status': 'approved'})
      ..update(post, {
        'companionId': me,
        'companionName': profile['displayName'],
        'tableMembers': [request.authorId, me],
      });
    await batch.commit();
  }

  /// Takes the friend's name off a post. Either person may do this.
  Future<void> removeTag(String postId) =>
      _firestore.doc('posts/$postId').update({
        for (final field in companionFields) field: FieldValue.delete(),
      });

  Stream<bool> watchInvitesOpen() =>
      _settings.snapshots().map((doc) => doc.data()?['invites'] != 'none');

  Future<void> setInvitesOpen(bool open) =>
      _settings.set({'invites': open ? 'friends' : 'none'});

  /// Cancels plans with [uid] and separates shared posts, after a block.
  Future<void> partWays(String uid) async {
    final me = _uid;
    final posts = _firestore.collection('posts');
    final results = await Future.wait([
      _connects.where('members', arrayContains: me).get(),
      posts
          .where('authorId', isEqualTo: me)
          .where('companionId', isEqualTo: uid)
          .get(),
      posts
          .where('authorId', isEqualTo: uid)
          .where('companionId', isEqualTo: me)
          .get(),
      _tagRequests
          .where('companionId', isEqualTo: me)
          .where('authorId', isEqualTo: uid)
          .where('status', isEqualTo: 'pending')
          .get(),
    ]);
    final [plans, mine, theirs, requests] = results;
    await Future.wait([
      for (final plan in plans.docs.map(_planFromDoc))
        if (plan.otherId(me) == uid &&
            (plan.status == ConnectStatus.pending ||
                plan.status == ConnectStatus.accepted))
          cancel(plan, quietly: true),
      for (final post in [...mine.docs, ...theirs.docs]) removeTag(post.id),
      for (final request in requests.docs)
        request.reference.update({'status': 'declined'}),
    ]);
  }

  /// The change is already saved, so a failed alert must not look like a
  /// failed answer.
  Future<void> _alert(String uid, String connectId, String text) async {
    try {
      await _notifications.notify(
        recipientUid: uid,
        type: 'connect',
        connectId: connectId,
        text: text,
      );
    } catch (e) {
      debugPrint('Connect alert not sent: $e');
    }
  }

  ConnectPlan _planFromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data() ?? const <String, dynamic>{};
    return ConnectPlan(
      id: doc.id,
      fromId: (data['fromId'] as String?) ?? '',
      fromName: (data['fromName'] as String?) ?? '',
      toId: (data['toId'] as String?) ?? '',
      toName: (data['toName'] as String?) ?? '',
      restaurantId: (data['restaurantId'] as String?) ?? '',
      restaurantName: (data['restaurantName'] as String?) ?? '',
      restaurantPhotoUrl: data['restaurantPhotoUrl'] as String?,
      proposedAt:
          (data['proposedAt'] as Timestamp?)?.toDate() ?? DateTime(2000),
      note: (data['note'] as String?) ?? '',
      status: ConnectStatus.fromKey(data['status'] as String?),
      awaitingId: (data['awaitingId'] as String?) ?? '',
      updatedAt: (data['updatedAt'] as Timestamp?)?.toDate(),
    );
  }
}
