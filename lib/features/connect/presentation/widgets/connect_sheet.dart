import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../core/errors/error_text.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_snackbar.dart';
import '../../../auth/domain/entities/app_user.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../../profile/presentation/providers/profile_providers.dart';
import '../../../taste/presentation/providers/taste_providers.dart';
import '../../domain/connect_plan.dart';
import '../providers/connect_providers.dart';
import 'connect_time.dart';

/// Pick a friend and a time, then send the invite.
class ConnectSheet extends ConsumerStatefulWidget {
  const ConnectSheet({
    super.key,
    required this.restaurantId,
    required this.restaurantName,
  });

  final String restaurantId;
  final String restaurantName;

  static Future<void> show(
    BuildContext context, {
    required String restaurantId,
    required String restaurantName,
  }) =>
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        builder: (_) => ConnectSheet(
          restaurantId: restaurantId,
          restaurantName: restaurantName,
        ),
      );

  @override
  ConsumerState<ConnectSheet> createState() => _ConnectSheetState();
}

class _ConnectSheetState extends ConsumerState<ConnectSheet> {
  final _note = TextEditingController();
  final _times = quickConnectTimes(DateTime.now());
  late DateTime _at = _times.first.at;
  AppUser? _friend;
  var _query = '';
  var _sending = false;
  final _followingBack = <String>{};

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _followBack(AppUser user) async {
    setState(() => _followingBack.add(user.uid));
    try {
      await ref
          .read(userRepositoryProvider)
          .setFollowing(user.uid, following: true);
      ref.invalidate(connectFriendsProvider);
      if (mounted) setState(() => _friend = user);
    } catch (e) {
      if (mounted) AppSnackbar.error(context, userMessageFrom(e));
    } finally {
      if (mounted) setState(() => _followingBack.remove(user.uid));
    }
  }

  Future<void> _send() async {
    final friend = _friend;
    final me = ref.read(currentUserProvider)?.uid;
    if (friend == null || me == null || _sending) return;
    if (!_at.isAfter(DateTime.now())) {
      AppSnackbar.error(context, 'Pick a time that hasn\'t passed yet.');
      return;
    }
    // Either of the pair may have asked first.
    final ids = {
      ConnectPlan.idFor(me, friend.uid, widget.restaurantId),
      ConnectPlan.idFor(friend.uid, me, widget.restaurantId),
    };
    final plans = ref.read(connectPlansProvider).valueOrNull ?? const [];
    for (final plan in plans.where((plan) => ids.contains(plan.id))) {
      // Their "no" does not stop the other person from asking later.
      if (plan.fromId != me && plan.status == ConnectStatus.declined) continue;
      final reason = plan.askAgainBlock(me);
      if (reason != null) {
        AppSnackbar.show(context, reason);
        return;
      }
    }
    setState(() => _sending = true);
    try {
      await ref.read(connectRepositoryProvider).invite(
            friend: friend,
            restaurantId: widget.restaurantId,
            at: _at,
            note: _note.text,
          );
      if (!mounted) return;
      AppSnackbar.success(context, 'Invite sent to ${friend.displayName}');
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() => _sending = false);
      AppSnackbar.error(context, userMessageFrom(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final friends = ref.watch(connectFriendsProvider);
    ref.watch(connectPlansProvider);
    final custom = _times.every((time) => time.at != _at);

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          0,
          AppSpacing.lg,
          AppSpacing.lg,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Who\'s coming?', style: theme.textTheme.headlineMedium),
            Text(widget.restaurantName, style: theme.textTheme.bodyMedium),
            const SizedBox(height: AppSpacing.md),
            friends.when(
              loading: () => const Padding(
                padding: EdgeInsets.all(AppSpacing.lg),
                child: Center(
                  child: CircularProgressIndicator(strokeWidth: 2.5),
                ),
              ),
              error: (_, __) => TextButton(
                onPressed: () => ref.invalidate(connectFriendsProvider),
                child: const Text('Couldn\'t load your friends. Try again'),
              ),
              data: (data) => _friendList(
                theme,
                friends: data.friends.matching(_query),
                followers: data.followers.matching(_query),
                searchable: data.friends.length + data.followers.length > 6,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Text('When?', style: theme.textTheme.titleMedium),
            const SizedBox(height: AppSpacing.xs),
            Wrap(
              spacing: AppSpacing.xs,
              children: [
                for (final time in _times)
                  ChoiceChip(
                    label: Text(time.label),
                    selected: _at == time.at,
                    onSelected: (_) => setState(() => _at = time.at),
                  ),
                ChoiceChip(
                  avatar: custom
                      ? null
                      : const Icon(Icons.calendar_month_outlined, size: 18),
                  label: Text(
                    custom ? connectTimeLabel(context, _at) : 'Pick a time',
                  ),
                  selected: custom,
                  onSelected: (_) async {
                    final at = await pickConnectTime(context, initial: _at);
                    if (at != null && mounted) setState(() => _at = at);
                  },
                ),
              ],
            ),
            if (!custom)
              Text(
                connectTimeLabel(context, _at),
                style: theme.textTheme.bodySmall,
              ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: _note,
              maxLength: 200,
              minLines: 1,
              maxLines: 3,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                hintText: 'Add a note (optional)',
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            AppButton(
              label: 'Send invite',
              isLoading: _sending,
              onPressed: _friend == null ? null : _send,
            ),
            const SizedBox(height: AppSpacing.sm),
            Center(
              child: Text(
                'Only the two of you see this plan',
                style: theme.textTheme.bodySmall,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _friendList(
    ThemeData theme, {
    required List<AppUser> friends,
    required List<AppUser> followers,
    required bool searchable,
  }) {
    final empty = friends.isEmpty && followers.isEmpty;
    return Column(
      children: [
        if (searchable)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.xs),
            child: TextField(
              onChanged: (value) => setState(() => _query = value),
              decoration: const InputDecoration(
                hintText: 'Search friends',
                prefixIcon: Icon(Icons.search_rounded),
                isDense: true,
              ),
            ),
          ),
        if (empty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
            child: Text(
              _query.trim().isEmpty
                  ? 'You can invite people once you follow each other.'
                  : 'No friends match that name.',
              style: theme.textTheme.bodyMedium,
            ),
          ),
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 280),
          child: ListView(
            shrinkWrap: true,
            padding: EdgeInsets.zero,
            children: [
              for (final user in friends)
                _FriendTile(
                  user: user,
                  selected: _friend?.uid == user.uid,
                  onTap: () => setState(() => _friend = user),
                ),
              for (final user in followers)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: _Avatar(user: user),
                  title: Text(user.displayName),
                  subtitle: const Text('Follows you'),
                  trailing: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 40),
                    ),
                    onPressed: _followingBack.contains(user.uid)
                        ? null
                        : () => _followBack(user),
                    child: const Text('Follow back'),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _FriendTile extends ConsumerWidget {
  const _FriendTile({
    required this.user,
    required this.selected,
    required this.onTap,
  });

  final AppUser user;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    // Reads both people's posts, so only worked out for the chosen friend.
    final match =
        selected ? ref.watch(tasteMatchProvider(user.uid)).valueOrNull : null;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      selected: selected,
      leading: _Avatar(user: user),
      title: Text(user.displayName),
      subtitle: match != null && match.hasEnoughData
          ? Text('${match.percent}% taste match')
          : user.username?.isNotEmpty ?? false
              ? Text('@${user.username}')
              : null,
      trailing: Icon(
        selected
            ? Icons.check_circle_rounded
            : Icons.radio_button_unchecked_rounded,
        color: selected
            ? theme.colorScheme.primary
            : theme.colorScheme.onSurfaceVariant,
      ),
      onTap: onTap,
    );
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.user});

  final AppUser user;

  @override
  Widget build(BuildContext context) => CircleAvatar(
        backgroundColor: AppColors.primaryLight,
        foregroundColor: AppColors.primaryDark,
        backgroundImage: user.photoUrl != null
            ? CachedNetworkImageProvider(user.photoUrl!)
            : null,
        child: user.photoUrl == null
            ? Text(
                user.displayName.isEmpty
                    ? '?'
                    : user.displayName[0].toUpperCase(),
              )
            : null,
      );
}
