import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../app/router/routes.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../core/layout/app_breakpoints.dart';
import '../../../../core/constants/app_strings.dart';
import '../../../../core/errors/error_text.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/services/media_upload_service.dart';
import '../../../../core/widgets/app_snackbar.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../../connect/presentation/providers/connect_providers.dart';
import '../../../connect/presentation/widgets/connect_sheet.dart';
import '../../../feed/domain/entities/post.dart';
import '../../../messages/domain/entities/chat.dart';
import '../../../messages/presentation/providers/chat_providers.dart';
import '../../../reservations/presentation/widgets/booking_sheet.dart';
import '../../../shell/presentation/swipe_branches.dart';
import '../../../stories/presentation/screens/story_edit_screen.dart';
import '../../domain/entities/restaurant.dart';
import '../providers/restaurant_providers.dart';
import '../widgets/claim_pending_card.dart';
import '../widgets/claim_status_badge.dart';
import '../widgets/open_restaurant_post.dart';
import '../widgets/restaurant_mentions_tab.dart';
import '../widgets/restaurant_posts_grid.dart';
import '../widgets/restaurant_ratings_tab.dart';

/// Restaurant profile: cover header, identity, follow and content tabs.
///
/// Tab order is Posts, Menu, Offers, Tagged, Reviews, About. [initialTab] uses it.
class RestaurantScreen extends ConsumerWidget {
  const RestaurantScreen({
    super.key,
    required this.restaurantId,
    this.initialTab = 0,
  });

  static const menuTab = 1;
  static const offersTab = 2;
  static const taggedTab = 3;
  static const reviewsTab = 4;

  final String restaurantId;
  final int initialTab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final restaurantAsync =
        ref.watch(restaurantControllerProvider(restaurantId));

    return Scaffold(
      body: restaurantAsync.when(
        skipLoadingOnReload: true,
        loading: () => const _RestaurantSkeleton(),
        error: (_, __) => _ErrorView(
          onRetry: () =>
              ref.invalidate(restaurantControllerProvider(restaurantId)),
        ),
        data: (restaurant) => _RestaurantBody(
          restaurant: restaurant,
          initialTab: initialTab,
          onToggleFollow: () => ref
              .read(restaurantControllerProvider(restaurantId).notifier)
              .toggleFollow(),
        ),
      ),
    );
  }
}

class _RestaurantSkeleton extends StatelessWidget {
  const _RestaurantSkeleton();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fill = scheme.surfaceContainerHighest;
    Widget bar(double width, double height) => Container(
          width: width,
          height: height,
          decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.circular(AppRadius.sm),
          ),
        );
    return SafeArea(
      child: ListView(
        children: [
          const SizedBox(
            height: 120,
            child: Stack(
              children: [
                Positioned.fill(
                  child: DecoratedBox(
                    decoration:
                        BoxDecoration(gradient: AppColors.brandGradient),
                  ),
                ),
                Positioned(
                  top: 8,
                  left: 8,
                  child: BackButton(color: AppColors.cream),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Row(
              children: [
                CircleAvatar(radius: 32, backgroundColor: fill),
                const SizedBox(width: AppSpacing.md),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    bar(160, 20),
                    const SizedBox(height: AppSpacing.xs),
                    bar(110, 13),
                  ],
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            child: bar(double.infinity, 44),
          ),
          const SizedBox(height: AppSpacing.lg),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            child: bar(double.infinity, 3),
          ),
          const SizedBox(height: AppSpacing.sm),
          AspectRatio(
            aspectRatio: 3,
            child: Row(
              children: [
                for (var i = 0; i < 3; i++) ...[
                  Expanded(child: ColoredBox(color: fill)),
                  if (i < 2) const SizedBox(width: 2),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RestaurantBody extends StatelessWidget {
  const _RestaurantBody({
    required this.restaurant,
    required this.initialTab,
    required this.onToggleFollow,
  });

  final Restaurant restaurant;
  final int initialTab;
  final VoidCallback onToggleFollow;

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 6,
      initialIndex: initialTab.clamp(0, 5),
      child: NestedScrollView(
        headerSliverBuilder: (context, _) => [
          _CoverAppBar(restaurant: restaurant),
          SliverToBoxAdapter(
            child: AppContent(
              child: _IdentitySection(
                restaurant: restaurant,
                onToggleFollow: onToggleFollow,
              ),
            ),
          ),
          SliverPersistentHeader(
            pinned: true,
            delegate: _TabBarDelegate(
              TabBar(
                labelStyle: Theme.of(context).textTheme.titleSmall,
                indicatorSize: TabBarIndicatorSize.tab,
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                tabs: const [
                  Tab(text: 'Posts'),
                  Tab(text: 'Menu'),
                  Tab(text: 'Offers'),
                  Tab(text: 'Tagged'),
                  Tab(text: 'Reviews'),
                  Tab(text: 'About'),
                ],
              ),
              Theme.of(context).scaffoldBackgroundColor,
            ),
          ),
        ],
        body: SwipeHandoff(
          child: TabBarView(
            children: [
              RestaurantPostsGrid(restaurantId: restaurant.id),
              _RestaurantMenuTab(restaurant: restaurant),
              _RestaurantOffersTab(restaurant: restaurant),
              RestaurantMentionsTab(restaurant: restaurant),
              RestaurantRatingsTab(restaurantId: restaurant.id),
              _AboutTab(restaurant: restaurant),
            ],
          ),
        ),
      ),
    );
  }
}

class _CoverAppBar extends StatelessWidget {
  const _CoverAppBar({required this.restaurant});

  final Restaurant restaurant;

  @override
  Widget build(BuildContext context) {
    final hasCover =
        restaurant.coverUrl != null && restaurant.coverUrl!.isNotEmpty;
    return SliverAppBar(
      expandedHeight: hasCover ? 220 : 120,
      pinned: true,
      backgroundColor: AppColors.primaryDark,
      foregroundColor: AppColors.cream,
      flexibleSpace: FlexibleSpaceBar(
        background: hasCover
            ? Stack(
                fit: StackFit.expand,
                children: [
                  CachedNetworkImage(
                    imageUrl: restaurant.coverUrl!,
                    fit: BoxFit.cover,
                    fadeInDuration: AppDurations.normal,
                    placeholder: (_, __) => const DecoratedBox(
                      decoration:
                          BoxDecoration(gradient: AppColors.brandGradient),
                    ),
                    errorWidget: (_, __, ___) => const DecoratedBox(
                      decoration:
                          BoxDecoration(gradient: AppColors.brandGradient),
                      child: Center(
                        child: Icon(
                          Icons.restaurant_rounded,
                          size: 40,
                          color: AppColors.accentLight,
                        ),
                      ),
                    ),
                  ),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0x99000000), Colors.transparent],
                        stops: [0, 0.55],
                      ),
                    ),
                  ),
                ],
              )
            : Container(
                decoration: const BoxDecoration(
                  gradient: AppColors.brandGradient,
                ),
                child: const Center(
                  child: Icon(
                    Icons.restaurant_rounded,
                    size: 40,
                    color: AppColors.accentLight,
                  ),
                ),
              ),
      ),
    );
  }
}

class _IdentitySection extends ConsumerWidget {
  const _IdentitySection({
    required this.restaurant,
    required this.onToggleFollow,
  });

  final Restaurant restaurant;
  final VoidCallback onToggleFollow;

  Future<void> _openMessage(BuildContext context, WidgetRef ref) async {
    final ownerId = restaurant.ownerId!;
    try {
      final chatId =
          await ref.read(chatRepositoryProvider).openChatWith(ownerId);
      if (!context.mounted) return;
      await context.push(
        Routes.chatPath(chatId),
        extra: ChatPeer(
          uid: ownerId,
          name: restaurant.name,
          photoUrl: restaurant.logoUrl,
        ),
      );
    } catch (e) {
      if (context.mounted) AppSnackbar.error(context, userMessageFrom(e));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final rating = restaurant.averageRating;
    final todayKey = const [
      'mon',
      'tue',
      'wed',
      'thu',
      'fri',
      'sat',
      'sun',
    ][DateTime.now().weekday - 1];
    final todayHours = restaurant.openingHours[todayKey];
    final me = ref.watch(currentUserProvider);
    final pendingHere =
        me != null && me.pendingClaimRestaurantId == restaurant.id;
    final canClaim = me != null &&
        me.isBusiness &&
        restaurant.isUnclaimed &&
        !restaurant.isPractice &&
        !pendingHere &&
        (me.ownedRestaurantId == null || me.ownedRestaurantId!.isEmpty);
    final canManage = restaurant.canBeManagedBy(me?.uid);
    final place = [
      if (restaurant.cuisines.isNotEmpty) restaurant.cuisines.first,
      if (restaurant.city?.isNotEmpty ?? false) restaurant.city!,
    ].join(' · ');

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.lg,
        AppSpacing.md,
        AppSpacing.md,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                radius: 42,
                backgroundColor: AppColors.primaryLight,
                backgroundImage: restaurant.logoUrl != null
                    ? CachedNetworkImageProvider(restaurant.logoUrl!)
                    : null,
                child: restaurant.logoUrl == null
                    ? const Icon(
                        Icons.storefront_rounded,
                        size: 30,
                        color: AppColors.primaryDark,
                      )
                    : null,
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      restaurant.name,
                      style: GoogleFonts.fraunces(
                        fontSize: 27,
                        fontWeight: FontWeight.w600,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xxs),
                    ClaimStatusBadge(restaurant: restaurant),
                    if (place.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.xxs),
                      Text(
                        place,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                    if (restaurant.address?.isNotEmpty ?? false) ...[
                      const SizedBox(height: AppSpacing.xxs),
                      Text(
                        restaurant.address!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                    if (restaurant.priceLevelDisplay != null)
                      Text(
                        restaurant.priceLevelDisplay!,
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: theme.colorScheme.primary,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              _Stat(
                value: rating?.toStringAsFixed(1) ?? '–',
                label: 'Rating',
                star: rating != null,
              ),
              const SizedBox(width: AppSpacing.xs),
              _Stat(
                value: Formatters.compactCount(restaurant.ratingCount),
                label: 'Reviews',
              ),
              const SizedBox(width: AppSpacing.xs),
              _Stat(
                value: Formatters.compactCount(restaurant.followerCount),
                label: 'Followers',
              ),
            ],
          ),
          if (restaurant.cuisines.length > 1) ...[
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.xs,
              children: [
                for (final cuisine in restaurant.cuisines.skip(1).take(4))
                  Chip(
                    label: Text(cuisine),
                    backgroundColor: theme.colorScheme.surfaceContainerHighest,
                    side: BorderSide(color: theme.colorScheme.outline),
                    visualDensity: VisualDensity.compact,
                  ),
              ],
            ),
          ],
          if (todayHours?.isNotEmpty ?? false) ...[
            const SizedBox(height: AppSpacing.xs),
            Row(
              children: [
                const Icon(Icons.schedule_outlined, size: 18),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Text(
                    'Today · $todayHours',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          if (!canManage)
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => BookingSheet.show(context, restaurant),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                    ),
                    icon: const Icon(Icons.calendar_month_outlined, size: 20),
                    label: const Text('Reserve a table'),
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
                OutlinedButton(
                  onPressed: onToggleFollow,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 48),
                    padding:
                        const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                  ),
                  child:
                      Text(restaurant.isFollowedByMe ? 'Following' : 'Follow'),
                ),
                if (restaurant.isClaimed && restaurant.ownerId != null) ...[
                  const SizedBox(width: AppSpacing.xs),
                  OutlinedButton(
                    onPressed: () => _openMessage(context, ref),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(48, 48),
                      padding:
                          const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
                    ),
                    child: const Icon(
                      Icons.chat_bubble_outline_rounded,
                      semanticLabel: 'Message restaurant',
                    ),
                  ),
                ],
              ],
            ),
          if (!canManage && ref.watch(canConnectProvider)) ...[
            const SizedBox(height: AppSpacing.xs),
            OutlinedButton.icon(
              onPressed: () => ConnectSheet.show(
                context,
                restaurantId: restaurant.id,
                restaurantName: restaurant.name,
              ),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
              ),
              icon: const Icon(Icons.group_add_outlined, size: 20),
              label: const Text('Connect with a friend'),
            ),
          ],
          if (canManage) ...[
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => context.push(Routes.create),
                    icon: const Icon(Icons.campaign_outlined, size: 18),
                    label: const Text('Post'),
                  ),
                ),
                if (!restaurant.isPractice)
                  const SizedBox(width: AppSpacing.xs),
                if (!restaurant.isPractice)
                  OutlinedButton(
                    onPressed: () async {
                      final image = await ImagePicker().pickImage(
                        source: ImageSource.gallery,
                        imageQuality: 90,
                      );
                      if (image == null || !context.mounted) return;
                      await context.push(
                        Routes.storyEdit,
                        extra: StoryEditArgs(image),
                      );
                    },
                    child: const Icon(
                      Icons.auto_awesome_outlined,
                      semanticLabel: 'Add story',
                    ),
                  ),
                const SizedBox(width: AppSpacing.xs),
                OutlinedButton(
                  onPressed: () => context.push(
                    Routes.restaurantEditPath(restaurant.id),
                  ),
                  child: const Icon(
                    Icons.edit_outlined,
                    semanticLabel: 'Edit restaurant',
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
          if (pendingHere && (me.pendingClaimCode ?? '').isNotEmpty) ...[
            ClaimPendingCard(
              restaurantName: restaurant.name,
              claimCode: me.pendingClaimCode!,
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
          if (canClaim) ...[
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () async {
                  if (me.needsBusinessDetails) {
                    context.push(Routes.businessSetup);
                    return;
                  }
                  try {
                    final image = await ImagePicker().pickImage(
                      source: ImageSource.gallery,
                      imageQuality: 85,
                    );
                    if (image == null || !context.mounted) return;
                    final proofUrl =
                        await MediaUploadService().uploadRestaurantImage(
                      uid: me.uid,
                      file: image,
                      kind: 'claim-proof',
                    );
                    await ref
                        .read(restaurantRepositoryProvider)
                        .claimRestaurant(restaurant.id, proofUrl: proofUrl);
                    ref.invalidate(authStateProvider);
                    ref.invalidate(
                      restaurantControllerProvider(restaurant.id),
                    );
                    if (!context.mounted) return;
                    AppSnackbar.success(
                      context,
                      'Claim submitted. Email your code to TasteBump support '
                      'to finish verification.',
                    );
                  } catch (e) {
                    if (!context.mounted) return;
                    AppSnackbar.error(context, userMessageFrom(e));
                  }
                },
                icon: const Icon(Icons.storefront_rounded),
                label: const Text('This is my restaurant'),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label, this.star = false});

  final String value;
  final String label;
  final bool star;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(color: theme.colorScheme.outlineVariant),
        ),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(value, style: theme.textTheme.titleLarge),
                if (star)
                  const Icon(
                    Icons.star_rounded,
                    size: 20,
                    color: AppColors.ratingStar,
                  ),
              ],
            ),
            Text(label, style: theme.textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}

class _AboutTab extends StatelessWidget {
  const _AboutTab({required this.restaurant});

  final Restaurant restaurant;

  static const _days = [
    ('mon', 'Monday'),
    ('tue', 'Tuesday'),
    ('wed', 'Wednesday'),
    ('thu', 'Thursday'),
    ('fri', 'Friday'),
    ('sat', 'Saturday'),
    ('sun', 'Sunday'),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasAnyInfo = restaurant.description != null ||
        restaurant.menuNotes != null ||
        restaurant.address != null ||
        restaurant.phone != null ||
        restaurant.website != null ||
        restaurant.openingHours.isNotEmpty;

    if (!hasAnyInfo) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.storefront_outlined,
                size: 48,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(height: AppSpacing.md),
              Text('No details yet', style: theme.textTheme.titleLarge),
              const SizedBox(height: AppSpacing.xs),
              Text(
                restaurant.isClaimed
                    ? 'This restaurant hasn\'t added details yet.'
                    : restaurant.isPendingClaim
                        ? 'A claim is under review. This page is not Verified Owner yet.'
                        : 'Unclaimed Maps listing — ratings here are from TasteBump diners, with no verified owner. Are you the owner? Claim it from your business profile.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium
                    ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.all(AppSpacing.md),
      children: [
        if (restaurant.menuNotes != null &&
            restaurant.menuNotes!.trim().isNotEmpty) ...[
          Text('Menu & specials', style: theme.textTheme.titleMedium),
          const SizedBox(height: AppSpacing.xs),
          Text(restaurant.menuNotes!, style: theme.textTheme.bodyMedium),
          const SizedBox(height: AppSpacing.lg),
        ],
        if (restaurant.description != null) ...[
          Text('About', style: theme.textTheme.titleMedium),
          const SizedBox(height: AppSpacing.xs),
          Text(restaurant.description!, style: theme.textTheme.bodyMedium),
          const SizedBox(height: AppSpacing.lg),
        ],
        if (restaurant.address != null)
          _InfoRow(icon: Icons.place_outlined, text: restaurant.address!),
        if (restaurant.phone != null)
          _InfoRow(icon: Icons.phone_outlined, text: restaurant.phone!),
        if (restaurant.website != null)
          _InfoRow(icon: Icons.language_rounded, text: restaurant.website!),
        if (restaurant.openingHours.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.lg),
          Text('Opening hours', style: theme.textTheme.titleMedium),
          const SizedBox(height: AppSpacing.xs),
          for (final (key, label) in _days)
            if (restaurant.openingHours[key] != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.xxs),
                child: Row(
                  children: [
                    SizedBox(
                      width: 100,
                      child: Text(label, style: theme.textTheme.bodyMedium),
                    ),
                    Text(
                      restaurant.openingHours[key]!,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
        ],
      ],
    );
  }
}

class _RestaurantMenuTab extends StatelessWidget {
  const _RestaurantMenuTab({required this.restaurant});

  final Restaurant restaurant;

  @override
  Widget build(BuildContext context) {
    final notes = restaurant.menuNotes?.trim() ?? '';
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.md),
      children: [
        if (notes.isNotEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Text(notes),
            ),
          ),
        _PagePosts(
          restaurantId: restaurant.id,
          kind: PagePostKind.menu,
          emptyText:
              notes.isEmpty ? 'Menu details have not been added yet.' : null,
        ),
      ],
    );
  }
}

class _RestaurantOffersTab extends StatelessWidget {
  const _RestaurantOffersTab({required this.restaurant});

  final Restaurant restaurant;

  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.all(AppSpacing.md),
        children: [
          _PagePosts(
            restaurantId: restaurant.id,
            kind: PagePostKind.promo,
            emptyText: 'No active offers have been published.',
          ),
        ],
      );
}

/// Menu updates or live offers the restaurant published as its page.
class _PagePosts extends ConsumerWidget {
  const _PagePosts({
    required this.restaurantId,
    required this.kind,
    this.emptyText,
  });

  final String restaurantId;
  final PagePostKind kind;
  final String? emptyText;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider =
        restaurantPageKindPostsProvider((id: restaurantId, kind: kind));
    return ref.watch(provider).when(
          skipLoadingOnReload: true,
          loading: () => const Padding(
            padding: EdgeInsets.all(AppSpacing.lg),
            child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
          ),
          error: (_, __) => Center(
            child: TextButton(
              onPressed: () => ref.invalidate(provider),
              child: const Text(AppStrings.retry),
            ),
          ),
          data: (posts) {
            if (posts.isEmpty) {
              return emptyText == null
                  ? const SizedBox.shrink()
                  : Padding(
                      padding:
                          const EdgeInsets.symmetric(vertical: AppSpacing.lg),
                      child: Center(child: Text(emptyText!)),
                    );
            }
            return Column(
              children: [
                for (final post in posts)
                  Card(
                    child: ListTile(
                      title: Text(
                        (post.dishName?.trim().isNotEmpty ?? false)
                            ? post.dishName!
                            : post.caption.isNotEmpty
                                ? post.caption
                                : 'Restaurant update',
                      ),
                      subtitle: (post.dishName?.trim().isNotEmpty ?? false) &&
                              post.caption.isNotEmpty
                          ? Text(post.caption)
                          : null,
                      onTap: () => openRestaurantPost(context, post),
                    ),
                  ),
              ],
            );
          },
        );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Row(
        children: [
          Icon(icon, size: 20, color: Theme.of(context).colorScheme.primary),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(text, style: Theme.of(context).textTheme.bodyMedium),
          ),
        ],
      ),
    );
  }
}

class _TabBarDelegate extends SliverPersistentHeaderDelegate {
  const _TabBarDelegate(this.tabBar, this.background);

  final TabBar tabBar;
  final Color background;

  @override
  double get minExtent => tabBar.preferredSize.height;
  @override
  double get maxExtent => tabBar.preferredSize.height;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) =>
      ColoredBox(color: background, child: tabBar);

  @override
  bool shouldRebuild(_TabBarDelegate oldDelegate) =>
      tabBar != oldDelegate.tabBar;
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: Column(
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: Navigator.of(context).canPop()
                ? const BackButton()
                : const SizedBox(height: 48),
          ),
          Expanded(
            child: Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.storefront_outlined,
                    size: 48,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    'Couldn\'t load this restaurant',
                    style: theme.textTheme.titleLarge,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextButton(
                    onPressed: onRetry,
                    child: const Text(AppStrings.retry),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
