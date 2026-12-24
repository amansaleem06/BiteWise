import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/theme_mode_provider.dart';
import '../../auth/domain/entities/app_user.dart';
import '../../auth/presentation/providers/auth_providers.dart';
import '../../notifications/presentation/providers/notification_providers.dart';

/// Shared shell with destinations that adapt to the signed-in account type.
class MainShell extends ConsumerStatefulWidget {
  const MainShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  ConsumerState<MainShell> createState() => _MainShellState();
}

class _MainShellState extends ConsumerState<MainShell> {
  @override
  void initState() {
    super.initState();
    Future<void>.microtask(() async {
      try {
        await ref
            .read(pushNotificationServiceProvider)
            .register()
            .timeout(const Duration(seconds: 8));
      } catch (_) {}
    });
  }

  void _select(int index) {
    final same = index == widget.navigationShell.currentIndex;
    widget.navigationShell.goBranch(index, initialLocation: same);
    if (index == 0 && same) {
      ref.read(plateScrollToTopTickProvider.notifier).state++;
    }
  }

  @override
  Widget build(BuildContext context) {
    final index = widget.navigationShell.currentIndex;
    final scheme = Theme.of(context).colorScheme;
    final isRestaurant = ref.watch(
      currentUserProvider
          .select((user) => user?.role == UserRole.restaurantOwner),
    );
    // Restaurant accounts get their own dark bar to match their workspace.
    final barColor = isRestaurant
        ? AppColors.primaryDark
        : scheme.surface.withValues(alpha: 0.94);
    final selectedColor =
        isRestaurant ? const Color(0xFFE9CDA8) : scheme.primary;
    final idleColor =
        isRestaurant ? const Color(0xFFD9C3BA) : scheme.onSurfaceVariant;
    return PopScope(
      canPop: index == 0,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && index != 0) widget.navigationShell.goBranch(0);
      },
      child: Scaffold(
        body: widget.navigationShell,
        bottomNavigationBar: MediaQuery.viewInsetsOf(context).bottom > 0
            ? null
            : DecoratedBox(
                decoration: BoxDecoration(
                  color: barColor,
                  border: Border(
                    top: BorderSide(
                      color: scheme.outlineVariant.withValues(alpha: 0.4),
                    ),
                  ),
                ),
                child: SafeArea(
                  top: false,
                  child: Row(
                    children: [
                      for (final (itemIndex, label, icon, activeIcon) in [
                        const (
                          0,
                          'Feed',
                          Icons.home_outlined,
                          Icons.home_rounded
                        ),
                        if (isRestaurant)
                          const (
                            1,
                            'Manage',
                            Icons.grid_view_outlined,
                            Icons.grid_view_rounded
                          )
                        else
                          const (
                            1,
                            'Explore',
                            Icons.explore_outlined,
                            Icons.explore
                          ),
                        const (
                          2,
                          'Messages',
                          Icons.chat_bubble_outline_rounded,
                          Icons.chat_bubble_rounded
                        ),
                        if (isRestaurant)
                          const (
                            3,
                            'Restaurant',
                            Icons.storefront_outlined,
                            Icons.storefront_rounded
                          )
                        else
                          const (
                            3,
                            'Profile',
                            Icons.person_outline_rounded,
                            Icons.person_rounded
                          ),
                      ])
                        Expanded(
                          child: Semantics(
                            selected: index == itemIndex,
                            button: true,
                            label: label,
                            excludeSemantics: true,
                            child: InkResponse(
                              onTap: () => _select(itemIndex),
                              child: ConstrainedBox(
                                constraints:
                                    const BoxConstraints(minHeight: 48),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 5,
                                    horizontal: 2,
                                  ),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        index == itemIndex ? activeIcon : icon,
                                        size: 22,
                                        color: index == itemIndex
                                            ? selectedColor
                                            : idleColor,
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        label,
                                        textAlign: TextAlign.center,
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelSmall
                                            ?.copyWith(
                                              fontSize: 10,
                                              fontWeight: index == itemIndex
                                                  ? FontWeight.w700
                                                  : FontWeight.w500,
                                              color: index == itemIndex
                                                  ? selectedColor
                                                  : idleColor,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
      ),
    );
  }
}
