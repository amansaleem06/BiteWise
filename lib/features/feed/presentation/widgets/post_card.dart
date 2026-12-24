import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../app/router/routes.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../core/utils/formatters.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../../safety/presentation/providers/safety_providers.dart';
import '../../domain/entities/post.dart';
import 'media_carousel.dart';

/// Editorial Taste Stage plate — media hero + score badge + action tray.
class PostCard extends ConsumerWidget {
  const PostCard({
    super.key,
    required this.post,
    required this.onLike,
    required this.onBookmark,
    this.onComment,
    this.onShare,
    this.onRepost,
    this.onRestaurantTap,
    this.onAuthorTap,
    this.onOpenActions,
  });

  final Post post;
  final VoidCallback onLike;
  final VoidCallback onBookmark;
  final VoidCallback? onComment;
  final VoidCallback? onShare;
  final VoidCallback? onRepost;
  final VoidCallback? onRestaurantTap;
  final VoidCallback? onAuthorTap;
  final VoidCallback? onOpenActions;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final surface = theme.colorScheme.surface;
    final me = ref.watch(currentUserProvider);
    final authorPhotoUrl = me?.uid == post.authorId && !post.postedAsRestaurant
        ? me?.photoUrl
        : post.authorPhotoUrl;

    return Container(
      margin: const EdgeInsets.fromLTRB(
        AppSpacing.sm,
        0,
        AppSpacing.sm,
        AppSpacing.md,
      ),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(AppRadius.xxl),
        border: Border.all(
          color: theme.colorScheme.outline.withValues(alpha: 0.45),
        ),
        boxShadow: [
          BoxShadow(
            color: theme.brightness == Brightness.dark
                ? Colors.black.withValues(alpha: 0.35)
                : AppColors.charcoal.withValues(alpha: 0.08),
            blurRadius: 20,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 8, 8),
            child: Row(
              children: [
                GestureDetector(
                  onTap: onAuthorTap,
                  child: CircleAvatar(
                    radius: 18,
                    backgroundColor: AppColors.primary.withValues(alpha: 0.15),
                    backgroundImage: authorPhotoUrl != null
                        ? NetworkImage(authorPhotoUrl)
                        : null,
                    child: authorPhotoUrl == null
                        ? Text(
                            post.publicAuthorName.isNotEmpty
                                ? post.publicAuthorName[0].toUpperCase()
                                : '?',
                            style: TextStyle(
                              color: theme.colorScheme.onSurface,
                              fontWeight: FontWeight.w800,
                            ),
                          )
                        : null,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: GestureDetector(
                              onTap: onAuthorTap,
                              child: Text(
                                post.publicAuthorName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.sourceSans3(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 15,
                                  color: theme.colorScheme.onSurface,
                                ),
                              ),
                            ),
                          ),
                          if (post.isShared)
                            Flexible(child: _Companion(post: post)),
                        ],
                      ),
                      if (post.hasRestaurant && !post.postedAsRestaurant)
                        GestureDetector(
                          onTap: onRestaurantTap,
                          child: Text(
                            post.restaurantName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.sourceSans3(
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                              color: theme.colorScheme.primary,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                if (post.postedAsRestaurant)
                  Padding(
                    padding: const EdgeInsets.only(right: 4),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Text(
                        post.pageKind == PagePostKind.plate
                            ? 'Page'
                            : post.pageKind.label,
                        style: GoogleFonts.sourceSans3(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: theme.colorScheme.primary,
                        ),
                      ),
                    ),
                  ),
                if (post.postedAsRestaurant)
                  Padding(
                    padding: const EdgeInsets.only(right: 4),
                    child: Icon(
                      Icons.verified_rounded,
                      color: theme.colorScheme.primary,
                      size: 20,
                    ),
                  ),
                IconButton(
                  onPressed: onOpenActions,
                  tooltip: 'Post options',
                  icon: Icon(
                    Icons.more_horiz_rounded,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          Stack(
            children: [
              MediaCarousel(
                media: post.media,
                onDoubleTap: post.isLikedByMe ? null : onLike,
              ),
              if (post.postedAsRestaurant &&
                  post.pageKind == PagePostKind.promo &&
                  post.hasRestaurant)
                Positioned(
                  left: 12,
                  bottom: 12,
                  child: Material(
                    color: AppColors.primary.withValues(alpha: 0.92),
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                    child: InkWell(
                      onTap: onRestaurantTap,
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 44),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.link_rounded,
                                color: AppColors.cream,
                                size: 16,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                'Get yours here',
                                style: GoogleFonts.sourceSans3(
                                  color: AppColors.cream,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              if (post.rating != null)
                Positioned(
                  right: 12,
                  bottom: 12,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.92),
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.star_rounded,
                          color: AppColors.ratingStar,
                          size: 16,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          post.rating!.toStringAsFixed(1),
                          style: GoogleFonts.sourceSans3(
                            color: AppColors.cream,
                            fontWeight: FontWeight.w800,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 6, 8, 4),
            child: Row(
              children: [
                _TrayAction(
                  semanticLabel: post.isLikedByMe ? 'Unlike post' : 'Like post',
                  icon: post.isLikedByMe
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  color: post.isLikedByMe
                      ? theme.colorScheme.primary
                      : theme.colorScheme.onSurface,
                  label: post.likeCount > 0
                      ? Formatters.compactCount(post.likeCount)
                      : null,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    onLike();
                  },
                ),
                _TrayAction(
                  semanticLabel: 'Comments',
                  icon: Icons.mode_comment_outlined,
                  color: theme.colorScheme.onSurface,
                  label: post.commentCount > 0
                      ? Formatters.compactCount(post.commentCount)
                      : null,
                  onTap: onComment,
                ),
                _TrayAction(
                  semanticLabel: 'Share post',
                  icon: Icons.ios_share_rounded,
                  color: theme.colorScheme.onSurface,
                  label: post.shareCount > 0
                      ? Formatters.compactCount(post.shareCount)
                      : null,
                  onTap: onShare,
                ),
                _TrayAction(
                  semanticLabel: post.isRepostedByMe ? 'Undo repost' : 'Repost',
                  icon: post.isRepostedByMe
                      ? Icons.repeat_on_rounded
                      : Icons.repeat_rounded,
                  color: post.isRepostedByMe
                      ? AppColors.accent
                      : theme.colorScheme.onSurface,
                  onTap: onRepost,
                ),
                const Spacer(),
                _TrayAction(
                  semanticLabel:
                      post.isBookmarkedByMe ? 'Remove saved post' : 'Save post',
                  icon: post.isBookmarkedByMe
                      ? Icons.bookmark_rounded
                      : Icons.bookmark_border_rounded,
                  color: post.isBookmarkedByMe
                      ? theme.colorScheme.primary
                      : theme.colorScheme.onSurface,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    onBookmark();
                  },
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (post.dishName != null && post.dishName!.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      post.dishName!,
                      style: GoogleFonts.fraunces(
                        fontWeight: FontWeight.w700,
                        fontSize: 16,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                  ),
                if (post.price != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(
                      Formatters.price(post.price!, post.currencyCode),
                      style: GoogleFonts.sourceSans3(
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                        color: theme.colorScheme.primary,
                      ),
                    ),
                  ),
                if (post.caption.isNotEmpty)
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: '${post.publicAuthorName} ',
                          style: GoogleFonts.sourceSans3(
                            fontWeight: FontWeight.w800,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                        TextSpan(
                          text: post.caption,
                          style: GoogleFonts.sourceSans3(
                            color: theme.colorScheme.onSurface
                                .withValues(alpha: 0.9),
                          ),
                        ),
                      ],
                    ),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),
                if (post.hasCommentPreview) ...[
                  const SizedBox(height: 8),
                  GestureDetector(
                    onTap: onComment,
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surfaceContainerHighest
                            .withValues(alpha: 0.55),
                        borderRadius: BorderRadius.circular(AppRadius.md),
                      ),
                      child: Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text:
                                  '${post.previewCommentAuthor ?? 'Comment'} ',
                              style: GoogleFonts.sourceSans3(
                                fontWeight: FontWeight.w800,
                                fontSize: 13,
                                color: theme.colorScheme.onSurface,
                              ),
                            ),
                            TextSpan(
                              text: post.previewCommentText!,
                              style: GoogleFonts.sourceSans3(
                                fontSize: 13,
                                color: theme.colorScheme.onSurface
                                    .withValues(alpha: 0.85),
                              ),
                            ),
                            if (post.commentCount > 1)
                              TextSpan(
                                text: '  · View all ${post.commentCount}',
                                style: GoogleFonts.sourceSans3(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: theme.colorScheme.primary,
                                ),
                              ),
                          ],
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ] else if (post.commentCount > 0) ...[
                  const SizedBox(height: 6),
                  GestureDetector(
                    onTap: onComment,
                    child: Text(
                      'View ${post.commentCount} comment${post.commentCount == 1 ? '' : 's'}',
                      style: GoogleFonts.sourceSans3(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                        color: theme.colorScheme.primary,
                      ),
                    ),
                  ),
                ],
                if (post.tags.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (var i = 0; i < post.tags.length && i < 4; i++)
                        _TagPill(label: post.tags[i]),
                    ],
                  ),
                ],
                const SizedBox(height: 6),
                Text(
                  Formatters.relativeTime(post.createdAt),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// "with Mina" after the author's name, hidden for people who are blocked.
class _Companion extends ConsumerWidget {
  const _Companion({required this.post});

  final Post post;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final blocked = ref.watch(blockedUserIdsProvider).valueOrNull ?? const {};
    if (blocked.contains(post.companionId)) return const SizedBox.shrink();
    final color = Theme.of(context).colorScheme.onSurface;
    return GestureDetector(
      onTap: () => context.push(Routes.userPath(post.companionId!)),
      child: Text.rich(
        TextSpan(
          text: ' with ',
          children: [
            TextSpan(
              text: post.companionName ?? '',
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
          ],
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: GoogleFonts.sourceSans3(fontSize: 15, color: color),
      ),
    );
  }
}

class _TagPill extends StatelessWidget {
  const _TagPill({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bg = theme.colorScheme.primaryContainer;
    final fg = theme.colorScheme.onPrimaryContainer;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Text(
        label,
        style: GoogleFonts.sourceSans3(
          fontWeight: FontWeight.w800,
          fontSize: 11,
          color: fg,
        ),
      ),
    );
  }
}

class _TrayAction extends StatelessWidget {
  const _TrayAction({
    required this.semanticLabel,
    required this.icon,
    required this.color,
    this.label,
    this.onTap,
  });

  final IconData icon;
  final String semanticLabel;
  final Color color;
  final String? label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: semanticLabel,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            child: Row(
              children: [
                Icon(icon, size: 24, color: color),
                if (label != null) ...[
                  const SizedBox(width: 4),
                  Text(
                    label!,
                    style: GoogleFonts.sourceSans3(
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
