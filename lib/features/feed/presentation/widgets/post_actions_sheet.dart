import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_spacing.dart';
import '../../../../core/errors/error_text.dart';
import '../../../../core/widgets/app_snackbar.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../../comments/presentation/providers/comment_providers.dart';
import '../../../connect/presentation/providers/connect_providers.dart';
import '../../../connect/presentation/widgets/connect_sheet.dart';
import '../../../profile/presentation/providers/profile_providers.dart';
import '../../../restaurants/presentation/providers/restaurant_providers.dart';
import '../../../safety/domain/repositories/safety_repository.dart';
import '../../../safety/presentation/widgets/safety_actions.dart';
import '../../domain/entities/post.dart';
import '../providers/feed_providers.dart';

/// Overflow menu for a plate: save, repost, delete, mention moderation.
class PostActionsSheet extends ConsumerWidget {
  const PostActionsSheet({
    super.key,
    required this.post,
    required this.pageContext,
    this.feedTab,
    this.onDeleted,
  });

  final Post post;

  /// Page under the sheet — used for snackbars after the sheet closes.
  final BuildContext pageContext;
  final FeedTab? feedTab;
  final VoidCallback? onDeleted;

  static Future<void> show(
    BuildContext context, {
    required Post post,
    FeedTab? feedTab,
    VoidCallback? onDeleted,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (_) => PostActionsSheet(
        post: post,
        pageContext: context,
        feedTab: feedTab,
        onDeleted: onDeleted,
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(currentUserProvider);
    final isAuthor = me != null && me.uid == post.authorId;
    final ownsPage = me != null &&
        post.postedAsRestaurant &&
        post.asRestaurantId != null &&
        me.ownedRestaurantId == post.asRestaurantId;
    final canDelete = isAuthor || ownsPage;
    final ownsTaggedRestaurant = me != null &&
        post.isMention &&
        post.restaurantId.isNotEmpty &&
        me.ownedRestaurantId == post.restaurantId;

    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: Icon(
              post.isBookmarkedByMe
                  ? Icons.bookmark_rounded
                  : Icons.bookmark_border,
            ),
            title: Text(post.isBookmarkedByMe ? 'Remove save' : 'Save plate'),
            onTap: () {
              Navigator.pop(context);
              if (feedTab != null) {
                ref
                    .read(feedControllerProvider(feedTab!).notifier)
                    .toggleBookmark(post.id);
              } else {
                ref
                    .read(feedRepositoryProvider)
                    .setBookmarked(post.id, bookmarked: !post.isBookmarkedByMe);
              }
            },
          ),
          ListTile(
            leading: Icon(
              post.isRepostedByMe
                  ? Icons.repeat_on_rounded
                  : Icons.repeat_rounded,
            ),
            title: Text(
              post.isRepostedByMe ? 'Undo repost' : 'Repost to Plate',
            ),
            onTap: () {
              Navigator.pop(context);
              if (feedTab != null) {
                ref
                    .read(feedControllerProvider(feedTab!).notifier)
                    .toggleRepost(post.id);
              } else {
                ref
                    .read(feedRepositoryProvider)
                    .setReposted(post.id, reposted: !post.isRepostedByMe);
              }
            },
          ),
          if (post.restaurantId.isNotEmpty && ref.watch(canConnectProvider))
            ListTile(
              leading: const Icon(Icons.group_add_outlined),
              title: const Text('Go here with a friend'),
              onTap: () {
                Navigator.pop(context);
                ConnectSheet.show(
                  pageContext,
                  restaurantId: post.restaurantId,
                  restaurantName: post.restaurantName,
                );
              },
            ),
          if (post.isShared && (isAuthor || me?.uid == post.companionId))
            ListTile(
              leading: const Icon(Icons.person_remove_outlined),
              title: Text(
                isAuthor
                    ? 'Remove ${post.companionName ?? 'your friend'} from this post'
                    : 'Remove me from this post',
              ),
              onTap: () => _removeTag(context),
            ),
          if (ownsTaggedRestaurant) ...[
            if (!post.mentionApproved || post.mentionHidden)
              ListTile(
                leading: const Icon(Icons.check_circle_outline_rounded),
                title: const Text('Show on restaurant page'),
                subtitle: const Text('Diners will see this tag in Mentions'),
                onTap: () async {
                  Navigator.pop(context);
                  await _moderate(
                    pageContext,
                    ref,
                    approved: true,
                    hidden: false,
                  );
                },
              ),
            if (!post.mentionHidden)
              ListTile(
                leading: const Icon(Icons.visibility_off_outlined),
                title: const Text('Hide from restaurant page'),
                onTap: () async {
                  Navigator.pop(context);
                  await _moderate(
                    pageContext,
                    ref,
                    approved: false,
                    hidden: true,
                  );
                },
              ),
          ],
          if (!isAuthor && post.authorId.isNotEmpty) ...[
            ListTile(
              leading: const Icon(Icons.flag_outlined),
              title: const Text('Report post'),
              onTap: () {
                final container = ProviderScope.containerOf(
                  context,
                  listen: false,
                );
                Navigator.pop(context);
                SafetyActions.report(
                  pageContext,
                  container,
                  type: ReportTargetType.post,
                  targetId: post.id,
                  targetUserId: post.authorId,
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.block_rounded),
              title: const Text('Block user'),
              onTap: () {
                final container = ProviderScope.containerOf(
                  context,
                  listen: false,
                );
                Navigator.pop(context);
                SafetyActions.blockUser(
                  pageContext,
                  container,
                  uid: post.authorId,
                  name: post.publicAuthorName,
                );
              },
            ),
          ],
          if (canDelete)
            ListTile(
              leading: Icon(
                Icons.delete_outline_rounded,
                color: Theme.of(context).colorScheme.error,
              ),
              title: Text(
                'Delete post',
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
              onTap: () => _delete(context, ref),
            ),
          const SizedBox(height: AppSpacing.sm),
        ],
      ),
    );
  }

  Future<void> _removeTag(BuildContext sheetContext) async {
    final container = ProviderScope.containerOf(sheetContext, listen: false);
    Navigator.pop(sheetContext);
    try {
      await container.read(connectRepositoryProvider).removeTag(post.id);
      container.invalidate(postDetailProvider(post.id));
      for (final uid in [post.authorId, post.companionId!]) {
        container.invalidate(sameTableProvider(uid));
      }
      for (final tab in FeedTab.values) {
        container.invalidate(feedControllerProvider(tab));
      }
      if (pageContext.mounted) {
        AppSnackbar.success(pageContext, 'Removed from Same Table');
      }
    } catch (e) {
      if (pageContext.mounted) {
        AppSnackbar.error(pageContext, userMessageFrom(e));
      }
    }
  }

  Future<void> _delete(BuildContext sheetContext, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: sheetContext,
      useRootNavigator: true,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete this post?'),
        content: const Text(
          'This removes the post from the feed and profiles. This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !sheetContext.mounted) return;

    try {
      if (feedTab != null) {
        await ref
            .read(feedControllerProvider(feedTab!).notifier)
            .deletePost(post.id);
      } else {
        await ref.read(feedRepositoryProvider).deletePost(post.id);
      }
      ref.invalidate(feedControllerProvider(FeedTab.forYou));
      ref.invalidate(feedControllerProvider(FeedTab.following));
      ref.invalidate(feedControllerProvider(FeedTab.palette));
      ref.invalidate(userPostsProvider(post.authorId));
      ref.invalidate(sameTableProvider(post.authorId));
      if (post.restaurantId.isNotEmpty) {
        ref.invalidate(restaurantPostsProvider(post.restaurantId));
        ref.invalidate(restaurantControllerProvider(post.restaurantId));
      }
      if (sheetContext.mounted) Navigator.pop(sheetContext);
      if (pageContext.mounted) {
        AppSnackbar.success(pageContext, 'Post deleted');
      }
      onDeleted?.call();
    } catch (e) {
      if (pageContext.mounted) {
        AppSnackbar.error(pageContext, userMessageFrom(e));
      }
    }
  }

  Future<void> _moderate(
    BuildContext context,
    WidgetRef ref, {
    required bool approved,
    required bool hidden,
  }) async {
    try {
      await ref.read(feedRepositoryProvider).moderateMention(
            post.id,
            approved: approved,
            hidden: hidden,
          );
      if (post.restaurantId.isNotEmpty) {
        ref.invalidate(restaurantPostsProvider(post.restaurantId));
      }
      ref.invalidate(feedControllerProvider(FeedTab.forYou));
      if (context.mounted) {
        AppSnackbar.success(
          context,
          hidden ? 'Hidden from your page' : 'Showing on Mentions',
        );
      }
    } catch (e) {
      if (context.mounted) {
        AppSnackbar.error(context, userMessageFrom(e));
      }
    }
  }
}
