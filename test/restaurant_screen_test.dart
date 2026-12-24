import 'package:bitewise/features/auth/domain/entities/app_user.dart';
import 'package:bitewise/features/auth/presentation/providers/auth_providers.dart';
import 'package:bitewise/features/feed/domain/entities/post.dart';
import 'package:bitewise/features/restaurants/domain/entities/restaurant.dart';
import 'package:bitewise/features/restaurants/domain/repositories/restaurant_repository.dart';
import 'package:bitewise/features/restaurants/presentation/providers/restaurant_providers.dart';
import 'package:bitewise/features/restaurants/presentation/screens/restaurant_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _cafe = Restaurant(
  id: 'cafe',
  name: 'Cafe',
  ownerId: 'owner',
  claimed: true,
  phone: '+44 20 7946 0000',
  website: 'https://cafe.example',
  description: 'Small plates by the river',
);

class _FakeRestaurants extends Fake implements RestaurantRepository {
  @override
  Future<Restaurant> getById(String id) async => _cafe;
}

Future<void> _open(WidgetTester tester, String uid, {int tab = 1}) async {
  tester.view.physicalSize = const Size(400, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        restaurantRepositoryProvider.overrideWithValue(_FakeRestaurants()),
        restaurantPageKindPostsProvider
            .overrideWith((_, __) async => const <Post>[]),
        currentUserProvider.overrideWithValue(
          AppUser(
            uid: uid,
            email: '$uid@example.com',
            displayName: uid,
            role: uid == 'owner' ? UserRole.restaurantOwner : UserRole.user,
          ),
        ),
      ],
      child: MaterialApp(
        home: RestaurantScreen(restaurantId: 'cafe', initialTab: tab),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('diners can reserve, message and read contact details',
      (tester) async {
    await _open(tester, 'diner', tab: 5);
    expect(find.text('Reserve a table'), findsOneWidget);
    expect(find.text('Connect with a friend'), findsOneWidget);
    expect(find.bySemanticsLabel('Message restaurant'), findsOneWidget);
    for (final tab in ['Menu', 'Offers', 'Tagged', 'Reviews', 'About']) {
      expect(find.widgetWithText(Tab, tab), findsOneWidget);
    }
    expect(find.text('+44 20 7946 0000'), findsOneWidget);
    expect(find.textContaining('Small plates by the river'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('owners do not get diner buttons on their own page',
      (tester) async {
    await _open(tester, 'owner');
    expect(find.text('Reserve a table'), findsNothing);
    expect(find.text('Follow'), findsNothing);
    expect(find.text('Connect with a friend'), findsNothing);
    expect(find.text('Menu details have not been added yet.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
