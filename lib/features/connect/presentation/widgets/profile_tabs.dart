import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../auth/presentation/providers/auth_providers.dart';
import '../../../profile/presentation/widgets/profile_widgets.dart';
import '../providers/connect_providers.dart';
import 'same_table_tab.dart';

enum ProfileTab { posts, sameTable }

final profileTabProvider = StateProvider.autoDispose
    .family<ProfileTab, String>((ref, uid) => ProfileTab.posts);

/// Switches a profile between its own posts and Same Table. Tapping only,
/// because a sideways swipe moves between the main pages.
class ProfileTabBar extends ConsumerWidget {
  const ProfileTabBar({super.key, required this.uid});

  final String uid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isSelf = ref.watch(currentUserProvider)?.uid == uid;
    final waiting = isSelf ? ref.watch(sameTableAttentionProvider) : 0;
    return Row(
      children: [
        _tab(context, ref, ProfileTab.posts, 'Posts'),
        _tab(context, ref, ProfileTab.sameTable, 'Same Table', waiting),
      ],
    );
  }

  Widget _tab(
    BuildContext context,
    WidgetRef ref,
    ProfileTab tab,
    String label, [
    int waiting = 0,
  ]) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final selected = ref.watch(profileTabProvider(uid)) == tab;
    return Expanded(
      child: Semantics(
        selected: selected,
        button: true,
        child: InkWell(
          onTap: () => ref.read(profileTabProvider(uid).notifier).state = tab,
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  width: 2,
                  color: selected ? scheme.primary : Colors.transparent,
                ),
              ),
            ),
            child: Badge(
              isLabelVisible: waiting > 0,
              label: Text('$waiting'),
              offset: const Offset(18, -4),
              child: Text(
                label,
                style: theme.textTheme.titleSmall?.copyWith(
                  color: selected ? scheme.primary : scheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class ProfileTabBody extends ConsumerWidget {
  const ProfileTabBody({super.key, required this.uid});

  final String uid;

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      ref.watch(profileTabProvider(uid)) == ProfileTab.posts
          ? UserPostsGrid(uid: uid)
          : SameTableTab(uid: uid);
}
