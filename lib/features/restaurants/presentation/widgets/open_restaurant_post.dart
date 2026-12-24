import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router/routes.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../core/errors/error_text.dart';
import '../../../../core/widgets/app_snackbar.dart';
import '../../../feed/domain/entities/post.dart';
import '../../domain/entities/practice_restaurant.dart';
import '../providers/practice_restaurant_provider.dart';

/// Opens a post from a restaurant page. Practice posts are not public, so they
/// open in a sheet instead of the shared post screen.
void openRestaurantPost(BuildContext context, Post post) {
  if (!isPracticeId(post.id)) {
    context.push(Routes.postPath(post.id));
    return;
  }
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _PracticePostSheet(post: post),
  );
}

class _PracticePostSheet extends ConsumerWidget {
  const _PracticePostSheet({required this.post});

  final Post post;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        0,
        AppSpacing.md,
        AppSpacing.lg,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final media in post.media)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(AppRadius.lg),
                child: CachedNetworkImage(imageUrl: media.url),
              ),
            ),
          Text(
            post.dishName ?? post.publicAuthorName,
            style: theme.textTheme.titleLarge,
          ),
          if (post.caption.isNotEmpty) Text(post.caption),
          const SizedBox(height: AppSpacing.sm),
          Text(
            post.postedAsRestaurant
                ? 'Only you can see this practice post.'
                : 'This is an example. No real guest wrote it.',
            style: theme.textTheme.bodySmall,
          ),
          if (post.postedAsRestaurant)
            TextButton(
              onPressed: () async {
                try {
                  await ref
                      .read(practiceRestaurantStoreProvider)
                      ?.deletePost(post.id);
                  if (context.mounted) Navigator.pop(context);
                } catch (e) {
                  if (context.mounted) {
                    AppSnackbar.error(context, userMessageFrom(e));
                  }
                }
              },
              child: const Text('Delete practice post'),
            ),
        ],
      ),
    );
  }
}
