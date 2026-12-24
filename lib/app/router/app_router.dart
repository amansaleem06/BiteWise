import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/presentation/providers/auth_providers.dart';
import '../../features/auth/domain/entities/app_user.dart';
import '../../features/auth/presentation/screens/forgot_password_screen.dart';
import '../../features/auth/presentation/screens/sign_in_screen.dart';
import '../../features/auth/presentation/screens/sign_up_screen.dart';
import '../../features/auth/presentation/screens/verify_email_screen.dart';
import '../../features/auth/presentation/screens/welcome_screen.dart';
import '../../features/comments/presentation/screens/post_detail_screen.dart';
import '../../features/connect/domain/connect_plan.dart';
import '../../features/connect/presentation/screens/connect_plan_screen.dart';
import '../../features/create/presentation/screens/create_screen.dart';
import '../../features/explore/presentation/screens/explore_screen.dart';
import '../../features/explore/presentation/screens/search_screen.dart';
import '../../features/feed/presentation/screens/saved_plates_screen.dart';
import '../../features/home/presentation/screens/home_screen.dart';
import '../../features/messages/presentation/screens/chat_screen.dart';
import '../../features/messages/domain/entities/chat.dart';
import '../../features/messages/presentation/screens/messages_screen.dart';
import '../../features/notifications/presentation/screens/notifications_screen.dart';
import '../../features/profile/presentation/screens/edit_profile_screen.dart';
import '../../features/profile/presentation/screens/follow_list_screen.dart';
import '../../features/profile/presentation/screens/legal_document_screen.dart';
import '../../features/profile/presentation/screens/profile_screen.dart';
import '../../features/profile/presentation/screens/settings_screen.dart';
import '../../features/profile/presentation/screens/support_screen.dart';
import '../../features/profile/presentation/screens/user_profile_screen.dart';
import '../../features/reservations/presentation/screens/my_reservations_screen.dart';
import '../../features/reservations/presentation/screens/restaurant_reservations_screen.dart';
import '../../features/restaurants/presentation/screens/business_setup_screen.dart';
import '../../features/restaurants/presentation/screens/edit_restaurant_screen.dart';
import '../../features/restaurants/presentation/screens/restaurant_screen.dart';
import '../../features/restaurants/presentation/screens/restaurant_manage_screen.dart';
import '../../features/shell/presentation/main_shell.dart';
import '../../features/shell/presentation/swipe_branches.dart';
import '../../features/stories/presentation/screens/story_edit_screen.dart';
import '../../features/stories/presentation/screens/story_viewer_screen.dart';
import '../../features/taste/presentation/screens/taste_passport_screen.dart';
import 'routes.dart';
import '../../features/safety/presentation/screens/moderation_screen.dart';
import '../../features/safety/presentation/screens/blocked_users_screen.dart';
import '../../features/auth/presentation/providers/consent_providers.dart';
import '../../features/auth/presentation/screens/terms_acceptance_screen.dart';

/// Notifies [GoRouter] whenever [authStateProvider] changes.
class _AuthRefresh extends ChangeNotifier {
  _AuthRefresh(Ref ref) {
    ref.listen(termsAcceptedProvider, (_, __) => notifyListeners());
    ref.listen<AsyncValue<dynamic>>(authStateProvider, (_, __) {
      notifyListeners();
    });
  }
}

final routerProvider = Provider<GoRouter>((ref) {
  final refreshListenable = _AuthRefresh(ref);

  return GoRouter(
    // Never open the main shell until auth resolves to a signed-in user.
    initialLocation: Routes.welcome,
    refreshListenable: refreshListenable,
    redirect: (context, state) {
      final authState = ref.read(authStateProvider);
      final loc = state.matchedLocation;
      final onAuthScreen = loc == Routes.welcome ||
          loc == Routes.signIn ||
          loc == Routes.signUp ||
          loc == Routes.forgotPassword;
      final onLegalScreen = loc == Routes.privacyPolicy ||
          loc == Routes.termsOfService ||
          loc == Routes.support;

      // Unknown session: keep users on auth/legal only (no Feed/Explore).
      if (authState.isLoading) {
        if (onAuthScreen || onLegalScreen) return null;
        return Routes.welcome;
      }

      if (authState.hasError) {
        if (onAuthScreen || onLegalScreen) return null;
        return Routes.welcome;
      }

      final user = authState.valueOrNull;
      if (user == null) {
        if (onAuthScreen || onLegalScreen) return null;
        return Routes.welcome;
      }

      if (onLegalScreen) return null;
      if (ref.read(termsAcceptedProvider).valueOrNull != true) {
        return loc == '/accept-terms' ? null : '/accept-terms';
      }
      if (user.needsEmailVerification) {
        return loc == Routes.verifyEmail ? null : Routes.verifyEmail;
      }
      // Signed in — leave the auth funnel.
      if (onAuthScreen || loc == Routes.verifyEmail || loc == '/accept-terms') {
        return user.isBusiness ? Routes.explore : Routes.home;
      }
      return null;
    },
    routes: [
      GoRoute(
        path: '/moderation',
        builder: (_, __) => const ModerationScreen(),
      ),
      GoRoute(
        path: '/blocked-accounts',
        builder: (_, __) => const BlockedUsersScreen(),
      ),
      GoRoute(
        path: '/accept-terms',
        builder: (_, __) => const TermsAcceptanceScreen(),
      ),
      GoRoute(
        path: Routes.welcome,
        builder: (_, __) => const WelcomeScreen(),
      ),
      GoRoute(path: Routes.signIn, builder: (_, __) => const SignInScreen()),
      GoRoute(path: Routes.signUp, builder: (_, __) => const SignUpScreen()),
      GoRoute(
        path: Routes.forgotPassword,
        builder: (_, __) => const ForgotPasswordScreen(),
      ),
      GoRoute(
        path: Routes.verifyEmail,
        builder: (_, __) => const VerifyEmailScreen(),
      ),
      GoRoute(
        path: Routes.restaurantEdit,
        builder: (_, state) => EditRestaurantScreen(
          restaurantId: state.pathParameters['id']!,
        ),
      ),
      GoRoute(
        path: Routes.restaurant,
        builder: (_, state) => RestaurantScreen(
          restaurantId: state.pathParameters['id']!,
          initialTab: state.extra is int ? (state.extra! as int) : 0,
        ),
      ),
      GoRoute(
        path: Routes.post,
        builder: (_, state) =>
            PostDetailScreen(postId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: Routes.user,
        builder: (_, state) =>
            UserProfileScreen(uid: state.pathParameters['uid']!),
      ),
      GoRoute(
        path: Routes.userFollowers,
        builder: (_, state) => FollowListScreen(
          uid: state.pathParameters['uid']!,
          kind: FollowListKind.followers,
        ),
      ),
      GoRoute(
        path: Routes.userFollowing,
        builder: (_, state) => FollowListScreen(
          uid: state.pathParameters['uid']!,
          kind: FollowListKind.following,
        ),
      ),
      GoRoute(
        path: Routes.editProfile,
        builder: (_, __) => const EditProfileScreen(),
      ),
      GoRoute(
        path: Routes.settings,
        builder: (_, __) => const SettingsScreen(),
      ),
      GoRoute(
        path: Routes.privacyPolicy,
        builder: (_, __) => const LegalDocumentScreen.privacy(),
      ),
      GoRoute(
        path: Routes.termsOfService,
        builder: (_, __) => const LegalDocumentScreen.terms(),
      ),
      GoRoute(
        path: Routes.support,
        builder: (_, __) => const SupportScreen(),
      ),
      GoRoute(
        path: Routes.search,
        builder: (_, __) => const SearchScreen(),
      ),
      GoRoute(
        path: Routes.notifications,
        builder: (_, __) => const NotificationsScreen(),
      ),
      GoRoute(
        path: Routes.chat,
        builder: (_, state) => ChatScreen(
          chatId: state.pathParameters['id']!,
          draftPeer: state.extra is ChatPeer ? state.extra as ChatPeer : null,
        ),
      ),
      GoRoute(
        path: Routes.connect,
        builder: (_, state) =>
            ConnectPlanScreen(connectId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: Routes.reservations,
        builder: (_, __) => const MyReservationsScreen(),
      ),
      GoRoute(
        path: Routes.saved,
        builder: (_, __) => const SavedPlatesScreen(),
      ),
      GoRoute(
        path: Routes.businessSetup,
        builder: (_, __) => const BusinessSetupScreen(),
      ),
      GoRoute(
        path: Routes.personalProfile,
        builder: (_, __) => const ProfileScreen(),
      ),
      GoRoute(
        path: Routes.businessManage,
        builder: (_, __) => const RestaurantManageScreen(),
      ),
      GoRoute(
        path: Routes.businessReservations,
        builder: (_, __) => const RestaurantReservationsScreen(),
      ),
      GoRoute(
        path: Routes.businessMap,
        builder: (_, __) => const ExploreScreen(),
      ),
      GoRoute(
        path: Routes.tastePassport,
        builder: (_, __) => const TastePassportScreen(),
      ),
      GoRoute(
        path: Routes.stories,
        builder: (_, state) {
          final extra = state.extra;
          if (extra is StoryViewerArgs) {
            return StoryViewerScreen(args: extra);
          }
          return const SizedBox.shrink();
        },
      ),
      GoRoute(
        path: Routes.storyEdit,
        builder: (_, state) {
          final extra = state.extra;
          if (extra is StoryEditArgs) {
            return StoryEditScreen(args: extra);
          }
          return const SizedBox.shrink();
        },
      ),
      GoRoute(
        path: Routes.create,
        builder: (_, state) => CreateScreen(
          plan: state.extra is ConnectPlan ? state.extra! as ConnectPlan : null,
        ),
      ),
      StatefulShellRoute(
        navigatorContainerBuilder: (_, navigationShell, children) =>
            SwipeBranches(
          navigationShell: navigationShell,
          children: children,
        ),
        builder: (context, state, navigationShell) =>
            MainShell(navigationShell: navigationShell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.home,
                builder: (_, __) => const HomeScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.explore,
                builder: (_, __) => const _ManageOrExplore(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.messages,
                builder: (_, __) => const MessagesScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.profile,
                builder: (_, __) => const _AccountHome(),
              ),
            ],
          ),
        ],
      ),
    ],
  );
});

class _ManageOrExplore extends ConsumerWidget {
  const _ManageOrExplore();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);
    return user?.role == UserRole.restaurantOwner
        ? const RestaurantManageScreen()
        : const ExploreScreen();
  }
}

class _AccountHome extends ConsumerWidget {
  const _AccountHome();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);
    final id = user?.managedRestaurantId;
    return id == null
        ? const ProfileScreen()
        : RestaurantScreen(key: ValueKey(id), restaurantId: id);
  }
}
