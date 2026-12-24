import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../core/errors/app_exception.dart';
import '../../../../core/services/media_upload_service.dart';
import '../../../../core/services/places_search_service.dart';
import '../../../../core/services/restaurant_page_voice.dart';
import '../../../../core/services/social_notification_writer.dart';
import '../../../../core/utils/locale_currency.dart';
import '../../../connect/domain/connect_plan.dart';
import '../../../feed/domain/entities/post.dart';
import '../../../restaurants/domain/entities/restaurant_ref.dart';
import '../../domain/repositories/create_post_repository.dart';

class FirebaseCreatePostRepository implements CreatePostRepository {
  FirebaseCreatePostRepository({
    FirebaseFirestore? firestore,
    fb.FirebaseAuth? auth,
    MediaUploadService? uploadService,
    SocialNotificationWriter? notifications,
  })  : _firestore = firestore ?? FirebaseFirestore.instance,
        _auth = auth ?? fb.FirebaseAuth.instance,
        _uploads = uploadService ?? MediaUploadService(),
        _notifications = notifications ?? SocialNotificationWriter();

  final FirebaseFirestore _firestore;
  final fb.FirebaseAuth _auth;
  final MediaUploadService _uploads;
  final SocialNotificationWriter _notifications;

  fb.User get _user {
    final user = _auth.currentUser;
    if (user == null) throw const AppException('Not signed in');
    return user;
  }

  @override
  Future<List<RestaurantRef>> searchRestaurants(String query) async {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return const [];
    final snap = await _firestore
        .collection('restaurants')
        .where('nameLower', isGreaterThanOrEqualTo: q)
        .where('nameLower', isLessThan: '$q\uf8ff')
        .limit(10)
        .get();
    return snap.docs
        .map(
          (d) => RestaurantRef(
            id: d.id,
            name: (d.data()['name'] as String?) ?? '',
            city: d.data()['city'] as String?,
          ),
        )
        .toList();
  }

  @override
  Future<RestaurantRef> createRestaurantStub(String name) async {
    final trimmed = name.trim();

    final doc = await _firestore.collection('restaurants').add({
      'name': trimmed,
      'nameLower': trimmed.toLowerCase(),
      'claimed': false,
      'claimStatus': 'unclaimed',
      'ownerId': null,
      'createdBy': _user.uid,
      'followerCount': 0,
      'postCount': 0,
      'ratingSum': 0,
      'ratingCount': 0,
      'createdAt': FieldValue.serverTimestamp(),
    });
    return RestaurantRef(id: doc.id, name: trimmed);
  }

  @override
  Future<RestaurantRef> upsertRestaurantFromPlace(PlaceSuggestion place) async {
    final name = place.name.trim().length > 80
        ? place.name.trim().substring(0, 80)
        : place.name.trim();
    if (name.length < 2) {
      throw const AppException('Restaurant name is too short');
    }

    final existing = await _firestore
        .collection('restaurants')
        .where('googlePlaceId', isEqualTo: place.placeId)
        .limit(1)
        .get();

    if (existing.docs.isNotEmpty) {
      final d = existing.docs.first;
      final data = d.data();
      return RestaurantRef(
        id: d.id,
        name: (data['name'] as String?) ?? name,
        city: (data['city'] as String?) ?? place.city,
      );
    }

    final hasCoords = place.latitude != null && place.longitude != null;
    final doc = await _firestore.collection('restaurants').add({
      'name': name,
      'nameLower': name.toLowerCase(),
      'googlePlaceId': place.placeId,
      if (place.address != null) 'address': place.address,
      if (place.phone != null) 'phone': place.phone,
      if (place.website != null) 'website': place.website,
      if (place.city != null) ...{
        'city': place.city,
        'cityLower': place.city!.toLowerCase(),
      },
      if (place.country != null) ...{
        'country': place.country,
        'countryLower': place.country!.toLowerCase(),
      },
      'claimed': false,
      'claimStatus': 'unclaimed',
      'ownerId': null,
      'createdBy': _user.uid,
      'followerCount': 0,
      'postCount': 0,
      'ratingSum': 0,
      'ratingCount': 0,
      if (hasCoords) ...{
        'location': GeoPoint(place.latitude!, place.longitude!),
        'hasLocation': true,
      },
      'createdAt': FieldValue.serverTimestamp(),
    });

    return RestaurantRef(
      id: doc.id,
      name: name,
      city: place.city,
    );
  }

  @override
  Future<void> publishPost({
    required List<XFile> images,
    RestaurantRef? restaurant,
    String? dishName,
    required String caption,
    double? rating,
    double? price,
    String? currencyCode,
    required List<String> tags,
    bool asRestaurantPage = false,
    PagePostKind pageKind = PagePostKind.plate,
    DateTime? expiresAt,
    ConnectPlan? plan,
    void Function(double progress)? onProgress,
  }) async {
    final user = _user;
    if (rating != null && restaurant == null) {
      throw const AppException('Tag a restaurant to publish a rating.');
    }

    final uploaded = await _uploads.uploadImages(
      uid: user.uid,
      files: images,
      onProgress: onProgress,
    );

    final restaurantId = restaurant?.id;
    RestaurantPageVoice? page;
    var postingAsPage = false;
    if (asRestaurantPage) {
      page = await RestaurantPageVoice.load(
        firestore: _firestore,
        auth: _auth,
      );
      postingAsPage = page != null;
      if (!postingAsPage && restaurantId != null && restaurantId.isNotEmpty) {
        final restSnap =
            await _firestore.collection('restaurants').doc(restaurantId).get();
        final data = restSnap.data();
        final ownerId = data?['ownerId'] as String?;
        final claimed = (data?['claimed'] as bool?) ?? false;
        final claimStatus = data?['claimStatus'] as String?;
        postingAsPage =
            ownerId == user.uid && (claimed || claimStatus == 'claimed');
        if (postingAsPage) {
          page = RestaurantPageVoice(
            id: restaurantId,
            name: (data?['name'] as String?)?.trim() ?? restaurant?.name ?? '',
            logoUrl: data?['logoUrl'] as String? ?? restaurant?.logoUrl,
          );
        }
      }
    }

    final taggedId = page?.id ?? restaurant?.id ?? '';
    final taggedName = page?.name ?? restaurant?.name ?? '';
    final post = _firestore.collection('posts').doc();
    final batch = _firestore.batch()
      ..set(post, {
        'authorId': user.uid,
        'authorName': postingAsPage
            ? (page?.name.isNotEmpty == true
                ? page!.name
                : (taggedName.isNotEmpty ? taggedName : user.displayName ?? ''))
            : (user.displayName ?? ''),
        'authorPhotoUrl': postingAsPage ? page?.logoUrl : user.photoURL,
        'restaurantId': taggedId,
        'restaurantName': taggedName,
        if (postingAsPage && taggedId.isNotEmpty) 'asRestaurantId': taggedId,
        if (postingAsPage) 'pageKind': pageKind.key,
        if (postingAsPage &&
            pageKind == PagePostKind.promo &&
            expiresAt != null)
          'expiresAt':
              Timestamp.fromDate(expiresAt.add(const Duration(days: 1))),
        if (!postingAsPage && taggedId.isNotEmpty) ...{
          'mentionApproved': false,
          'mentionHidden': false,
        },
        'dishId': null,
        'dishName':
            (dishName?.trim().isEmpty ?? true) ? null : dishName!.trim(),
        'caption': caption.trim(),
        'media': [
          for (final m in uploaded)
            {
              'url': m.url,
              'type': 'image',
              'aspectRatio': m.aspectRatio,
            },
        ],
        'rating': rating,
        'price': price,
        'currencyCode': (currencyCode != null && currencyCode.trim().isNotEmpty)
            ? currencyCode.trim().toUpperCase()
            : LocaleCurrency.code,
        'tags': tags,
        'likeCount': 0,
        'commentCount': 0,
        'shareCount': 0,
        'trendingScore': 0,
        'restaurantVerified': postingAsPage,
        'createdAt': FieldValue.serverTimestamp(),
      });
    if (plan != null) {
      final me = user.uid;
      batch
        ..set(_firestore.collection('tagRequests').doc(post.id), {
          'authorId': me,
          'authorName': me == plan.fromId ? plan.fromName : plan.toName,
          'companionId': plan.otherId(me),
          'connectId': plan.id,
          'restaurantName': plan.restaurantName,
          'mediaUrl': uploaded.first.url,
          'status': 'pending',
          'createdAt': FieldValue.serverTimestamp(),
        })
        ..update(_firestore.collection('connects').doc(plan.id), {
          'status': ConnectStatus.completed.name,
          'updatedAt': FieldValue.serverTimestamp(),
        });
    }
    await batch.commit();
    if (plan != null) {
      try {
        await _notifications.notify(
          recipientUid: plan.otherId(user.uid),
          type: 'connect',
          connectId: plan.id,
          postId: post.id,
          postMediaUrl: uploaded.first.url,
          text: 'wants to tag you at ${plan.restaurantName}',
        );
      } catch (e) {
        // The post is up and the request also waits on Same Table.
        debugPrint('Tag alert not sent: $e');
      }
    }
    // The server updates the restaurant's post and rating totals.
  }
}
