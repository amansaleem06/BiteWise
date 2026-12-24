import 'package:bitewise/app/theme/app_theme.dart';
import 'package:bitewise/features/auth/domain/entities/app_user.dart';
import 'package:bitewise/features/auth/presentation/providers/auth_providers.dart';
import 'package:bitewise/features/connect/data/connect_repository.dart';
import 'package:bitewise/features/connect/domain/connect_plan.dart';
import 'package:bitewise/features/connect/presentation/providers/connect_providers.dart';
import 'package:bitewise/features/connect/presentation/widgets/connect_plan_card.dart';
import 'package:bitewise/features/connect/presentation/widgets/connect_sheet.dart';
import 'package:bitewise/features/connect/presentation/widgets/connect_time.dart';
import 'package:bitewise/features/connect/presentation/widgets/profile_tabs.dart';
import 'package:bitewise/features/feed/domain/entities/post.dart';
import 'package:bitewise/features/feed/domain/repositories/feed_repository.dart';
import 'package:bitewise/features/feed/presentation/widgets/post_card.dart';
import 'package:bitewise/features/profile/domain/repositories/user_repository.dart';
import 'package:bitewise/features/profile/presentation/providers/profile_providers.dart';
import 'package:bitewise/features/safety/presentation/providers/safety_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

final _now = DateTime(2026, 12, 21, 12); // a Monday

ConnectPlan _plan({
  String id = 'noah_mina_cafe',
  ConnectStatus status = ConnectStatus.pending,
  String awaitingId = 'mina',
  DateTime? at,
  DateTime? updatedAt,
}) =>
    ConnectPlan(
      id: id,
      fromId: 'noah',
      fromName: 'Noah',
      toId: 'mina',
      toName: 'Mina',
      restaurantId: 'cafe',
      restaurantName: 'Cafe',
      proposedAt: at ?? DateTime.now().add(const Duration(days: 2)),
      status: status,
      awaitingId: awaitingId,
      updatedAt: updatedAt,
    );

AppUser _user(String uid, [String? name]) => AppUser(
      uid: uid,
      email: '$uid@example.com',
      displayName: name ?? '${uid[0].toUpperCase()}${uid.substring(1)}',
      role: UserRole.user,
    );

Post _shared(String id, String author, String friend) => Post(
      id: id,
      authorId: author,
      authorName: author,
      restaurantId: 'cafe',
      restaurantName: 'Cafe',
      media: const [],
      companionId: friend,
      companionName: friend,
    );

class _FakeConnect extends Fake implements ConnectRepository {
  final calls = <String>[];

  @override
  Future<void> invite({
    required AppUser friend,
    required String restaurantId,
    required DateTime at,
    String note = '',
  }) async =>
      calls.add('invite ${friend.uid} $restaurantId $note');

  @override
  Future<void> accept(ConnectPlan plan) async => calls.add('accept');

  @override
  Future<void> answerTag(TagRequest request, {required bool approve}) async =>
      calls.add('tag ${request.postId} $approve');
}

class _FakeUsers extends Fake implements UserRepository {
  _FakeUsers(this.shared);

  final List<Post> shared;

  @override
  Future<FeedPage> fetchUserPosts(
    String uid, {
    Object? cursor,
    int limit = 24,
  }) async =>
      const FeedPage(posts: [], hasMore: false);

  @override
  Future<FeedPage> fetchSharedPosts(
    String uid, {
    Object? cursor,
    int limit = 24,
  }) async =>
      FeedPage(posts: shared, hasMore: false);

  @override
  Future<ConnectFriends> fetchConnectFriends() async => (
        friends: [_user('mina'), _user('omar')],
        followers: [_user('zoe')],
      );
}

Future<_FakeConnect> _pump(
  WidgetTester tester,
  Widget child, {
  String me = 'mina',
  List<ConnectPlan> plans = const [],
  List<TagRequest> requests = const [],
  List<Post> shared = const [],
  Set<String> blocked = const {},
}) async {
  tester.view.physicalSize = const Size(400, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final connect = _FakeConnect();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        currentUserProvider.overrideWithValue(_user(me)),
        connectRepositoryProvider.overrideWithValue(connect),
        connectPlansProvider.overrideWith((_) => Stream.value(plans)),
        tagRequestsProvider.overrideWith((_) => Stream.value(requests)),
        blockedUserIdsProvider.overrideWith((_) => Stream.value(blocked)),
        userRepositoryProvider.overrideWithValue(_FakeUsers(shared)),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(body: child),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return connect;
}

const _profile = Column(
  children: [
    ProfileTabBar(uid: 'mina'),
    Expanded(child: ProfileTabBody(uid: 'mina')),
  ],
);

void main() {
  group('plan stages', () {
    final later = _now.add(const Duration(hours: 7));
    final earlier = _now.subtract(const Duration(hours: 1));

    test('follow who has to answer and whether the time has passed', () {
      expect(
        _plan(at: later).stageFor('mina', now: _now),
        ConnectStage.answer,
      );
      expect(
        _plan(at: later).stageFor('noah', now: _now),
        ConnectStage.waiting,
      );
      expect(
        _plan(at: earlier).stageFor('mina', now: _now),
        ConnectStage.expired,
      );
      const accepted = ConnectStatus.accepted;
      expect(
        _plan(at: later, status: accepted).stageFor('noah', now: _now),
        ConnectStage.going,
      );
      expect(
        _plan(at: earlier, status: accepted).stageFor('noah', now: _now),
        ConnectStage.share,
      );
    });

    test('asking again waits a week after a no', () {
      ConnectPlan declined(int daysAgo) => _plan(
            at: later,
            status: ConnectStatus.declined,
            updatedAt: _now.subtract(Duration(days: daysAgo)),
          );
      expect(declined(6).askAgainBlock('noah', now: _now), isNotNull);
      expect(declined(7).askAgainBlock('noah', now: _now), isNull);
      expect(_plan(at: later).askAgainBlock('noah', now: _now), isNotNull);
      expect(_plan(at: earlier).askAgainBlock('noah', now: _now), isNull);
    });
  });

  test('quick times skip tonight once it is late', () {
    List<String> labels(DateTime now) =>
        [for (final time in quickConnectTimes(now)) time.label];
    expect(labels(_now), ['Tonight', 'Tomorrow', 'Saturday']);
    expect(
      labels(DateTime(2026, 12, 25, 20)), // Friday evening
      ['Tomorrow'],
    );
    expect(labels(DateTime(2026, 12, 26, 12)), ['Tonight', 'Tomorrow']);
  });

  testWidgets('an invite goes to the chosen friend', (tester) async {
    final connect = await _pump(
      tester,
      const ConnectSheet(restaurantId: 'cafe', restaurantName: 'Cafe'),
      me: 'noah',
    );
    await tester.tap(find.text('Send invite'));
    await tester.pumpAndSettle();
    expect(connect.calls, isEmpty);
    expect(find.text('Follow back'), findsOneWidget);

    await tester.tap(find.text('Mina'));
    await tester.enterText(find.byType(TextField).last, 'Noodles?');
    await tester.pump();
    await tester.tap(find.text('Send invite'));
    await tester.pumpAndSettle();
    expect(connect.calls, ['invite mina cafe Noodles?']);
  });

  testWidgets('a second invite for the same plan is stopped', (tester) async {
    final connect = await _pump(
      tester,
      const ConnectSheet(restaurantId: 'cafe', restaurantName: 'Cafe'),
      me: 'noah',
      plans: [_plan()],
    );
    await tester.tap(find.text('Mina'));
    await tester.pump();
    await tester.tap(find.text('Send invite'));
    await tester.pump();
    expect(
      find.text('You already asked. Waiting for Mina to answer.'),
      findsOneWidget,
    );
    expect(connect.calls, isEmpty);
  });

  testWidgets('only the invited friend can answer', (tester) async {
    final connect = await _pump(tester, ConnectPlanCard(plan: _plan()));
    expect(find.text('Noah saved you a seat'), findsOneWidget);
    await tester.tap(find.text('I\'m in'));
    await tester.pump();
    expect(connect.calls, ['accept']);

    await _pump(tester, ConnectPlanCard(plan: _plan()), me: 'noah');
    expect(find.text('I\'m in'), findsNothing);
    expect(find.text('Cancel invite'), findsOneWidget);
  });

  testWidgets('Same Table holds plans, tags and shared posts', (tester) async {
    final connect = await _pump(
      tester,
      _profile,
      plans: [_plan()],
      requests: const [
        TagRequest(
          postId: 'p9',
          authorId: 'noah',
          authorName: 'Noah',
          restaurantName: 'Cafe',
        ),
      ],
      shared: [_shared('p1', 'noah', 'mina'), _shared('p2', 'mina', 'omar')],
    );
    expect(find.text('2'), findsOneWidget); // two things need an answer
    await tester.tap(find.text('Same Table'));
    await tester.pumpAndSettle();
    expect(find.text('Noah saved you a seat'), findsOneWidget);
    expect(find.text('with noah'), findsOneWidget);
    expect(find.text('with omar'), findsOneWidget);

    await tester.tap(find.widgetWithText(ChoiceChip, 'omar'));
    await tester.pumpAndSettle();
    expect(find.text('with noah'), findsNothing);

    await tester.tap(find.text('Add me'));
    await tester.pump();
    expect(connect.calls, ['tag p9 true']);
  });

  testWidgets('plans and tags stay off the profile others see', (tester) async {
    await _pump(tester, _profile, me: 'omar', plans: [_plan()]);
    await tester.tap(find.text('Same Table'));
    await tester.pumpAndSettle();
    expect(find.text('No shared tables yet'), findsOneWidget);
    expect(find.text('Noah saved you a seat'), findsNothing);
  });

  final post = _shared('p1', 'noah', 'mina');
  final postCard = SingleChildScrollView(
    child: PostCard(post: post, onLike: () {}, onBookmark: () {}),
  );
  final companion = find.textContaining('with mina', findRichText: true);

  testWidgets('a post names the friend', (tester) async {
    await _pump(tester, postCard);
    expect(companion, findsWidgets);
  });

  testWidgets('a post hides a friend the viewer blocked', (tester) async {
    await _pump(tester, postCard, me: 'omar', blocked: {'mina'});
    expect(companion, findsNothing);
  });
}
