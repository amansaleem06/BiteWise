import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/services/media_upload_service.dart';
import '../../feed/domain/entities/post.dart';

/// Saves the practice page in the owner's private area, which nobody else can
/// read and which is deleted with the account.
class PracticeRestaurantStore {
  PracticeRestaurantStore(
    this._uid, {
    FirebaseFirestore? firestore,
    MediaUploadService? uploads,
  })  : _firestore = firestore ?? FirebaseFirestore.instance,
        _uploads = uploads;

  final String _uid;
  final FirebaseFirestore _firestore;
  final MediaUploadService? _uploads;

  DocumentReference<Map<String, dynamic>> get _doc => _firestore
      .collection('users')
      .doc(_uid)
      .collection('private')
      .doc('practiceRestaurant');

  Stream<Map<String, dynamic>> watch() =>
      _doc.snapshots().map((doc) => doc.data() ?? const {});

  /// Merges [changes], so other saved details are kept.
  Future<void> save(Map<String, dynamic> changes) =>
      _doc.set(changes, SetOptions(merge: true));

  Future<void> answerBooking(String id, {required bool accept}) => save({
        'bookings': {id: accept ? 'confirmed' : 'rejected'},
      });

  Future<void> resetBookings() => save({'bookings': FieldValue.delete()});

  Future<void> replyToReview(String id, String reply) => save({
        'replies': {id: reply},
      });

  Future<void> moderateTag(String id, {required bool show}) => save({
        'tags': {id: show ? 'show' : 'hide'},
      });

  Future<void> addPost({
    required List<XFile> images,
    required String caption,
    String? dishName,
    PagePostKind pageKind = PagePostKind.plate,
    DateTime? expiresAt,
    void Function(double progress)? onProgress,
  }) async {
    final photos = await (_uploads ?? MediaUploadService()).uploadImages(
      uid: _uid,
      files: images,
      onProgress: onProgress,
    );
    final dish = dishName?.trim() ?? '';
    await save({
      'posts': FieldValue.arrayUnion([
        {
          'id': 'practice-post-${DateTime.now().microsecondsSinceEpoch}',
          'caption': caption.trim(),
          if (dish.isNotEmpty) 'dishName': dish,
          'pageKind': pageKind.key,
          'photos': [for (final photo in photos) photo.url],
          'createdAt': Timestamp.now(),
          if (pageKind == PagePostKind.promo && expiresAt != null)
            'expiresAt':
                Timestamp.fromDate(expiresAt.add(const Duration(days: 1))),
        },
      ]),
    });
  }

  Future<void> deletePost(String id) => _firestore.runTransaction((tx) async {
        final posts = (await tx.get(_doc)).data()?['posts'] as List? ?? [];
        tx.update(_doc, {
          'posts': [
            for (final post in posts)
              if (post is! Map || post['id'] != id) post,
          ],
        });
      });
}
