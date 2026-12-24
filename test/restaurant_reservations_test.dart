import 'package:bitewise/features/auth/domain/entities/app_user.dart';
import 'package:bitewise/features/auth/presentation/providers/auth_providers.dart';
import 'package:bitewise/features/reservations/domain/entities/reservation.dart';
import 'package:bitewise/features/reservations/presentation/providers/reservation_providers.dart';
import 'package:bitewise/features/reservations/presentation/screens/restaurant_reservations_screen.dart';
import 'package:bitewise/features/restaurants/domain/entities/claim_status.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _owner = AppUser(
  uid: 'owner',
  email: 'owner@example.com',
  displayName: 'Owner',
  role: UserRole.restaurantOwner,
  businessVerificationStatus: BusinessVerificationStatus.verified,
  ownedRestaurantId: 'cafe',
);

Widget _screen(Stream<List<Reservation>> bookings) => ProviderScope(
      overrides: [
        currentUserProvider.overrideWithValue(_owner),
        restaurantReservationsProvider('cafe').overrideWith((_) => bookings),
      ],
      child: const MaterialApp(home: RestaurantReservationsScreen()),
    );

void main() {
  testWidgets('shows guest, note and answer buttons for a request',
      (tester) async {
    await tester.pumpWidget(
      _screen(
        Stream.value([
          Reservation(
            id: 'r1',
            userId: 'diner',
            userName: 'Sam',
            restaurantId: 'cafe',
            restaurantName: 'Cafe',
            dateTime: DateTime.now().add(const Duration(days: 1)),
            partySize: 2,
            status: ReservationStatus.pending,
            note: 'Window seat',
          ),
        ]),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('Sam'), findsOneWidget);
    expect(find.text('Note: Window seat'), findsOneWidget);
    expect(find.textContaining('2 guests'), findsOneWidget);
    expect(find.textContaining('Timestamp'), findsNothing);
    expect(find.text('Confirm'), findsOneWidget);
    expect(find.text('Decline'), findsOneWidget);
  });

  testWidgets('shows a message when bookings cannot load', (tester) async {
    await tester.pumpWidget(_screen(Stream.error(StateError('offline'))));
    await tester.pump();
    await tester.pump();
    expect(find.text('Couldn\'t load reservations'), findsOneWidget);
  });
}
