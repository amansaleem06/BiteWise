import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../auth/presentation/providers/auth_providers.dart';
import '../../data/practice_restaurant_store.dart';
import '../../domain/entities/practice_restaurant.dart';

/// Null when nobody is signed in with a restaurant account.
final practiceRestaurantStoreProvider = Provider<PracticeRestaurantStore?>(
  (ref) {
    final uid = ref.watch(
      currentUserProvider
          .select((user) => user?.isBusiness == true ? user!.uid : null),
    );
    return uid == null ? null : PracticeRestaurantStore(uid);
  },
);

/// The signed-in owner's practice page, updated live.
final practiceRestaurantProvider =
    StreamProvider.autoDispose<PracticeRestaurant>((ref) {
  final owner = ref.watch(currentUserProvider);
  final store = ref.watch(practiceRestaurantStoreProvider);
  if (owner == null || store == null) return const Stream.empty();
  return store
      .watch()
      .map((data) => PracticeRestaurant(owner: owner, data: data));
});
