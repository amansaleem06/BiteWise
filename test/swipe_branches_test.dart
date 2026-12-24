import 'package:bitewise/features/shell/presentation/swipe_branches.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

Future<StatefulNavigationShell Function()> _pump(WidgetTester tester) async {
  late StatefulNavigationShell shell;
  Widget page(String name) => switch (name) {
        'feed' => Column(
            children: [
              SizedBox(
                height: 60,
                child: ListView(
                  key: const Key('cuisines'),
                  scrollDirection: Axis.horizontal,
                  children: [
                    for (var i = 0; i < 20; i++)
                      SizedBox(width: 100, child: Text('Cuisine $i')),
                  ],
                ),
              ),
              const Expanded(child: Center(child: Text('feed page'))),
            ],
          ),
        'profile' => const DefaultTabController(
            length: 2,
            child: SwipeHandoff(
              child: TabBarView(
                children: [
                  Center(child: Text('first tab')),
                  Center(child: Text('second tab')),
                ],
              ),
            ),
          ),
        _ => Center(child: Text('$name page')),
      };
  final router = GoRouter(
    initialLocation: '/feed',
    routes: [
      StatefulShellRoute(
        navigatorContainerBuilder: (_, shell, children) =>
            SwipeBranches(navigationShell: shell, children: children),
        builder: (_, __, s) => Scaffold(body: shell = s),
        branches: [
          for (final name in ['feed', 'explore', 'messages', 'profile'])
            StatefulShellBranch(
              routes: [
                GoRoute(path: '/$name', builder: (_, __) => page(name)),
              ],
            ),
        ],
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(MaterialApp.router(routerConfig: router));
  await tester.pumpAndSettle();
  return () => shell;
}

void main() {
  const left = Offset(-500, 0);
  const right = Offset(500, 0);

  testWidgets('swiping moves one main tab at a time', (tester) async {
    final shell = await _pump(tester);
    await tester.fling(find.text('feed page'), left, 1000);
    await tester.pumpAndSettle();
    expect(shell().currentIndex, 1);
    expect(find.text('explore page'), findsOneWidget);
    await tester.fling(find.text('explore page'), right, 1000);
    await tester.pumpAndSettle();
    expect(shell().currentIndex, 0);
  });

  testWidgets('tapping a far tab shows it', (tester) async {
    final shell = await _pump(tester);
    shell().goBranch(3);
    await tester.pumpAndSettle();
    expect(shell().currentIndex, 3);
    expect(find.text('first tab'), findsOneWidget);
  });

  testWidgets('sliding the cuisine row does not change tab', (tester) async {
    final shell = await _pump(tester);
    for (var i = 0; i < 8; i++) {
      await tester.fling(find.byKey(const Key('cuisines')), left, 1000);
      await tester.pumpAndSettle();
    }
    expect(shell().currentIndex, 0);
    expect(find.text('Cuisine 19'), findsOneWidget);
  });

  testWidgets(
    'inner tabs move first, then hand over at the edge',
    (tester) async {
      final shell = await _pump(tester);
      shell().goBranch(3);
      await tester.pumpAndSettle();
      await tester.fling(find.text('first tab'), left, 1000);
      await tester.pumpAndSettle();
      expect(find.text('second tab'), findsOneWidget);
      expect(shell().currentIndex, 3);
      await tester.fling(find.text('second tab'), right, 1000);
      await tester.pumpAndSettle();
      expect(shell().currentIndex, 3);
      await tester.fling(find.text('first tab'), right, 1000);
      await tester.pumpAndSettle();
      expect(shell().currentIndex, 2);
    },
    variant: const TargetPlatformVariant(
      {TargetPlatform.android, TargetPlatform.iOS},
    ),
  );
}
