import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../core/errors/error_text.dart';
import '../../../../core/widgets/app_snackbar.dart';
import '../../../feed/data/models/post_model.dart';
import '../../../feed/domain/entities/post.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../domain/entities/practice_restaurant.dart';
import '../providers/practice_restaurant_provider.dart';
import '../providers/restaurant_providers.dart';
import 'open_restaurant_post.dart';

final restaurantRatedPostsProvider = FutureProvider.autoDispose
    .family<List<Post>, String>((ref, restaurantId) async {
  if (restaurantId == practiceRestaurantId) {
    return (await ref.watch(practiceRestaurantProvider.future)).reviews;
  }
  final snap = await FirebaseFirestore.instance
      .collection('posts')
      .where('restaurantId', isEqualTo: restaurantId)
      .limit(60)
      .get();
  return snap.docs
      .map(PostModel.fromDoc)
      .where((p) => p.rating != null)
      .toList()
    ..sort((a, b) {
      final byRating = (b.rating ?? 0).compareTo(a.rating ?? 0);
      if (byRating != 0) return byRating;
      return (b.createdAt ?? DateTime(0)).compareTo(a.createdAt ?? DateTime(0));
    });
});

class RestaurantRatingsTab extends ConsumerWidget {
  const RestaurantRatingsTab({super.key, required this.restaurantId});

  final String restaurantId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final restaurant =
        ref.watch(restaurantControllerProvider(restaurantId)).valueOrNull;
    final me = ref.watch(currentUserProvider);
    final rated = ref.watch(restaurantRatedPostsProvider(restaurantId));

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
      children: [
        Container(
          width: double.infinity,
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: (restaurant?.isClaimed ?? false)
                ? AppColors.accentLight
                : Theme.of(context).colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Text(
            restaurantId == practiceRestaurantId
                ? 'These are example reviews. Try replying to one.'
                : (restaurant?.isClaimed ?? false)
                    ? 'Diner ratings on this listing stay here, including reviews posted before the page was claimed. The restaurant cannot remove them.'
                    : 'Unclaimed listing. These ratings come from TasteBump diners and cannot be removed by a later owner.',
            style: theme.textTheme.bodySmall,
          ),
        ),
        Text(
          'Ratings wall',
          style: GoogleFonts.fraunces(
            fontWeight: FontWeight.w800,
            fontSize: 20,
            color: theme.colorScheme.onSurface,
          ),
        ),
        const SizedBox(height: 8),
        rated.when(
          skipLoadingOnReload: true,
          loading: () => const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: CircularProgressIndicator(strokeWidth: 2.5),
            ),
          ),
          error: (e, _) => Text(
            'Ratings need a Firestore index, or try again.\n$e',
            style: theme.textTheme.bodySmall,
          ),
          data: (posts) {
            if (posts.isEmpty) {
              return Text(
                'No ratings yet. Guests who rate a plate will appear here.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              );
            }
            return Column(
              children: [
                for (final p in posts)
                  Column(
                    children: [
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: CircleAvatar(
                          backgroundColor:
                              AppColors.primary.withValues(alpha: 0.15),
                          child: Text(
                            (p.rating ?? 0).toStringAsFixed(1),
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 12,
                              color: theme.colorScheme.primary,
                            ),
                          ),
                        ),
                        title: Row(
                          children: [
                            Expanded(child: Text(p.authorName)),
                            if (p.postedAsRestaurant)
                              Icon(Icons.verified_rounded,
                                  size: 16, color: theme.colorScheme.primary),
                          ],
                        ),
                        subtitle: Text(
                          p.caption.isEmpty
                              ? (p.dishName ?? 'Rated plate')
                              : p.caption,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: restaurant?.canBeManagedBy(me?.uid) ?? false
                            ? TextButton(
                                onPressed: () =>
                                    _respond(context, ref, restaurantId, p),
                                child: const Text('Respond'),
                              )
                            : null,
                        onTap: () => openRestaurantPost(context, p),
                      ),
                      _ReviewResponse(restaurantId: restaurantId, postId: p.id),
                    ],
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

Future<void> _respond(
  BuildContext context,
  WidgetRef ref,
  String restaurantId,
  Post post,
) async {
  final practice = restaurantId == practiceRestaurantId;
  try {
    final existing = practice
        ? ref.read(practiceRestaurantProvider).valueOrNull?.replyTo(post.id)
        : (await reviewResponseDoc(restaurantId, post.id).get())
            .data()?['response'] as String?;
    if (!context.mounted) return;
    final response = await showDialog<String>(
      context: context,
      builder: (_) => _ReplyDialog(
        initialText: existing ?? '',
      ),
    );
    if (response == null || response.isEmpty) return;
    if (practice) {
      await ref
          .read(practiceRestaurantStoreProvider)
          ?.replyToReview(post.id, response);
    } else {
      await reviewResponseDoc(restaurantId, post.id).set({
        'response': response,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }
    if (context.mounted) AppSnackbar.success(context, 'Reply saved');
  } catch (e) {
    if (context.mounted) AppSnackbar.error(context, userMessageFrom(e));
  }
}

class _ReplyDialog extends StatefulWidget {
  const _ReplyDialog({required this.initialText});

  final String initialText;

  @override
  State<_ReplyDialog> createState() => _ReplyDialogState();
}

class _ReplyDialogState extends State<_ReplyDialog> {
  late final _controller = TextEditingController(text: widget.initialText);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Respond to review'),
        content: TextField(
          controller: _controller,
          autofocus: true,
          maxLength: 1000,
          maxLines: 5,
          decoration:
              const InputDecoration(hintText: 'Write a thoughtful reply'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, _controller.text.trim()),
            child: const Text('Save reply'),
          ),
        ],
      );
}

class _ReviewResponse extends ConsumerWidget {
  const _ReviewResponse({required this.restaurantId, required this.postId});

  final String restaurantId;
  final String postId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final response = ref
        .watch(
          reviewResponseProvider((restaurantId: restaurantId, postId: postId)),
        )
        .valueOrNull;
    if (response == null || response.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(56, 0, 8, 8),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text(
          'Restaurant response: $response',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ),
    );
  }
}
