import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../auth/domain/entities/app_user.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../../feed/presentation/providers/feed_providers.dart';
import '../../../messages/presentation/providers/chat_providers.dart';
import '../../../profile/domain/repositories/user_repository.dart';
import '../../../profile/presentation/providers/profile_providers.dart';
import '../../../safety/presentation/providers/safety_providers.dart';
import '../../data/connect_repository.dart';
import '../../domain/connect_plan.dart';

final connectRepositoryProvider = Provider<ConnectRepository>(
  (ref) => ConnectRepository(chats: ref.read(chatRepositoryProvider)),
);

/// Connect is for personal accounts; restaurants cannot send invites.
final canConnectProvider = Provider<bool>((ref) {
  final me = ref.watch(currentUserProvider);
  return me != null && !me.isBusiness;
});

final connectPlansProvider = StreamProvider.autoDispose<List<ConnectPlan>>(
  (ref) => ref.watch(connectRepositoryProvider).watchPlans(),
);

final connectPlanProvider =
    StreamProvider.autoDispose.family<ConnectPlan?, String>(
  (ref, id) => ref.watch(connectRepositoryProvider).watchPlan(id),
);

final tagRequestsProvider = StreamProvider.autoDispose<List<TagRequest>>(
  (ref) => ref.watch(connectRepositoryProvider).watchTagRequests(),
);

final connectInvitesOpenProvider = StreamProvider.autoDispose<bool>(
  (ref) => ref.watch(connectRepositoryProvider).watchInvitesOpen(),
);

/// Plans that are still open, the ones needing the viewer first.
final openPlansProvider = Provider.autoDispose<List<ConnectPlan>>((ref) {
  final me = ref.watch(currentUserProvider)?.uid;
  if (me == null) return const [];
  final blocked = ref.watch(blockedUserIdsProvider).valueOrNull ?? const {};
  const order = [
    ConnectStage.answer,
    ConnectStage.share,
    ConnectStage.going,
    ConnectStage.waiting,
  ];
  final plans = [
    for (final plan
        in ref.watch(connectPlansProvider).valueOrNull ?? const <ConnectPlan>[])
      if (order.contains(plan.stageFor(me)) &&
          !blocked.contains(plan.otherId(me)))
        plan,
  ];
  int rank(ConnectPlan plan) => order.indexOf(plan.stageFor(me));
  return plans
    ..sort((a, b) {
      final byStage = rank(a).compareTo(rank(b));
      return byStage != 0 ? byStage : a.proposedAt.compareTo(b.proposedAt);
    });
});

/// How many things on Same Table are waiting for the viewer.
final sameTableAttentionProvider = Provider.autoDispose<int>((ref) {
  final me = ref.watch(currentUserProvider)?.uid;
  if (me == null) return 0;
  final plans = ref.watch(openPlansProvider).where((plan) {
    final stage = plan.stageFor(me);
    return stage == ConnectStage.answer || stage == ConnectStage.share;
  });
  return plans.length +
      (ref.watch(tagRequestsProvider).valueOrNull?.length ?? 0);
});

final connectFriendsProvider = FutureProvider.autoDispose<ConnectFriends>(
  (ref) => ref.read(userRepositoryProvider).fetchConnectFriends(),
);

/// Posts two people shared, on either person's profile.
class SameTableController
    extends AutoDisposeFamilyAsyncNotifier<FeedState, String> {
  @override
  Future<FeedState> build(String uid) async {
    final blocked = await ref.watch(blockedUserIdsProvider.future);
    if (blocked.contains(uid)) {
      return const FeedState(posts: [], hasMore: false);
    }
    final page = await ref.read(userRepositoryProvider).fetchSharedPosts(uid);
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
      final page = await ref
          .read(userRepositoryProvider)
          .fetchSharedPosts(arg, cursor: current.cursor);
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

final sameTableProvider = AsyncNotifierProvider.autoDispose
    .family<SameTableController, FeedState, String>(SameTableController.new);

extension FriendSearch on List<AppUser> {
  List<AppUser> matching(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return this;
    return [
      for (final user in this)
        if (user.displayName.toLowerCase().contains(q) ||
            (user.username?.toLowerCase().contains(q) ?? false))
          user,
    ];
  }
}
