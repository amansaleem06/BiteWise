import '../../../../core/services/content_visibility.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../../../auth/data/models/user_model.dart';
import '../../../auth/domain/entities/app_user.dart';
import '../../../feed/data/models/post_model.dart';
import '../../../feed/domain/entities/post.dart';
import '../../../restaurants/data/models/restaurant_model.dart';
import '../../../restaurants/domain/entities/restaurant.dart';
import '../../domain/repositories/explore_repository.dart';
import '../../domain/services/map_clusterer.dart';
import '../../domain/services/trending_ranker.dart';

class FirestoreExploreRepository implements ExploreRepository {
  FirestoreExploreRepository({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  @override
  Stream<List<Post>> watchTrendingPosts({int limit = 30}) {
    // A wider newest-first candidate set keeps reads bounded while allowing
    // the ranker to compare recent content using live engagement counts.
    return _firestore
        .collection('posts')
        .orderBy('createdAt', descending: true)
        .limit(200)
        .snapshots()
        .asyncMap((snap) async {
      final visibility = await ContentVisibility.load(_firestore);
      final visible = snap.docs
          .where(visibility.allows)
          .map(PostModel.fromDoc)
          .toList();
      final suspended = await _suspendedAuthorIds(visible);
      final ranked = TrendingRanker.rank(
        visible.where((post) => !suspended.contains(post.authorId)),
        now: DateTime.now(),
      );
      if (kDebugMode) {
        debugPrint(
          '[Trending]\n${ranked.take(limit).map(TrendingRanker.explain).join('\n')}',
        );
      }
      return ranked.take(limit).map((item) => item.post).toList();
    });
  }

  Future<Set<String>> _suspendedAuthorIds(List<Post> posts) async {
    final ids = posts.map((post) => post.authorId).where((id) => id.isNotEmpty).toSet();
    if (ids.isEmpty) return const {};
    final suspended = <String>{};
    final list = ids.toList();
    for (var i = 0; i < list.length; i += 30) {
      final end = i + 30 < list.length ? i + 30 : list.length;
      final chunk = list.sublist(i, end);
      final profiles = await _firestore
          .collection('publicProfiles')
          .where(FieldPath.documentId, whereIn: chunk)
          .get();
      for (final profile in profiles.docs) {
        if (profile.data()['suspended'] == true) suspended.add(profile.id);
      }
    }
    return suspended;
  }

  @override
  Future<List<Restaurant>> fetchTopRatedRestaurants({int limit = 20}) async {
    // Prefer denormalized ratingAvg (written on publish / by Cloud Functions).
    try {
      final snap = await _firestore
          .collection('restaurants')
          .where('ratingAvg', isGreaterThan: 0)
          .orderBy('ratingAvg', descending: true)
          .limit(limit)
          .get();
      if (snap.docs.isNotEmpty) {
        return snap.docs.map(RestaurantModel.fromDoc).toList();
      }
    } catch (_) {
      // Fall through — field/index may be missing on older docs.
    }

    try {
      final snap = await _firestore
          .collection('restaurants')
          .where('ratingCount', isGreaterThan: 0)
          .orderBy('ratingCount', descending: true)
          .limit(limit * 3)
          .get();
      final ranked = snap.docs.map(RestaurantModel.fromDoc).toList()
        ..sort((a, b) {
          final ar = a.averageRating ?? 0;
          final br = b.averageRating ?? 0;
          final byAvg = br.compareTo(ar);
          if (byAvg != 0) return byAvg;
          return b.ratingCount.compareTo(a.ratingCount);
        });
      if (ranked.isNotEmpty) return ranked.take(limit).toList();
    } catch (_) {
      // Fall through to post-derived ranking.
    }

    // Last resort: aggregate from rated posts so Top Rated isn't empty when
    // restaurant docs never got ratingSum/ratingCount/ratingAvg backfilled.
    return _topRatedFromPosts(limit: limit);
  }

  @override
  Future<List<Restaurant>> fetchRankedRestaurants({
    required RankingPeriod period,
    int limit = 15,
  }) {
    return _topRatedFromPosts(
      limit: limit,
      cutoff: DateTime.now().subtract(period.window),
    );
  }

  Future<List<Restaurant>> _topRatedFromPosts({
    required int limit,
    DateTime? cutoff,
  }) async {
    QuerySnapshot<Map<String, dynamic>> snap;
    try {
      snap = await _firestore
          .collection('posts')
          .where('rating', isGreaterThan: 0)
          .orderBy('rating', descending: true)
          .limit(250)
          .get();
    } catch (_) {
      snap = await _firestore.collection('posts').limit(250).get();
    }

    final sums = <String, double>{};
    final counts = <String, int>{};
    final names = <String, String>{};

    for (final doc in snap.docs) {
      final data = doc.data();
      if (cutoff != null) {
        final created = (data['createdAt'] as Timestamp?)?.toDate();
        if (created == null || created.isBefore(cutoff)) continue;
      }
      final restaurantId = (data['restaurantId'] as String?)?.trim() ?? '';
      final rating = (data['rating'] as num?)?.toDouble();
      if (restaurantId.isEmpty || rating == null || rating <= 0) continue;
      sums[restaurantId] = (sums[restaurantId] ?? 0) + rating;
      counts[restaurantId] = (counts[restaurantId] ?? 0) + 1;
      final name = (data['restaurantName'] as String?)?.trim();
      if (name != null && name.isNotEmpty) {
        names[restaurantId] = name;
      }
    }

    if (counts.isEmpty) return const [];

    // Bayesian average so a single 5★ cannot outrank a well-reviewed 4.7.
    const priorWeight = 6.0;
    const priorMean = 4.0;
    double score(String id) {
      final sum = sums[id] ?? 0;
      final count = counts[id] ?? 0;
      return (sum + priorWeight * priorMean) / (count + priorWeight);
    }

    final rankedIds = counts.keys.toList()
      ..sort((a, b) {
        final byScore = score(b).compareTo(score(a));
        if (byScore != 0) return byScore;
        return (counts[b] ?? 0).compareTo(counts[a] ?? 0);
      });

    final take = rankedIds.take(limit).toList(growable: false);
    final restaurantSnaps = await Future.wait(
      take.map((id) => _firestore.collection('restaurants').doc(id).get()),
    );

    final byId = <String, Restaurant>{};
    for (final doc in restaurantSnaps) {
      if (!doc.exists) continue;
      byId[doc.id] = RestaurantModel.fromDoc(doc);
    }

    return [
      for (final id in take)
        if (byId.containsKey(id))
          Restaurant(
            id: id,
            name: byId[id]!.name,
            description: byId[id]!.description,
            coverUrl: byId[id]!.coverUrl,
            logoUrl: byId[id]!.logoUrl,
            city: byId[id]!.city,
            address: byId[id]!.address,
            phone: byId[id]!.phone,
            website: byId[id]!.website,
            cuisines: byId[id]!.cuisines,
            priceLevel: byId[id]!.priceLevel,
            claimed: byId[id]!.claimed,
            claimStatus: byId[id]!.claimStatus,
            ownerId: byId[id]!.ownerId,
            googlePlaceId: byId[id]!.googlePlaceId,
            followerCount: byId[id]!.followerCount,
            postCount: byId[id]!.postCount,
            ratingSum: sums[id] ?? byId[id]!.ratingSum,
            ratingCount: counts[id] ?? byId[id]!.ratingCount,
            openingHours: byId[id]!.openingHours,
            latitude: byId[id]!.latitude,
            longitude: byId[id]!.longitude,
          )
        else
          Restaurant(
            id: id,
            name: names[id] ?? 'Restaurant',
            ratingSum: sums[id] ?? 0,
            ratingCount: counts[id] ?? 0,
          ),
    ];
  }

  @override
  Future<List<AppUser>> searchUsers(String query, {int limit = 15}) async {
    var q = query.trim().toLowerCase();
    if (q.startsWith('@')) q = q.substring(1);
    if (q.isEmpty) return const [];

    final users = _firestore.collection('publicProfiles');
    final byId = <String, AppUser>{};
    final visibility = await ContentVisibility.load(_firestore);

    Future<void> addPrefix(String field) async {
      try {
        final snap = await users
            .where(field, isGreaterThanOrEqualTo: q)
            .where(field, isLessThan: '$q')
            .limit(limit)
            .get();
        for (final doc in snap.docs) {
          if (visibility.allows(doc)) byId[doc.id] = UserModel.fromDoc(doc);
        }
      } catch (_) {
        // A missing index or older docs without the field must not
        // hide people matches from the other fields.
      }
    }

    await Future.wait([
      addPrefix('displayNameLower'),
      addPrefix('username'),
      addPrefix('usernameLower'),
    ]);
    return byId.values.take(limit).toList();
  }

  @override
  Future<List<Restaurant>> searchRestaurants(
    String query, {
    int limit = 15,
  }) async {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return const [];
    final snap = await _firestore
        .collection('restaurants')
        .where('nameLower', isGreaterThanOrEqualTo: q)
        .where('nameLower', isLessThan: '$q')
        .limit(limit)
        .get();
    return snap.docs.map(RestaurantModel.fromDoc).toList();
  }

  @override
  Future<List<Restaurant>> fetchNearbyRestaurants({
    required double latitude,
    required double longitude,
    int limit = 50,
  }) async {
    final snap = await _firestore
        .collection('restaurants')
        .where('hasLocation', isEqualTo: true)
        .limit(200)
        .get();

    double squaredDistance(Restaurant r) {
      final dLat = (r.latitude ?? 0) - latitude;
      final dLng = (r.longitude ?? 0) - longitude;
      return dLat * dLat + dLng * dLng;
    }

    final restaurants = snap.docs
        .map(RestaurantModel.fromDoc)
        .where((r) => r.hasLocation)
        .toList()
      ..sort((a, b) => squaredDistance(a).compareTo(squaredDistance(b)));
    return restaurants.take(limit).toList();
  }

  @override
  Future<({List<Restaurant> restaurants, bool complete})>
      fetchRestaurantsInArea(MapArea area, {int limit = 500}) async {
    // Points sort by latitude first, so this reads one horizontal band using
    // the index Firestore already keeps, then trims it to the visible width.
    final snap = await _firestore
        .collection('restaurants')
        .where(
          'location',
          isGreaterThanOrEqualTo: GeoPoint(area.south, -180),
          isLessThanOrEqualTo: GeoPoint(area.north, 180),
        )
        .limit(limit)
        .get();
    return (
      restaurants: snap.docs
          .map(RestaurantModel.fromDoc)
          .where((r) => r.hasLocation && area.contains(r.latitude!, r.longitude!))
          .toList(),
      complete: snap.docs.length < limit,
    );
  }

  @override
  Future<String?> fetchMapPhotoUrl(Restaurant restaurant) async {
    final snap = await _firestore
        .collection('posts')
        .where('restaurantId', isEqualTo: restaurant.id)
        .orderBy('createdAt', descending: true)
        .limit(5)
        .get();
    if (snap.docs.isEmpty) return null;
    final visibility = await ContentVisibility.load(_firestore);
    final posts =
        snap.docs.where(visibility.allows).map(PostModel.fromDoc).toList();
    final suspended = await _suspendedAuthorIds(posts);
    for (final post in posts) {
      if (suspended.contains(post.authorId)) continue;
      final public = post.postedAsRestaurant ||
          post.visibleOnMentions(
            approvalRequired:
                restaurant.guestFeedMode == GuestFeedMode.approved,
            viewerIsOwner: false,
          );
      if (!public) continue;
      for (final media in post.media) {
        final url =
            media.type == MediaType.image ? media.url : media.thumbnailUrl;
        if (url != null && url.isNotEmpty) return url;
      }
    }
    return null;
  }

  @override
  Future<List<Post>> searchByTag(String tag, {int limit = 30}) async {
    final t = tag.trim().toLowerCase().replaceFirst('#', '');
    if (t.isEmpty) return const [];
    final snap = await _firestore
        .collection('posts')
        .where('tags', arrayContains: t)
        .orderBy('createdAt', descending: true)
        .limit(limit)
        .get();
    return snap.docs.map(PostModel.fromDoc).toList();
  }
}
