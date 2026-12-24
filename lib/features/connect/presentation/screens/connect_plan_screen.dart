import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_spacing.dart';
import '../../../../core/widgets/app_empty_state.dart';
import '../../../../core/widgets/async_error_view.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../../safety/domain/repositories/safety_repository.dart';
import '../../../safety/presentation/widgets/safety_actions.dart';
import '../providers/connect_providers.dart';
import '../widgets/connect_plan_card.dart';

/// One plan, opened from an alert or from Same Table.
class ConnectPlanScreen extends ConsumerWidget {
  const ConnectPlanScreen({super.key, required this.connectId});

  final String connectId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(currentUserProvider)?.uid ?? '';
    final planAsync = ref.watch(connectPlanProvider(connectId));
    final plan = planAsync.valueOrNull;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Connect'),
        actions: [
          if (plan != null)
            PopupMenuButton<String>(
              onSelected: (value) {
                final container =
                    ProviderScope.containerOf(context, listen: false);
                if (value == 'report') {
                  SafetyActions.report(
                    context,
                    container,
                    type: ReportTargetType.user,
                    targetId: plan.otherId(me),
                    targetUserId: plan.otherId(me),
                  );
                } else {
                  SafetyActions.blockUser(
                    context,
                    container,
                    uid: plan.otherId(me),
                    name: plan.otherName(me),
                  );
                }
              },
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: 'report',
                  child: Text('Report ${plan.otherName(me)}'),
                ),
                PopupMenuItem(
                  value: 'block',
                  child: Text('Block ${plan.otherName(me)}'),
                ),
              ],
            ),
        ],
      ),
      body: planAsync.when(
        loading: () =>
            const Center(child: CircularProgressIndicator(strokeWidth: 2.5)),
        error: (error, stack) => AsyncErrorView(
          error: error,
          stackTrace: stack,
          title: 'Couldn\'t load this plan',
          onRetry: () => ref.invalidate(connectPlanProvider(connectId)),
        ),
        data: (plan) => plan == null
            ? const AppEmptyState(
                icon: Icons.event_busy_outlined,
                title: 'Plan not found',
                subtitle: 'This plan is no longer available.',
              )
            : ListView(
                padding: const EdgeInsets.all(AppSpacing.md),
                children: [ConnectPlanCard(plan: plan)],
              ),
      ),
    );
  }
}
