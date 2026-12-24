import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_spacing.dart';
import '../../../../core/errors/error_text.dart';
import '../../../../core/widgets/app_snackbar.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../../comments/presentation/providers/comment_providers.dart';
import '../../domain/connect_plan.dart';
import '../providers/connect_providers.dart';

/// Asks the viewer whether a friend's post may name them.
class TagRequestCard extends ConsumerStatefulWidget {
  const TagRequestCard({super.key, required this.request, this.onOpen});

  final TagRequest request;
  final VoidCallback? onOpen;

  @override
  ConsumerState<TagRequestCard> createState() => _TagRequestCardState();
}

class _TagRequestCardState extends ConsumerState<TagRequestCard> {
  var _busy = false;

  Future<void> _answer(bool approve) async {
    final request = widget.request;
    // The card goes away once answered, so keep what is needed afterwards.
    final container = ProviderScope.containerOf(context, listen: false);
    // This card goes away once answered, so messages use the page's context.
    final page = Navigator.of(context).context;
    final me = ref.read(currentUserProvider)?.uid;
    setState(() => _busy = true);
    try {
      await ref
          .read(connectRepositoryProvider)
          .answerTag(request, approve: approve);
      if (approve) {
        container.invalidate(postDetailProvider(request.postId));
        if (me != null) container.invalidate(sameTableProvider(me));
        container.invalidate(sameTableProvider(request.authorId));
        if (page.mounted) {
          AppSnackbar.success(page, 'Added to Same Table');
        }
      }
    } catch (e) {
      if (page.mounted) {
        AppSnackbar.error(page, userMessageFrom(e));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final request = widget.request;
    return Card(
      margin: EdgeInsets.zero,
      child: InkWell(
        onTap: widget.onOpen,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${request.authorName} wants to tag you',
                style: theme.textTheme.titleMedium,
              ),
              Text(
                'From ${request.restaurantName}. Your name shows on the post, '
                'and it joins Same Table on both profiles.',
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: AppSpacing.sm),
              Row(
                children: [
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(44),
                      ),
                      onPressed: _busy ? null : () => _answer(true),
                      child: const Text('Add me'),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  TextButton(
                    onPressed: _busy ? null : () => _answer(false),
                    child: const Text('No thanks'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
