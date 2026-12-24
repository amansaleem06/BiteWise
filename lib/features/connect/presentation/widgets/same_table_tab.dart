import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router/routes.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../core/layout/app_breakpoints.dart';
import '../../../../core/widgets/app_empty_state.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../../feed/domain/entities/post.dart';
import '../../domain/connect_plan.dart';
import '../providers/connect_providers.dart';
import 'connect_plan_card.dart';
import 'connect_time.dart';
import 'table_plate.dart';
import 'tag_request_card.dart';

/// Posts from meals two people planned with Connect. On the viewer's own
/// profile it also holds open plans and tags waiting for an answer.
class SameTableTab extends ConsumerStatefulWidget {
  const SameTableTab({super.key, required this.uid});

  final String uid;

  @override
  ConsumerState<SameTableTab> createState() => _SameTableTabState();
}

class _SameTableTabState extends ConsumerState<SameTableTab> {
  String? _friendId;

  ({String id, String name}) _friendOn(Post post) => post.authorId == widget.uid
      ? (id: post.companionId!, name: post.companionName ?? '')
      : (id: post.authorId, name: post.authorName);

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(currentUserProvider)?.uid;
    final isSelf = me == widget.uid;
    final shared = ref.watch(sameTableProvider(widget.uid));
    final plans = isSelf ? ref.watch(openPlansProvider) : const <ConnectPlan>[];
    final requests = isSelf
        ? ref.watch(tagRequestsProvider).valueOrNull ?? const <TagRequest>[]
        : const <TagRequest>[];
    final posts = [
      for (final post in shared.valueOrNull?.posts ?? const <Post>[])
        if (post.companionId != null) post,
    ];
    final friends = {
      for (final post in posts) _friendOn(post).id: _friendOn(post).name,
    };
    final friendId = friends.containsKey(_friendId) ? _friendId : null;
    final shown = [
      for (final post in posts)
        if (friendId == null || _friendOn(post).id == friendId) post,
    ];

    return NotificationListener<ScrollNotification>(
      onNotification: (n) {
        if (n.metrics.axis == Axis.vertical &&
            n.metrics.pixels >= n.metrics.maxScrollExtent - 300) {
          ref.read(sameTableProvider(widget.uid).notifier).loadMore();
        }
        return false;
      },
      child: CustomScrollView(
        slivers: [
          if (requests.isNotEmpty || plans.isNotEmpty)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.sm,
                AppSpacing.md,
                0,
              ),
              sliver: SliverList.list(
                children: [
                  for (final request in requests)
                    Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                      child: TagRequestCard(
                        request: request,
                        onOpen: () =>
                            context.push(Routes.postPath(request.postId)),
                      ),
                    ),
                  for (final plan in plans)
                    _PlanTile(key: ValueKey(plan.id), plan: plan, me: me!),
                ],
              ),
            ),
          if (friends.length > 1)
            SliverToBoxAdapter(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  AppSpacing.sm,
                  AppSpacing.md,
                  0,
                ),
                child: Row(
                  spacing: AppSpacing.xs,
                  children: [
                    ChoiceChip(
                      label: const Text('Everyone'),
                      selected: friendId == null,
                      onSelected: (_) => setState(() => _friendId = null),
                    ),
                    for (final MapEntry(key: id, value: name)
                        in friends.entries)
                      ChoiceChip(
                        label: Text(name),
                        selected: friendId == id,
                        onSelected: (_) => setState(() => _friendId = id),
                      ),
                  ],
                ),
              ),
            ),
          if (shown.isNotEmpty)
            SliverPadding(
              padding: const EdgeInsets.all(AppSpacing.md),
              sliver: SliverGrid.builder(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount:
                      AppBreakpoints.gridColumns(context, phone: 2, tablet: 4),
                  mainAxisSpacing: AppSpacing.md,
                  crossAxisSpacing: AppSpacing.sm,
                  mainAxisExtent:
                      148 + MediaQuery.textScalerOf(context).scale(48),
                ),
                itemCount: shown.length,
                itemBuilder: (context, i) => _MemoryTile(
                  post: shown[i],
                  friend: _friendOn(shown[i]).name,
                ),
              ),
            )
          else if (shared.isLoading)
            const SliverFillRemaining(
              hasScrollBody: false,
              child: Center(child: CircularProgressIndicator(strokeWidth: 2.5)),
            )
          else if (shared.hasError)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: TextButton(
                  onPressed: () =>
                      ref.invalidate(sameTableProvider(widget.uid)),
                  child: const Text('Couldn\'t load Same Table. Try again'),
                ),
              ),
            )
          else
            SliverFillRemaining(
              hasScrollBody: false,
              child: AppEmptyState(
                icon: Icons.people_outline_rounded,
                title: 'No shared tables yet',
                subtitle: isSelf
                    ? 'Tap Connect on a restaurant to invite a friend. Posts from your visit show up here.'
                    : 'Meals shared with friends show up here.',
              ),
            ),
        ],
      ),
    );
  }
}

class _PlanTile extends StatelessWidget {
  const _PlanTile({super.key, required this.plan, required this.me});

  final ConnectPlan plan;
  final String me;

  @override
  Widget build(BuildContext context) {
    final stage = plan.stageFor(me);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: TablePlate(
        imageUrl: plan.restaurantPhotoUrl,
        size: 52,
        full: stage == ConnectStage.going || stage == ConnectStage.share,
      ),
      title: Text(connectTitle(plan, me)),
      subtitle: Text(
        '${plan.restaurantName}\n${connectTimeLabel(context, plan.proposedAt)}',
      ),
      isThreeLine: true,
      trailing: const Icon(Icons.chevron_right_rounded),
      onTap: () => context.push(Routes.connectPath(plan.id)),
    );
  }
}

class _MemoryTile extends StatelessWidget {
  const _MemoryTile({required this.post, required this.friend});

  final Post post;
  final String friend;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final media = post.media.firstOrNull;
    return InkWell(
      onTap: () => context.push(Routes.postPath(post.id)),
      child: Column(
        children: [
          TablePlate(imageUrl: media?.thumbnailUrl ?? media?.url, size: 140),
          const SizedBox(height: AppSpacing.xxs),
          Text(
            'with $friend',
            style: theme.textTheme.titleSmall,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          Text(
            post.restaurantName,
            style: theme.textTheme.bodySmall,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}
