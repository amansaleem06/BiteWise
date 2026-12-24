import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../app/theme/app_spacing.dart';
import '../../../../core/errors/error_text.dart';
import '../../../../core/widgets/app_empty_state.dart';
import '../../../../core/widgets/app_snackbar.dart';
import '../../../../core/widgets/async_error_view.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../../restaurants/domain/entities/practice_restaurant.dart';
import '../../../restaurants/presentation/providers/practice_restaurant_provider.dart';
import '../../domain/entities/reservation.dart';
import '../providers/reservation_providers.dart';

/// Bookings for the signed-in owner's restaurant, updated live.
class RestaurantReservationsScreen extends ConsumerWidget {
  const RestaurantReservationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(currentUserProvider);
    final restaurantId = me?.managedRestaurantId ?? '';

    return Scaffold(
      appBar: AppBar(
        title: const Text('Reservations'),
        actions: [
          if (restaurantId == practiceRestaurantId)
            TextButton(
              onPressed: () async {
                try {
                  await ref
                      .read(practiceRestaurantStoreProvider)
                      ?.resetBookings();
                } catch (e) {
                  if (context.mounted) {
                    AppSnackbar.error(context, userMessageFrom(e));
                  }
                }
              },
              child: const Text('Reset examples'),
            ),
        ],
      ),
      body: restaurantId.isEmpty
          ? const AppEmptyState(
              icon: Icons.storefront_outlined,
              title: 'For restaurant accounts',
              subtitle: 'Sign in with a restaurant account to manage bookings.',
            )
          : ref.watch(restaurantReservationsProvider(restaurantId)).when(
                skipLoadingOnReload: true,
                loading: () => const Center(
                  child: CircularProgressIndicator(strokeWidth: 2.5),
                ),
                error: (error, stack) => AsyncErrorView(
                  error: error,
                  stackTrace: stack,
                  title: 'Couldn\'t load reservations',
                  onRetry: () => ref
                      .invalidate(restaurantReservationsProvider(restaurantId)),
                ),
                data: (all) => _Bookings(all: all),
              ),
    );
  }
}

class _Bookings extends StatelessWidget {
  const _Bookings({required this.all});

  final List<Reservation> all;

  @override
  Widget build(BuildContext context) {
    if (all.isEmpty) {
      return const AppEmptyState(
        icon: Icons.calendar_month_outlined,
        title: 'No upcoming reservations',
        subtitle: 'New requests from diners appear here.',
      );
    }
    bool needsReply(Reservation r) =>
        r.isUpcoming && r.status == ReservationStatus.pending;
    final sections = [
      ('Needs your reply', all.where(needsReply).toList()),
      (
        'Confirmed',
        all.where((r) => r.status == ReservationStatus.confirmed).toList(),
      ),
      (
        'Other',
        all
            .where(
              (r) => !needsReply(r) && r.status != ReservationStatus.confirmed,
            )
            .toList(),
      ),
    ];
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.md),
      children: [
        for (final (title, items) in sections)
          if (items.isNotEmpty) ...[
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: AppSpacing.xs),
            for (final item in items)
              _BookingCard(
                key: ValueKey(item.id),
                reservation: item,
                canRespond: needsReply(item),
              ),
            const SizedBox(height: AppSpacing.md),
          ],
      ],
    );
  }
}

class _BookingCard extends ConsumerStatefulWidget {
  const _BookingCard({
    super.key,
    required this.reservation,
    required this.canRespond,
  });

  final Reservation reservation;
  final bool canRespond;

  @override
  ConsumerState<_BookingCard> createState() => _BookingCardState();
}

class _BookingCardState extends ConsumerState<_BookingCard> {
  var _busy = false;

  Future<void> _respond({required bool accept}) async {
    setState(() => _busy = true);
    try {
      final id = widget.reservation.id;
      if (isPracticeId(id)) {
        await ref
            .read(practiceRestaurantStoreProvider)
            ?.answerBooking(id, accept: accept);
      } else {
        await ref
            .read(reservationRepositoryProvider)
            .respond(id, accept: accept);
      }
      if (mounted) {
        AppSnackbar.success(
          context,
          accept ? 'Reservation confirmed' : 'Reservation declined',
        );
      }
    } catch (e) {
      if (mounted) AppSnackbar.error(context, userMessageFrom(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final r = widget.reservation;
    final guests = r.partySize == 1 ? '1 guest' : '${r.partySize} guests';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    r.userName.trim().isEmpty ? 'Guest' : r.userName,
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
                Text(r.status.label, style: theme.textTheme.labelMedium),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              '${DateFormat.MMMEd().add_jm().format(r.dateTime)} · $guests',
              style: theme.textTheme.bodyMedium,
            ),
            if (r.note?.trim().isNotEmpty ?? false) ...[
              const SizedBox(height: AppSpacing.xs),
              Text('Note: ${r.note}', style: theme.textTheme.bodyMedium),
            ],
            if (widget.canRespond) ...[
              const SizedBox(height: AppSpacing.sm),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: _busy ? null : () => _respond(accept: false),
                    child: const Text('Decline'),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  FilledButton(
                    onPressed: _busy ? null : () => _respond(accept: true),
                    child: const Text('Confirm'),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
