import 'package:bitewise/features/auth/domain/entities/app_user.dart';
import 'package:bitewise/features/auth/presentation/providers/auth_providers.dart';
import 'package:bitewise/features/shell/presentation/main_shell.dart';
import 'package:bitewise/features/notifications/presentation/providers/notification_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

void main() {
  testWidgets('four tabs respect bottom inset and hide for keyboard',
      (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(bottom: 34);
    addTearDown(tester.view.reset);
    final router = GoRouter(
      initialLocation: '/feed',
      routes: [
        StatefulShellRoute.indexedStack(
          builder: (_, __, shell) => MainShell(navigationShell: shell),
          branches: [
            for (final name in ['feed', 'explore', 'messages', 'profile'])
              StatefulShellBranch(routes: [
                GoRoute(
                  path: '/$name',
                  builder: (_, __) => Center(child: Text('$name content')),
                ),
              ],),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        pushNotificationServiceProvider.overrideWith(
          (_) => throw StateError('Push service unavailable in layout test'),
        ),
      ],
      child: MaterialApp.router(routerConfig: router),
    ),);
    await tester.pumpAndSettle();
    expect(find.text('Create'), findsNothing);
    for (final label in ['Explore', 'Messages', 'Profile', 'Feed']) {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      expect(find.text('${label.toLowerCase()} content'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
    expect(tester.getBottomLeft(find.text('Feed')).dy, lessThan(606));
    tester.view.padding = FakeViewPadding.zero;
    await tester.pumpAndSettle();
    expect(tester.getBottomLeft(find.text('Feed')).dy, lessThan(640));
    expect(tester.takeException(), isNull);
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pumpAndSettle();
    expect(find.text('Messages'), findsNothing);
    expect(find.text('feed content'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('restaurant accounts get Manage and Restaurant tabs',
      (tester) async {
    final router = GoRouter(
      initialLocation: '/feed',
      routes: [
        StatefulShellRoute.indexedStack(
          builder: (_, __, shell) => MainShell(navigationShell: shell),
          branches: [
            for (final name in ['feed', 'manage', 'messages', 'restaurant'])
              StatefulShellBranch(
                routes: [
                  GoRoute(
                    path: '/$name',
                    builder: (_, __) => Center(child: Text('$name content')),
                  ),
                ],
              ),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentUserProvider.overrideWithValue(
            const AppUser(
              uid: 'owner',
              email: 'owner@example.com',
              displayName: 'Owner',
              role: UserRole.restaurantOwner,
            ),
          ),
          pushNotificationServiceProvider.overrideWith(
            (_) => throw StateError('Push service unavailable in layout test'),
          ),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Explore'), findsNothing);
    expect(find.text('Profile'), findsNothing);
    for (final label in ['Manage', 'Messages', 'Restaurant', 'Feed']) {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      expect(find.text('${label.toLowerCase()} content'), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
  });
}
