import 'dart:async';

import 'package:bitewise/features/auth/domain/entities/app_user.dart';
import 'package:bitewise/features/auth/presentation/providers/auth_providers.dart';
import 'package:bitewise/features/feed/domain/entities/post.dart';
import 'package:bitewise/features/notifications/presentation/providers/notification_providers.dart';
import 'package:bitewise/features/reservations/domain/entities/reservation.dart';
import 'package:bitewise/features/reservations/presentation/screens/restaurant_reservations_screen.dart';
import 'package:bitewise/features/restaurants/data/practice_restaurant_store.dart';
import 'package:bitewise/features/restaurants/domain/entities/practice_restaurant.dart';
import 'package:bitewise/features/restaurants/presentation/providers/practice_restaurant_provider.dart';
import 'package:bitewise/features/restaurants/presentation/screens/restaurant_manage_screen.dart';
import 'package:bitewise/features/restaurants/presentation/screens/restaurant_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _owner = AppUser(
  uid: 'owner',
  email: 'owner@example.com',
  displayName: 'Sam Smith',
  businessName: 'Olive Bistro',
  role: UserRole.restaurantOwner,
);

class _FakeStore extends Fake implements PracticeRestaurantStore {
  final _changes = StreamController<Map<String, dynamic>>.broadcast();
  final Map<String, dynamic> _data = {};

  @override
  Stream<Map<String, dynamic>> watch() async* {
    yield {..._data};
    yield* _changes.stream;
  }

  void _put(String field, String id, String value) {
    _data[field] = {...?_data[field] as Map<String, dynamic>?, id: value};
    _changes.add({..._data});
  }

  @override
  Future<void> answerBooking(String id, {required bool accept}) async =>
      _put('bookings', id, accept ? 'confirmed' : 'rejected');

  @override
  Future<void> replyToReview(String id, String reply) async =>
      _put('replies', id, reply);
}

Future<void> _open(
  WidgetTester tester,
  Widget screen, {
  AppUser owner = _owner,
}) async {
  tester.view.physicalSize = const Size(400, 1500);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        currentUserProvider.overrideWithValue(owner),
        practiceRestaurantStoreProvider.overrideWithValue(_FakeStore()),
        hasUnreadNotificationsProvider.overrideWith((_) => Stream.value(false)),
      ],
      child: MaterialApp(home: screen),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  test('a new restaurant account works on a practice page', () {
    final page = PracticeRestaurant(owner: _owner, data: const {});
    expect(_owner.managedRestaurantId, practiceRestaurantId);
    expect(page.restaurant.name, 'Olive Bistro');
    expect(page.restaurant.isClaimed, isFalse);
    expect(page.restaurant.canBeManagedBy('owner'), isTrue);
    expect(page.restaurant.canBeManagedBy('someone'), isFalse);
    expect(
      page.bookings.every(
        (b) => b.isUpcoming && b.status == ReservationStatus.pending,
      ),
      isTrue,
    );
  });

  test('saved posts are read back newest first', () {
    final page = PracticeRestaurant(
      owner: _owner,
      data: const {
        'posts': [
          {'id': 'practice-post-1', 'caption': 'Old', 'pageKind': 'menu'},
          {'id': 'practice-post-2', 'caption': 'New', 'pageKind': 'promo'},
        ],
      },
    );
    expect(page.pagePosts.map((p) => p.caption), ['New', 'Old']);
    expect(page.pagePosts.first.pageKind, PagePostKind.promo);
  });

  testWidgets('Manage opens under the restaurant name without a claim',
      (tester) async {
    await _open(tester, const RestaurantManageScreen());
    expect(find.text('Olive Bistro'), findsOneWidget);
    expect(find.text('Sam Smith'), findsNothing);
    expect(find.text('Claim your restaurant'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a sent claim shows as under review and keeps the tools',
      (tester) async {
    const waiting = AppUser(
      uid: 'owner',
      email: 'owner@example.com',
      displayName: 'Sam Smith',
      businessName: 'Olive Bistro',
      role: UserRole.restaurantOwner,
      pendingClaimRestaurantId: 'real-place',
    );
    await _open(tester, const RestaurantManageScreen(), owner: waiting);
    expect(find.text('Claim under review'), findsOneWidget);
    expect(find.text('Reservations'), findsOneWidget);
    expect(waiting.managedRestaurantId, practiceRestaurantId);

    await _open(
      tester,
      const RestaurantScreen(restaurantId: practiceRestaurantId),
      owner: waiting,
    );
    expect(find.text('Under review · only you see it'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('example bookings can be answered', (tester) async {
    await _open(tester, const RestaurantReservationsScreen());
    expect(find.text('Confirm'), findsNWidgets(3));
    await tester.tap(find.text('Confirm').first);
    await tester.pumpAndSettle();
    expect(find.text('Confirm'), findsNWidgets(2));
  });

  testWidgets('replying to a review keeps the Reviews tab open',
      (tester) async {
    await _open(
      tester,
      const RestaurantScreen(
        restaurantId: practiceRestaurantId,
        initialTab: RestaurantScreen.reviewsTab,
      ),
    );
    await tester.tap(find.text('Respond').first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Thank you!');
    await tester.tap(find.text('Save reply'));
    await tester.pumpAndSettle();
    expect(find.text('Restaurant response: Thank you!'), findsOneWidget);
    expect(find.text('Reserve a table'), findsNothing);
  });
}
