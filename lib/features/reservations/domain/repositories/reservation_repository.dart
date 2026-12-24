import '../entities/reservation.dart';

abstract interface class ReservationRepository {
  /// Creates a pending reservation request.
  Future<void> create({
    required String restaurantId,
    required String restaurantName,
    String? restaurantLogoUrl,
    required DateTime dateTime,
    required int partySize,
    String? note,
  });

  /// The viewer's reservations, most recent booking time first (live).
  Stream<List<Reservation>> watchMine({int limit});

  /// Today's and future bookings for a restaurant, soonest first (live).
  /// Only the restaurant's verified owner may read these.
  Stream<List<Reservation>> watchForRestaurant(String restaurantId);

  /// The owner's answer to a pending request.
  Future<void> respond(String reservationId, {required bool accept});

  /// User-initiated cancellation (pending/confirmed only).
  Future<void> cancel(String reservationId);
}
