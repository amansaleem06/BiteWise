import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../safety/presentation/providers/safety_providers.dart';

import '../../../feed/data/models/post_model.dart';
import '../../../feed/domain/entities/post.dart';
import '../../../feed/presentation/providers/feed_providers.dart';
import '../../data/repositories/firestore_restaurant_repository.dart';
import '../../domain/entities/practice_restaurant.dart';
import '../../domain/entities/restaurant.dart';
import '../../domain/repositories/restaurant_repository.dart';
import 'practice_restaurant_provider.dart';

final restaurantRepositoryProvider = Provider<RestaurantRepository>(
  (ref) => FirestoreRestaurantRepository(),
);

/// Restaurant profile with optimistic follow/unfollow.
class RestaurantController
    extends AutoDisposeFamilyAsyncNotifier<Restaurant, String> {
  RestaurantRepository get _repo => ref.read(restaurantRepositoryProvider);

  @override
  Future<Restaurant> build(String restaurantId) async {
    if (restaurantId == practiceRestaurantId) {
      return (await ref.watch(practiceRestaurantProvider.future)).restaurant;
    }
    return _repo.getById(restaurantId);
  }

  Future<void> updatePage({
    required String description,
    required String website,
    required String phone,
    required String menuNotes,
    String? logoUrl,
    String? coverUrl,
  }) async {
    await _repo.updatePage(
      restaurantId: arg,
      description: description,
      website: website,
      phone: phone,
      menuNotes: menuNotes,
      logoUrl: logoUrl,
      coverUrl: coverUrl,
    );
    ref.invalidateSelf();
  }

  Future<void> toggleFollow() async {
    final current = state.valueOrNull;
    if (current == null) return;

    final next = current.copyWith(
      isFollowedByMe: !current.isFollowedByMe,
      followerCount: current.followerCount + (current.isFollowedByMe ? -1 : 1),
    );
    state = AsyncData(next);
    try {
      await _repo.setFollowing(arg, following: next.isFollowedByMe);
    } catch (_) {
      state = AsyncData(current); // roll back
    }
  }

  Future<void> setGuestFeedMode(GuestFeedMode mode) async {
    final current = state.valueOrNull;
    if (current != null) {
      state = AsyncData(current.copyWith(guestFeedMode: mode));
    }
    try {
      if (arg == practiceRestaurantId) {
        await ref
            .read(practiceRestaurantStoreProvider)
            ?.save({'guestFeedMode': mode.name});
        return;
      }
      await _repo.setGuestFeedMode(arg, mode);
    } catch (_) {
      if (current != null) state = AsyncData(current);
      rethrow;
    }
  }
}

final restaurantControllerProvider = AsyncNotifierProvider.autoDispose
    .family<RestaurantController, Restaurant, String>(RestaurantController.new);

/// Paginated posts for a restaurant (same FeedState machinery as Home).
class RestaurantPostsController
    extends AutoDisposeFamilyAsyncNotifier<FeedState, String> {
  RestaurantRepository get _repo => ref.read(restaurantRepositoryProvider);

  @override
  Future<FeedState> build(String restaurantId) async {
    if (restaurantId == practiceRestaurantId) {
      final practice = await ref.watch(practiceRestaurantProvider.future);
      return FeedState(
        posts: [...practice.pagePosts, ...practice.taggedPosts],
        hasMore: false,
      );
    }
    await ref.watch(blockedUserIdsProvider.future);
    final page = await _repo.fetchPosts(restaurantId);
    return FeedState(
      posts: page.posts,
      cursor: page.cursor,
      hasMore: page.hasMore,
    );
  }

  Future<void> loadMore() async {
    final current = state.valueOrNull;
    if (current == null || !current.hasMore || current.isLoadingMore) return;
    state = AsyncData(current.copyWith(isLoadingMore: true));
    try {
      final page = await _repo.fetchPosts(arg, cursor: current.cursor);
      state = AsyncData(
        current.copyWith(
          posts: [...current.posts, ...page.posts],
          cursor: page.cursor,
          hasMore: page.hasMore,
          isLoadingMore: false,
        ),
      );
    } catch (_) {
      state = AsyncData(current.copyWith(isLoadingMore: false));
    }
  }
}

final restaurantPostsProvider = AsyncNotifierProvider.autoDispose
    .family<RestaurantPostsController, FeedState, String>(
  RestaurantPostsController.new,
);

/// Menu updates or offers published by the restaurant page itself, newest
/// first. Offers past their expiry date are left out.
final restaurantPageKindPostsProvider = FutureProvider.autoDispose
    .family<List<Post>, ({String id, PagePostKind kind})>((ref, args) async {
  if (args.id == practiceRestaurantId) {
    final practice = await ref.watch(practiceRestaurantProvider.future);
    final now = DateTime.now();
    return practice.pagePosts
        .where((post) => post.pageKind == args.kind)
        .where((post) => post.expiresAt?.isAfter(now) ?? true)
        .toList();
  }
  final snap = await FirebaseFirestore.instance
      .collection('posts')
      .where('asRestaurantId', isEqualTo: args.id)
      .where('pageKind', isEqualTo: args.kind.key)
      .limit(100)
      .get();
  final now = DateTime.now();
  return snap.docs
      .where((doc) => doc.data()['moderationHidden'] != true)
      .map(PostModel.fromDoc)
      .where((post) => post.expiresAt?.isAfter(now) ?? true)
      .toList()
    ..sort(
      (a, b) => (b.createdAt ?? now).compareTo(a.createdAt ?? now),
    );
});

/// The restaurant's public reply to one review. Null when there is none.
final reviewResponseProvider = StreamProvider.autoDispose
    .family<String?, ({String restaurantId, String postId})>(
  (ref, args) {
    if (args.restaurantId == practiceRestaurantId) {
      return Stream.value(
        ref.watch(practiceRestaurantProvider).valueOrNull?.replyTo(args.postId),
      );
    }
    return reviewResponseDoc(args.restaurantId, args.postId)
        .snapshots()
        .map((doc) => doc.data()?['response'] as String?);
  },
);

DocumentReference<Map<String, dynamic>> reviewResponseDoc(
  String restaurantId,
  String postId,
) =>
    FirebaseFirestore.instance
        .collection('restaurants')
        .doc(restaurantId)
        .collection('reviewResponses')
        .doc(postId);
