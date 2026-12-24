import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../restaurants/domain/entities/practice_restaurant.dart';
import '../../../restaurants/presentation/providers/practice_restaurant_provider.dart';
import '../../data/repositories/firestore_reservation_repository.dart';
import '../../domain/entities/reservation.dart';
import '../../domain/repositories/reservation_repository.dart';

final reservationRepositoryProvider = Provider<ReservationRepository>(
  (ref) => FirestoreReservationRepository(),
);

final myReservationsProvider = StreamProvider.autoDispose<List<Reservation>>(
  (ref) => ref.read(reservationRepositoryProvider).watchMine(),
);

/// Live bookings for the owner's restaurant, from today onwards.
final restaurantReservationsProvider =
    StreamProvider.autoDispose.family<List<Reservation>, String>(
  (ref, restaurantId) {
    if (restaurantId == practiceRestaurantId) {
      final practice = ref.watch(practiceRestaurantProvider);
      if (practice.hasError) return Stream.error(practice.error!);
      final value = practice.valueOrNull;
      return value == null
          ? const Stream.empty()
          : Stream.value(value.bookings);
    }
    return ref
        .read(reservationRepositoryProvider)
        .watchForRestaurant(restaurantId);
  },
);

/// Booking form submission state.
class BookingController extends AutoDisposeAsyncNotifier<void> {
  @override
  Future<void> build() async {}

  /// Returns null on success, or an error message.
  Future<String?> submit({
    required String restaurantId,
    required String restaurantName,
    String? restaurantLogoUrl,
    required DateTime dateTime,
    required int partySize,
    String? note,
  }) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(
      () => ref.read(reservationRepositoryProvider).create(
            restaurantId: restaurantId,
            restaurantName: restaurantName,
            restaurantLogoUrl: restaurantLogoUrl,
            dateTime: dateTime,
            partySize: partySize,
            note: note,
          ),
    );
    return state.hasError ? 'Couldn\'t request the reservation.' : null;
  }
}

final bookingControllerProvider =
    AsyncNotifierProvider.autoDispose<BookingController, void>(
  BookingController.new,
);
