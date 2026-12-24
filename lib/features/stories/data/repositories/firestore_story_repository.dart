import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:image_picker/image_picker.dart';

import '../../../../core/errors/app_exception.dart';
import '../../../../core/services/media_upload_service.dart';
import '../../domain/entities/story.dart';
import '../../domain/repositories/story_repository.dart';

class FirestoreStoryRepository implements StoryRepository {
  FirestoreStoryRepository({
    FirebaseFirestore? firestore,
    fb.FirebaseAuth? auth,
    MediaUploadService? uploads,
  })  : _firestore = firestore ?? FirebaseFirestore.instance,
        _auth = auth ?? fb.FirebaseAuth.instance,
        _uploads = uploads ?? MediaUploadService();

  final FirebaseFirestore _firestore;
  final fb.FirebaseAuth _auth;
  final MediaUploadService _uploads;

  CollectionReference<Map<String, dynamic>> get _stories =>
      _firestore.collection('stories');

  fb.User get _user {
    final user = _auth.currentUser;
    if (user == null) throw const AppException('Not signed in');
    return user;
  }

  String get _uid => _user.uid;

  CollectionReference<Map<String, dynamic>> _likes(String storyId) =>
      _stories.doc(storyId).collection('likes');

  CollectionReference<Map<String, dynamic>> _comments(String storyId) =>
      _stories.doc(storyId).collection('comments');

  @override
  Stream<List<StoryRing>> watchRings() {
    final uid = _uid;
    final users = _firestore.collection('users');
    late StreamController<List<StoryRing>> controller;
    Set<String>? following;
    Set<String>? followers;
    final queries =
        <String, StreamSubscription<QuerySnapshot<Map<String, dynamic>>>>{};
    final snapshots = <String, QuerySnapshot<Map<String, dynamic>>>{};
    final relationships =
        <StreamSubscription<QuerySnapshot<Map<String, dynamic>>>>[];
    var closed = false;

    void emit() {
      if (closed) return;
      final docs = <String, QueryDocumentSnapshot<Map<String, dynamic>>>{};
      for (final snapshot in snapshots.values) {
        for (final doc in snapshot.docs) {
          docs[doc.id] = doc;
        }
      }
      controller.add(_ringsFrom(docs.values));
    }

    void subscribe(String key, Query<Map<String, dynamic>> query) {
      late StreamSubscription<QuerySnapshot<Map<String, dynamic>>> subscription;
      subscription = query.snapshots().listen((snapshot) {
        if (closed || queries[key] != subscription) return;
        snapshots[key] = snapshot;
        emit();
      }, onError: (Object error, StackTrace stack) {
        if (closed || queries[key] != subscription) return;
        snapshots.remove(key);
        emit();
        if (error is! FirebaseException || error.code != 'permission-denied') {
          controller.addError(error, stack);
        }
      },);
      queries[key] = subscription;
    }

    void syncFriends() {
      if (closed || following == null || followers == null) return;
      final allowed = {uid, ...following!.intersection(followers!)};
      for (final key in queries.keys.toList()) {
        if (key == 'business' || allowed.contains(key)) continue;
        unawaited(queries.remove(key)!.cancel());
        snapshots.remove(key);
      }
      emit();
      for (final author in allowed) {
        if (queries.containsKey(author)) continue;
        subscribe(
            author,
            _stories
                .where('authorId', isEqualTo: author)
                .where('expiresAt', isGreaterThan: Timestamp.now())
                .orderBy('expiresAt', descending: true)
                .limit(80),);
      }
    }

    controller = StreamController<List<StoryRing>>(onListen: () {
      subscribe(
          uid,
          _stories
              .where('authorId', isEqualTo: uid)
              .where('expiresAt', isGreaterThan: Timestamp.now())
              .orderBy('expiresAt', descending: true)
              .limit(80),);
      subscribe(
          'business',
          _stories
              .where('asRestaurantId', isGreaterThan: '')
              .where('expiresAt', isGreaterThan: Timestamp.now())
              .orderBy('expiresAt', descending: true)
              .orderBy('asRestaurantId')
              .limit(80),);
      relationships.add(
          users.doc(uid).collection('following').snapshots().listen((snapshot) {
        following = snapshot.docs.map((doc) => doc.id).toSet();
        syncFriends();
      }, onError: controller.addError,),);
      relationships.add(
          users.doc(uid).collection('followers').snapshots().listen((snapshot) {
        followers = snapshot.docs.map((doc) => doc.id).toSet();
        syncFriends();
      }, onError: controller.addError,),);
    }, onCancel: () async {
      closed = true;
      await Future.wait([
        for (final subscription in queries.values) subscription.cancel(),
        for (final subscription in relationships) subscription.cancel(),
      ]);
    },);
    return controller.stream;
  }

  String _ringKey(Story story) => story.postedAsRestaurant
      ? 'r:${story.asRestaurantId}'
      : 'u:${story.authorId}';

  List<StoryRing> _ringsFrom(
      Iterable<QueryDocumentSnapshot<Map<String, dynamic>>> docs,) {
    final byRing = <String, List<Story>>{};
    final meta = <String, Story>{};
    for (final doc in docs) {
      if (doc.data()['moderationHidden'] == true) continue;
      final story = _fromDoc(doc);
      if (!story.isLive) continue;
      final key = _ringKey(story);
      byRing.putIfAbsent(key, () => []).add(story);
      meta.putIfAbsent(key, () => story);
    }
    final rings = byRing.entries.map((e) {
      final stories = [...e.value]..sort(
          (a, b) =>
              (a.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0)).compareTo(
            b.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0),
          ),
        );
      final head = meta[e.key]!;
      return StoryRing(
        authorId: head.authorId,
        authorName: head.authorName,
        authorPhotoUrl: head.authorPhotoUrl,
        asRestaurantId: head.asRestaurantId,
        stories: stories,
      );
    }).toList()
      ..sort((a, b) {
        final at = a.latestAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        final bt = b.latestAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        return bt.compareTo(at);
      });
    return rings;
  }

  Story _fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data() ?? const <String, dynamic>{};
    return Story(
      id: doc.id,
      authorId: (data['authorId'] as String?) ?? '',
      authorName: (data['authorName'] as String?) ?? '',
      authorPhotoUrl: data['authorPhotoUrl'] as String?,
      asRestaurantId: data['asRestaurantId'] as String?,
      mediaUrl: (data['mediaUrl'] as String?) ?? '',
      likeCount: (data['likeCount'] as num?)?.toInt() ?? 0,
      commentCount: (data['commentCount'] as num?)?.toInt() ?? 0,
      createdAt: (data['createdAt'] as Timestamp?)?.toDate(),
      expiresAt: (data['expiresAt'] as Timestamp?)?.toDate(),
    );
  }

  @override
  Future<void> publish(XFile image, {bool asRestaurant = false}) async {
    final user = _user;
    final storyRef = _stories.doc();
    final now = DateTime.now();

    var authorName = user.displayName ?? '';
    String? authorPhotoUrl = user.photoURL;
    String? asRestaurantId;
    if (asRestaurant) {
      final userSnap = await _firestore.collection('users').doc(user.uid).get();
      final owned = userSnap.data()?['ownedRestaurantId'] as String?;
      if (owned != null && owned.isNotEmpty) {
        final rest =
            await _firestore.collection('restaurants').doc(owned).get();
        final data = rest.data();
        final pageName = (data?['name'] as String?)?.trim();
        if (pageName != null && pageName.isNotEmpty) {
          authorName = pageName;
        }
        authorPhotoUrl = data?['logoUrl'] as String? ?? authorPhotoUrl;
        asRestaurantId = owned;
      }
    }

    final url = await _uploads.uploadStoryImage(
      uid: user.uid,
      file: image,
      storyId: storyRef.id,
      asRestaurantId: asRestaurantId,
    );
    await storyRef.set({
      'authorId': user.uid,
      'authorName': authorName,
      'authorPhotoUrl': authorPhotoUrl,
      'mediaUrl': url,
      'likeCount': 0,
      'commentCount': 0,
      if (asRestaurantId != null) 'asRestaurantId': asRestaurantId,
      'createdAt': FieldValue.serverTimestamp(),
      'expiresAt': Timestamp.fromDate(now.add(const Duration(hours: 24))),
    });
  }

  @override
  Future<void> delete(String storyId) async {
    await _stories.doc(storyId).delete();
  }

  @override
  Future<bool> isLiked(String storyId) async {
    final snap = await _likes(storyId).doc(_uid).get();
    return snap.exists;
  }

  @override
  Future<void> setLiked(String storyId, {required bool liked}) async {
    final likeRef = _likes(storyId).doc(_uid);
    final storyRef = _stories.doc(storyId);
    final batch = _firestore.batch();
    if (liked) {
      batch.set(likeRef, {'createdAt': FieldValue.serverTimestamp()});
      batch.update(storyRef, {'likeCount': FieldValue.increment(1)});
    } else {
      batch.delete(likeRef);
      batch.update(storyRef, {'likeCount': FieldValue.increment(-1)});
    }
    await batch.commit();
  }

  @override
  Stream<List<StoryComment>> watchComments(String storyId) {
    return _comments(storyId)
        .orderBy('createdAt', descending: false)
        .limit(80)
        .snapshots()
        .map(
          (snap) => snap.docs
              .where((doc) => doc.data()['moderationHidden'] != true)
              .map(_commentFromDoc)
              .toList(),
        );
  }

  @override
  Future<void> addComment(String storyId, String text) async {
    final user = _user;
    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      throw const AppException('Comment cannot be empty');
    }
    if (trimmed.length > 280) {
      throw const AppException('Keep comments under 280 characters');
    }

    var authorName = user.displayName ?? '';
    String? authorPhotoUrl = user.photoURL;
    final storySnap = await _stories.doc(storyId).get();
    final story = storySnap.data();
    final asRestaurantId = story?['asRestaurantId'] as String?;
    if (asRestaurantId != null &&
        asRestaurantId.isNotEmpty &&
        story?['authorId'] == user.uid) {
      final rest =
          await _firestore.collection('restaurants').doc(asRestaurantId).get();
      final pageName = (rest.data()?['name'] as String?)?.trim();
      if (pageName != null && pageName.isNotEmpty) authorName = pageName;
      authorPhotoUrl = rest.data()?['logoUrl'] as String? ?? authorPhotoUrl;
    }

    final commentRef = _comments(storyId).doc();
    final batch = _firestore.batch()
      ..set(commentRef, {
        'authorId': user.uid,
        'authorName': authorName,
        'authorPhotoUrl': authorPhotoUrl,
        'text': trimmed,
        'createdAt': FieldValue.serverTimestamp(),
      })
      ..update(_stories.doc(storyId), {
        'commentCount': FieldValue.increment(1),
      });
    await batch.commit();
  }

  StoryComment _commentFromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data() ?? const <String, dynamic>{};
    return StoryComment(
      id: doc.id,
      authorId: (data['authorId'] as String?) ?? '',
      authorName: (data['authorName'] as String?) ?? '',
      authorPhotoUrl: data['authorPhotoUrl'] as String?,
      text: (data['text'] as String?) ?? '',
      createdAt: (data['createdAt'] as Timestamp?)?.toDate(),
    );
  }
}
