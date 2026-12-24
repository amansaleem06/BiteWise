import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../app/router/routes.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../core/errors/error_text.dart';
import '../../../../core/widgets/app_snackbar.dart';
import '../../../auth/domain/entities/app_user.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../../notifications/presentation/providers/notification_providers.dart';
import '../../../reservations/domain/entities/reservation.dart';
import '../../../reservations/presentation/providers/reservation_providers.dart';
import '../../domain/entities/restaurant.dart';
import '../providers/practice_restaurant_provider.dart';
import '../providers/restaurant_providers.dart';
import 'restaurant_screen.dart';

const _card = Color(0xFF3B1015);
const _cardBorder = Color(0xFF6B3638);
const _muted = Color(0xFFD9C3BA);
const _gold = Color(0xFFE9CDA8);

/// Home of a restaurant account. It works from sign-up: until the restaurant is
/// verified, every tool opens the owner's private practice page.
class RestaurantManageScreen extends ConsumerWidget {
  const RestaurantManageScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(currentUserProvider);
    final id = me?.managedRestaurantId;
    if (me == null || id == null) return const Scaffold();
    final page = ref.watch(restaurantControllerProvider(id));
    final restaurant = page.valueOrNull;
    final waiting = ref
        .watch(restaurantReservationsProvider(id))
        .valueOrNull
        ?.where((r) => r.isUpcoming && r.status == ReservationStatus.pending)
        .length;

    void openTab(int tab) =>
        context.push(Routes.restaurantPath(id), extra: tab);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: AppColors.primaryDark,
        body: ListView(
          padding: const EdgeInsets.only(bottom: AppSpacing.xl),
          children: [
            _Header(me: me, restaurant: restaurant),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (page.hasError)
                    TextButton(
                      onPressed: () =>
                          ref.invalidate(restaurantControllerProvider(id)),
                      style: TextButton.styleFrom(foregroundColor: _gold),
                      child: const Text(
                        'Couldn\'t load your restaurant. Try again',
                      ),
                    ),
                  if (me.hasVerifiedBusiness)
                    _CopyPracticeDetails(restaurantId: id)
                  else
                    _ClaimCard(
                      pending: me.pendingClaimRestaurantId?.isNotEmpty ?? false,
                    ),
                  const SizedBox(height: AppSpacing.lg),
                  Text(
                    'Manage your restaurant',
                    style: GoogleFonts.fraunces(
                      color: _gold,
                      fontSize: 24,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (!me.hasVerifiedBusiness)
                    const Padding(
                      padding: EdgeInsets.only(top: AppSpacing.xxs),
                      child: Text(
                        'Try every tool now. Bookings and reviews are examples, '
                        'and only you can see this page.',
                        style: TextStyle(color: _muted),
                      ),
                    ),
                  const SizedBox(height: AppSpacing.md),
                  _TileRow(
                    _ManageTile(
                      icon: Icons.calendar_month_outlined,
                      title: 'Reservations',
                      subtitle: 'View and answer bookings',
                      count: waiting ?? 0,
                      onTap: () => context.push(Routes.businessReservations),
                    ),
                    _ManageTile(
                      icon: Icons.star_outline_rounded,
                      title: 'Reviews',
                      subtitle: 'Read and reply to reviews',
                      onTap: () => openTab(RestaurantScreen.reviewsTab),
                    ),
                  ),
                  _TileRow(
                    _ManageTile(
                      icon: Icons.alternate_email_rounded,
                      title: 'Tagged posts',
                      subtitle: 'Guest posts featuring you',
                      onTap: () => openTab(RestaurantScreen.taggedTab),
                    ),
                    _ManageTile(
                      icon: Icons.menu_book_outlined,
                      title: 'Menu',
                      subtitle: 'Your food and drinks',
                      onTap: () => openTab(RestaurantScreen.menuTab),
                    ),
                  ),
                  _TileRow(
                    _ManageTile(
                      icon: Icons.campaign_outlined,
                      title: 'Promotions',
                      subtitle: 'Offers and seasonal specials',
                      onTap: () => openTab(RestaurantScreen.offersTab),
                    ),
                    _ManageTile(
                      icon: Icons.location_on_outlined,
                      title: 'Details & map',
                      subtitle: 'Photos, contact and location',
                      onTap: () => _detailsOptions(context, id),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  FilledButton.icon(
                    onPressed: () => context.push(Routes.create),
                    style: FilledButton.styleFrom(
                      backgroundColor: _gold,
                      foregroundColor: AppColors.primaryDark,
                      minimumSize: const Size.fromHeight(50),
                    ),
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('New post, offer or menu item'),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  _Panel(
                    onTap: () => context.push(Routes.personalProfile),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.person_outline_rounded,
                          color: _gold,
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: _TitleAndText(
                            title: 'Your personal profile',
                            text: 'Your own posts, Taste Passport and tables '
                                'you booked',
                          ),
                        ),
                        const Icon(Icons.chevron_right_rounded, color: _gold),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _detailsOptions(BuildContext context, String id) async {
    final route = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('Edit restaurant details'),
              onTap: () => Navigator.pop(ctx, Routes.restaurantEditPath(id)),
            ),
            ListTile(
              leading: const Icon(Icons.map_outlined),
              title: const Text('Browse restaurants on the map'),
              onTap: () => Navigator.pop(ctx, Routes.businessMap),
            ),
          ],
        ),
      ),
    );
    if (route != null && context.mounted) await context.push(route);
  }
}

class _Header extends ConsumerWidget {
  const _Header({required this.me, required this.restaurant});

  final AppUser me;
  final Restaurant? restaurant;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hasUnread =
        ref.watch(hasUnreadNotificationsProvider).valueOrNull ?? false;
    final cover = restaurant?.coverUrl ?? '';
    final logo = restaurant?.logoUrl ?? '';
    final place = [
      if (restaurant?.cuisines.isNotEmpty ?? false) restaurant!.cuisines.first,
      if (restaurant?.city?.isNotEmpty ?? false) restaurant!.city!,
    ].join(' · ');

    return Stack(
      children: [
        Positioned.fill(
          child: cover.isEmpty
              ? const DecoratedBox(
                  decoration: BoxDecoration(gradient: AppColors.brandGradient),
                )
              : CachedNetworkImage(imageUrl: cover, fit: BoxFit.cover),
        ),
        const Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0x662F0808), AppColors.primaryDark],
              ),
            ),
          ),
        ),
        SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.xs,
              AppSpacing.xxs,
              AppSpacing.lg,
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'TasteBump',
                        style: GoogleFonts.fraunces(
                          color: AppColors.cream,
                          fontSize: 24,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Notifications',
                      color: AppColors.cream,
                      onPressed: () => context.push(Routes.notifications),
                      icon: Badge(
                        isLabelVisible: hasUnread,
                        smallSize: 8,
                        child: const Icon(Icons.notifications_none_rounded),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Settings',
                      color: AppColors.cream,
                      onPressed: () => context.push(Routes.settings),
                      icon: const Icon(Icons.settings_outlined),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xxl),
                Row(
                  children: [
                    CircleAvatar(
                      radius: 42,
                      backgroundColor: AppColors.primaryLight,
                      backgroundImage: logo.isEmpty
                          ? null
                          : CachedNetworkImageProvider(logo),
                      child: logo.isEmpty
                          ? const Icon(
                              Icons.storefront_rounded,
                              size: 36,
                              color: AppColors.primaryDark,
                            )
                          : null,
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'RESTAURANT WORKSPACE',
                            style: TextStyle(
                              color: _muted,
                              fontSize: 11,
                              letterSpacing: 1.6,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  restaurant?.name ??
                                      me.businessName ??
                                      'Your restaurant',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: GoogleFonts.fraunces(
                                    color: AppColors.cream,
                                    fontSize: 27,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              if (me.hasVerifiedBusiness)
                                const Padding(
                                  padding: EdgeInsets.only(left: 6),
                                  child: Icon(
                                    Icons.verified_rounded,
                                    color: _gold,
                                    semanticLabel: 'Verified',
                                  ),
                                ),
                            ],
                          ),
                          Text(
                            place.isNotEmpty
                                ? place
                                : me.hasVerifiedBusiness
                                    ? 'Verified restaurant'
                                    : 'Not verified yet',
                            style: const TextStyle(color: _muted),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _ClaimCard extends StatelessWidget {
  const _ClaimCard({required this.pending});

  final bool pending;

  @override
  Widget build(BuildContext context) => _Panel(
        color: AppColors.primaryLight,
        onTap: () => context.push(Routes.businessSetup),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.storefront_outlined,
                  size: 34,
                  color: AppColors.primaryDark,
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: _TitleAndText(
                    title: pending
                        ? 'Claim under review'
                        : 'Claim your restaurant',
                    text: pending
                        ? 'We\'re checking your proof. Guests can tag, book and see '
                            'your page once it\'s approved.'
                        : 'Optional. Once approved, guests can tag you and book, '
                            'and your posts go public.',
                    titleColor: AppColors.primaryDark,
                    textColor: AppColors.textSecondaryLight,
                  ),
                ),
                const Icon(
                  Icons.chevron_right_rounded,
                  color: AppColors.primaryDark,
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            Row(
              children: [
                const _Stage(label: '1. Look around', reached: true),
                const SizedBox(width: AppSpacing.xs),
                _Stage(label: '2. Under review', reached: pending),
                const SizedBox(width: AppSpacing.xs),
                const _Stage(label: '3. Open to guests', reached: false),
              ],
            ),
          ],
        ),
      );
}

class _Stage extends StatelessWidget {
  const _Stage({required this.label, required this.reached});

  final String label;
  final bool reached;

  @override
  Widget build(BuildContext context) => Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              height: 4,
              decoration: BoxDecoration(
                color: reached ? AppColors.primary : const Color(0xFFCDB9A6),
                borderRadius: BorderRadius.circular(AppRadius.pill),
              ),
            ),
            const SizedBox(height: AppSpacing.xxs),
            Text(
              label,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: AppColors.primaryDark,
                    fontWeight: reached ? FontWeight.w800 : FontWeight.w500,
                  ),
            ),
          ],
        ),
      );
}

/// Offers to move what the owner wrote while practising to the verified page.
class _CopyPracticeDetails extends ConsumerStatefulWidget {
  const _CopyPracticeDetails({required this.restaurantId});

  final String restaurantId;

  @override
  ConsumerState<_CopyPracticeDetails> createState() =>
      _CopyPracticeDetailsState();
}

class _CopyPracticeDetailsState extends ConsumerState<_CopyPracticeDetails> {
  var _busy = false;

  Future<void> _copy(Restaurant from, Restaurant to) async {
    setState(() => _busy = true);
    try {
      await ref
          .read(restaurantControllerProvider(widget.restaurantId).notifier)
          .updatePage(
            description: from.description ?? to.description ?? '',
            website: from.website ?? to.website ?? '',
            phone: from.phone ?? to.phone ?? '',
            menuNotes: from.menuNotes ?? to.menuNotes ?? '',
            logoUrl: from.logoUrl,
            coverUrl: from.coverUrl,
          );
      await _done();
      if (mounted) AppSnackbar.success(context, 'Restaurant page updated');
    } catch (e) {
      if (mounted) AppSnackbar.error(context, userMessageFrom(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _done() async =>
      ref.read(practiceRestaurantStoreProvider)?.save({'copied': true});

  @override
  Widget build(BuildContext context) {
    final practice = ref.watch(practiceRestaurantProvider).valueOrNull;
    final page = ref
        .watch(restaurantControllerProvider(widget.restaurantId))
        .valueOrNull;
    if (practice == null ||
        page == null ||
        !practice.hasDetails ||
        practice.data['copied'] == true) {
      return const SizedBox.shrink();
    }
    return _Panel(
      color: AppColors.primaryLight,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _TitleAndText(
            title: 'You\'re verified!',
            text: 'Use the photos, menu and details from your practice page on '
                'your public page? They replace what is there now.',
            titleColor: AppColors.primaryDark,
            textColor: AppColors.textSecondaryLight,
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: _busy ? null : _done,
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.primaryDark,
                ),
                child: const Text('No thanks'),
              ),
              FilledButton(
                onPressed:
                    _busy ? null : () => _copy(practice.restaurant, page),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: AppColors.cream,
                ),
                child: const Text('Use them'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TileRow extends StatelessWidget {
  const _TileRow(this.first, this.second);

  final Widget first;
  final Widget second;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.sm),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: first),
              const SizedBox(width: AppSpacing.sm),
              Expanded(child: second),
            ],
          ),
        ),
      );
}

class _ManageTile extends StatelessWidget {
  const _ManageTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.count = 0,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final int count;

  @override
  Widget build(BuildContext context) => _Panel(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: _gold, size: 28),
                const Spacer(),
                if (count > 0)
                  Badge(
                    label: Text('$count'),
                    backgroundColor: const Color(0xFFA23B42),
                    textColor: Colors.white,
                    largeSize: 24,
                    padding: const EdgeInsets.symmetric(horizontal: 9),
                  )
                else
                  const Icon(Icons.chevron_right_rounded, color: _gold),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            _TitleAndText(title: title, text: subtitle),
          ],
        ),
      );
}

class _TitleAndText extends StatelessWidget {
  const _TitleAndText({
    required this.title,
    required this.text,
    this.titleColor = AppColors.cream,
    this.textColor = _muted,
  });

  final String title;
  final String text;
  final Color titleColor;
  final Color textColor;

  @override
  Widget build(BuildContext context) {
    final styles = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(title, style: styles.titleMedium?.copyWith(color: titleColor)),
        const SizedBox(height: 2),
        Text(text, style: styles.bodySmall?.copyWith(color: textColor)),
      ],
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.child, this.onTap, this.color = _card});

  final Widget child;
  final VoidCallback? onTap;
  final Color color;

  @override
  Widget build(BuildContext context) => Material(
        color: color,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          side: const BorderSide(color: _cardBorder),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: child,
          ),
        ),
      );
}
