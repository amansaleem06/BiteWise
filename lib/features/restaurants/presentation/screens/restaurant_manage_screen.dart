import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router/routes.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../../reservations/domain/entities/reservation.dart';
import '../../../reservations/presentation/providers/reservation_providers.dart';
import '../providers/restaurant_providers.dart';
import 'restaurant_screen.dart';

/// Restaurant workspace home. The reservations badge counts live requests
/// that still need an answer.
class RestaurantManageScreen extends ConsumerWidget {
  const RestaurantManageScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(currentUserProvider);
    final id = me?.ownedRestaurantId;
    final restaurant = id == null || id.isEmpty
        ? null
        : ref.watch(restaurantControllerProvider(id)).valueOrNull;
    final verified = me?.hasVerifiedBusiness == true && id?.isNotEmpty == true;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Manage your restaurant'),
        actions: [
          IconButton(
            tooltip: 'Settings',
            onPressed: () => context.push(Routes.settings),
            icon: const Icon(Icons.settings_outlined),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 110),
        children: [
          if (!verified)
            Card(
              color: AppColors.accentLight,
              child: ListTile(
                contentPadding: const EdgeInsets.all(14),
                leading: const Icon(Icons.storefront_outlined, size: 30),
                title: Text(
                  me?.pendingClaimRestaurantId?.isNotEmpty == true
                      ? 'Claim under review'
                      : 'Claim your restaurant',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                subtitle: Text(me?.pendingClaimRestaurantId?.isNotEmpty == true
                    ? 'Your listing and owner tools become available after verification.'
                    : 'Find your existing Maps listing and submit ownership proof.'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => context.push(Routes.businessSetup),
              ),
            )
          else if (restaurant != null) ...[
            Text(restaurant.name,
                style: Theme.of(context).textTheme.headlineSmall),
            if (restaurant.address?.isNotEmpty == true)
              Padding(
                padding: const EdgeInsets.only(top: 4, bottom: 14),
                child: Text(restaurant.address!),
              ),
          ],
          const SizedBox(height: AppSpacing.md),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            childAspectRatio: 1.24,
            children: [
              _ManageTile(
                icon: Icons.calendar_month_outlined,
                title: 'Reservations',
                subtitle: 'View and manage bookings',
                count: verified
                    ? ref
                        .watch(restaurantReservationsProvider(id!))
                        .valueOrNull
                        ?.where(
                          (r) =>
                              r.isUpcoming &&
                              r.status == ReservationStatus.pending,
                        )
                        .length
                    : null,
                enabled: verified,
                onTap: () => context.push(Routes.businessReservations),
              ),
              _ManageTile(
                icon: Icons.star_outline_rounded,
                title: 'Reviews',
                subtitle: 'Read customer feedback',
                enabled: verified,
                onTap: () => _openRestaurantTab(
                    context, id!, RestaurantScreen.reviewsTab),
              ),
              _ManageTile(
                icon: Icons.alternate_email_rounded,
                title: 'Tagged posts',
                subtitle: 'Customer posts featuring you',
                enabled: verified,
                onTap: () => _openRestaurantTab(
                    context, id!, RestaurantScreen.taggedTab),
              ),
              _ManageTile(
                icon: Icons.menu_book_outlined,
                title: 'Menu',
                subtitle: 'Update food and drink details',
                enabled: verified,
                onTap: () =>
                    _openRestaurantTab(context, id!, RestaurantScreen.menuTab),
              ),
              _ManageTile(
                icon: Icons.campaign_outlined,
                title: 'Promotions',
                subtitle: 'Offers and seasonal specials',
                enabled: verified,
                onTap: () => _openRestaurantTab(
                    context, id!, RestaurantScreen.offersTab),
              ),
              _ManageTile(
                icon: Icons.location_on_outlined,
                title: 'Location & Map',
                subtitle: 'Find or update your listing',
                enabled: true,
                onTap: () => _locationOptions(context, verified ? id : null),
              ),
            ],
          ),
          if (verified) ...[
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: () => context.push(Routes.create),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Create post, offer or menu update'),
            ),
            const SizedBox(height: AppSpacing.sm),
            OutlinedButton.icon(
              onPressed: () => context.push(Routes.restaurantPath(id!)),
              icon: const Icon(Icons.storefront_outlined),
              label: const Text('View restaurant profile'),
            ),
          ],
        ],
      ),
    );
  }

  void _openRestaurantTab(BuildContext context, String id, int tab) =>
      context.push(Routes.restaurantPath(id), extra: tab);

  Future<void> _locationOptions(
      BuildContext context, String? restaurantId) async {
    final choice = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.map_outlined),
            title: const Text('Browse nearby restaurants'),
            onTap: () => Navigator.pop(ctx, 0),
          ),
          ListTile(
            leading: const Icon(Icons.edit_location_alt_outlined),
            title: Text(restaurantId == null
                ? 'Find and claim your restaurant'
                : 'Edit restaurant location'),
            onTap: () => Navigator.pop(ctx, 1),
          ),
        ]),
      ),
    );
    if (!context.mounted || choice == null) return;
    if (choice == 0) {
      context.push(Routes.businessMap);
    } else if (restaurantId == null) {
      context.push(Routes.businessSetup);
    } else {
      context.push(Routes.restaurantEditPath(restaurantId));
    }
  }
}

class _ManageTile extends StatelessWidget {
  const _ManageTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.enabled,
    required this.onTap,
    this.count,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool enabled;
  final VoidCallback onTap;
  final int? count;

  @override
  Widget build(BuildContext context) => Card(
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: enabled ? onTap : null,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Icon(icon,
                      color: enabled
                          ? Theme.of(context).colorScheme.primary
                          : Theme.of(context).disabledColor),
                  const Spacer(),
                  if ((count ?? 0) > 0)
                    CircleAvatar(
                      radius: 13,
                      backgroundColor: AppColors.primary,
                      child: Text(
                        '$count',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                        ),
                      ),
                    ),
                ]),
                const Spacer(),
                Text(title, style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 3),
                Text(subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
        ),
      );
}
