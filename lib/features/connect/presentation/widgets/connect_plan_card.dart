import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router/routes.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../core/errors/error_text.dart';
import '../../../../core/widgets/app_confirm_dialog.dart';
import '../../../../core/widgets/app_snackbar.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../data/connect_repository.dart';
import '../../domain/connect_plan.dart';
import '../providers/connect_providers.dart';
import 'connect_time.dart';
import 'table_plate.dart';

/// Title for a plan as [me] sees it.
String connectTitle(ConnectPlan plan, String me) {
  final other = plan.otherName(me);
  return switch (plan.stageFor(me)) {
    ConnectStage.answer => me == plan.toId
        ? '$other saved you a seat'
        : '$other suggested another time',
    ConnectStage.waiting => 'Waiting for $other',
    ConnectStage.expired => 'This invite has passed',
    ConnectStage.going => 'You and $other are going',
    ConnectStage.share => 'How was it with $other?',
    ConnectStage.declined =>
      me == plan.fromId ? '$other can\'t make it this time' : 'Not this time',
    ConnectStage.cancelled => 'Plan cancelled',
    ConnectStage.completed => 'You shared a table with $other',
  };
}

/// One plan with everything the viewer can do about it.
class ConnectPlanCard extends ConsumerStatefulWidget {
  const ConnectPlanCard({super.key, required this.plan});

  final ConnectPlan plan;

  @override
  ConsumerState<ConnectPlanCard> createState() => _ConnectPlanCardState();
}

class _ConnectPlanCardState extends ConsumerState<ConnectPlanCard> {
  var _busy = false;

  ConnectPlan get _plan => widget.plan;

  Future<void> _run(Future<void> Function(ConnectRepository) act) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await act(ref.read(connectRepositoryProvider));
    } catch (e) {
      if (mounted) AppSnackbar.error(context, userMessageFrom(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _suggest() async {
    final at = await pickConnectTime(context, initial: _plan.proposedAt);
    if (at == null || !mounted) return;
    if (!at.isAfter(DateTime.now())) {
      AppSnackbar.error(context, 'Pick a time that hasn\'t passed yet.');
      return;
    }
    await _run((repo) => repo.suggestTime(_plan, at));
  }

  Future<void> _cancel(String other) async {
    final sure = await AppConfirmDialog.show(
      context,
      title: 'Cancel this plan?',
      message: '$other will be told.',
      confirmLabel: 'Cancel plan',
      cancelLabel: 'Keep it',
      destructive: true,
    );
    if (sure) await _run((repo) => repo.cancel(_plan));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final me = ref.watch(currentUserProvider)?.uid ?? '';
    final stage = _plan.stageFor(me);
    final other = _plan.otherName(me);
    final joined = switch (stage) {
      ConnectStage.going ||
      ConnectStage.share ||
      ConnectStage.completed =>
        true,
      _ => false,
    };

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          children: [
            TablePlate(
              imageUrl: _plan.restaurantPhotoUrl,
              size: 148,
              full: joined,
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              connectTitle(_plan, me),
              style: theme.textTheme.titleLarge,
              textAlign: TextAlign.center,
            ),
            TextButton(
              onPressed: () =>
                  context.push(Routes.restaurantPath(_plan.restaurantId)),
              child: Text(_plan.restaurantName, textAlign: TextAlign.center),
            ),
            Text(
              connectTimeLabel(context, _plan.proposedAt),
              style: theme.textTheme.bodyMedium,
              textAlign: TextAlign.center,
            ),
            if (_plan.note.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(
                '“${_plan.note}”',
                style: theme.textTheme.bodyMedium,
                textAlign: TextAlign.center,
              ),
            ],
            ..._actions(stage, other),
          ],
        ),
      ),
    );
  }

  List<Widget> _actions(ConnectStage stage, String other) {
    Widget main(String label, VoidCallback onPressed) => Padding(
          padding: const EdgeInsets.only(top: AppSpacing.md),
          child: FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
            ),
            onPressed: _busy ? null : onPressed,
            child: Text(label),
          ),
        );
    Widget quiet(String label, VoidCallback onPressed) => TextButton(
          onPressed: _busy ? null : onPressed,
          child: Text(label),
        );

    return switch (stage) {
      ConnectStage.answer => [
          main('I\'m in', () => _run((repo) => repo.accept(_plan))),
          Wrap(
            alignment: WrapAlignment.center,
            children: [
              quiet('Another time', _suggest),
              quiet('Not this time', () => _run((repo) => repo.decline(_plan))),
            ],
          ),
        ],
      ConnectStage.waiting => [
          quiet('Cancel invite', () => _cancel(other)),
        ],
      ConnectStage.going => [
          quiet('Cancel plan', () => _cancel(other)),
        ],
      ConnectStage.share => [
          main(
            'Share the memory',
            () => context.push(Routes.create, extra: _plan),
          ),
          quiet(
            'It didn\'t happen',
            () => _run((repo) => repo.cancel(_plan, quietly: true)),
          ),
        ],
      _ => const [],
    };
  }
}

/// The invite inside a chat. It always shows where the plan stands now.
class ConnectChatCard extends ConsumerWidget {
  const ConnectChatCard({
    super.key,
    required this.connectId,
    required this.fallback,
  });

  final String connectId;
  final String fallback;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plan = ref.watch(connectPlanProvider(connectId));
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 300),
      child: plan.when(
        loading: () => const SizedBox(
          height: 120,
          child: Center(child: CircularProgressIndicator(strokeWidth: 2.5)),
        ),
        error: (_, __) => Text(fallback),
        data: (plan) => plan == null
            ? const Text('This invite is no longer available.')
            : ConnectPlanCard(plan: plan),
      ),
    );
  }
}
