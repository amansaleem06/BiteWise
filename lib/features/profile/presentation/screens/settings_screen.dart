import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router/routes.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/theme_mode_provider.dart';
import '../../../../core/constants/app_legal.dart';
import '../../../../core/constants/app_strings.dart';
import '../../../../core/errors/error_text.dart';
import '../../../../core/widgets/app_confirm_dialog.dart';
import '../../../../core/widgets/app_snackbar.dart';
import '../../../auth/domain/entities/app_user.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../../connect/presentation/providers/connect_providers.dart';
import '../providers/profile_providers.dart';

/// Account & legal settings — includes App Store–required account deletion.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final authState = ref.watch(authControllerProvider);

    ref.listen(authControllerProvider, (_, next) {
      if (next.hasError && !next.isLoading) {
        AppSnackbar.error(context, userMessageFrom(next.error));
      }
    });

    return Scaffold(
      appBar: AppBar(title: const Text(AppStrings.settings)),
      body: ListView(
        children: [
          const _SectionHeader(AppStrings.account),
          if (ref.watch(currentUserProvider)?.role == UserRole.admin)
            ListTile(
              leading: const Icon(Icons.admin_panel_settings_outlined),
              title: const Text('Moderation reports'),
              onTap: () => context.push('/moderation'),
            ),
          ListTile(
            leading: const Icon(Icons.block),
            title: const Text('Blocked accounts'),
            onTap: () => context.push('/blocked-accounts'),
          ),
          ListTile(
            leading: const Icon(Icons.person_outline_rounded),
            title: const Text('Edit profile'),
            onTap: () => context.push(Routes.editProfile),
          ),
          ListTile(
            leading: const Icon(Icons.palette_outlined),
            title: const Text('Appearance'),
            subtitle: Text(_appearanceLabel(ref.watch(themeModeProvider))),
            onTap: () => _pickAppearance(context, ref),
          ),
          ListTile(
            leading: const Icon(Icons.bookmark_outline_rounded),
            title: const Text('Saved plates'),
            onTap: () => context.push(Routes.saved),
          ),
          ListTile(
            leading: const Icon(Icons.forum_outlined),
            title: const Text('Who can message you'),
            subtitle: Text(
              ref.watch(currentUserProvider)?.isBusiness == true
                  ? (ref.watch(currentUserProvider)?.messagePrivacy.label ??
                      MessagePrivacy.everyone.label)
                  : 'Personal messages require mutual follows',
            ),
            onTap: () => _pickMessagePrivacy(context, ref),
          ),
          if (ref.watch(canConnectProvider))
            SwitchListTile(
              secondary: const Icon(Icons.group_add_outlined),
              title: const Text('Connect invites'),
              subtitle: const Text(
                'People you follow who follow you back can invite you',
              ),
              value: ref.watch(connectInvitesOpenProvider).valueOrNull ?? true,
              onChanged: (open) async {
                try {
                  await ref
                      .read(connectRepositoryProvider)
                      .setInvitesOpen(open);
                } catch (e) {
                  if (context.mounted) {
                    AppSnackbar.error(context, userMessageFrom(e));
                  }
                }
              },
            ),
          ListTile(
            leading: authState.isLoading
                ? const SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.logout_rounded),
            title: const Text(AppStrings.signOut),
            enabled: !authState.isLoading,
            onTap: () async {
              final ok = await AppConfirmDialog.show(
                context,
                title: 'Sign out?',
                message: 'You can sign back in anytime with the same account.',
                confirmLabel: 'Sign out',
              );
              if (!ok || !context.mounted) return;
              try {
                await ref.read(authControllerProvider.notifier).signOut();
              } catch (e) {
                if (context.mounted) {
                  AppSnackbar.error(context, userMessageFrom(e));
                }
              }
            },
          ),
          ListTile(
            leading: Icon(
              Icons.delete_forever_outlined,
              color: theme.colorScheme.error,
            ),
            title: Text(
              AppStrings.deleteAccount,
              style: theme.textTheme.titleMedium
                  ?.copyWith(color: theme.colorScheme.error),
            ),
            enabled: !authState.isLoading,
            onTap: () => _confirmDeleteAccount(context, ref),
          ),
          const Divider(height: 32),
          const _SectionHeader(AppStrings.legal),
          ListTile(
            leading: const Icon(Icons.support_agent_outlined),
            title: const Text(AppStrings.support),
            subtitle: const Text(AppLegal.supportEmail),
            onTap: () => context.push(Routes.support),
          ),
          ListTile(
            leading: const Icon(Icons.privacy_tip_outlined),
            title: const Text(AppStrings.privacyPolicy),
            onTap: () => context.push(Routes.privacyPolicy),
          ),
          ListTile(
            leading: const Icon(Icons.description_outlined),
            title: const Text(AppStrings.termsOfService),
            onTap: () => context.push(Routes.termsOfService),
          ),
          const SizedBox(height: AppSpacing.xl),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
            child: Text(
              '${AppStrings.appName} · ${AppStrings.tagline}',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
        ],
      ),
    );
  }

  Future<void> _confirmDeleteAccount(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final passwordController = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text(AppStrings.deleteAccountTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(AppStrings.deleteAccountBody),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: passwordController,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: AppStrings.password,
                hintText: AppStrings.deleteAccountPasswordHint,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Keep account'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(
              AppStrings.deleteAccountConfirm,
              style:
                  TextStyle(color: Theme.of(dialogContext).colorScheme.error),
            ),
          ),
        ],
      ),
    );

    final password = passwordController.text;
    passwordController.dispose();
    if (confirmed != true || !context.mounted) return;

    final ok = await ref.read(authControllerProvider.notifier).deleteAccount(
          password: password.isEmpty ? null : password,
        );
    if (ok && context.mounted) {
      AppSnackbar.success(context, AppStrings.accountDeleted);
    }
  }

  static String _appearanceLabel(ThemeMode mode) => switch (mode) {
        ThemeMode.light => 'Light',
        ThemeMode.dark => 'Dark',
        ThemeMode.system => 'System',
      };

  Future<void> _pickAppearance(BuildContext context, WidgetRef ref) async {
    final current = ref.read(themeModeProvider);
    final chosen = await showModalBottomSheet<ThemeMode>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final mode in ThemeMode.values)
              ListTile(
                title: Text(_appearanceLabel(mode)),
                trailing: mode == current
                    ? Icon(
                        Icons.check_rounded,
                        color: Theme.of(ctx).colorScheme.primary,
                      )
                    : null,
                onTap: () => Navigator.pop(ctx, mode),
              ),
            const SizedBox(height: AppSpacing.sm),
          ],
        ),
      ),
    );
    if (chosen != null) {
      await ref.read(themeModeProvider.notifier).setMode(chosen);
    }
  }

  Future<void> _pickMessagePrivacy(BuildContext context, WidgetRef ref) async {
    final personal = ref.read(currentUserProvider)?.isBusiness != true;
    final current = ref.read(currentUserProvider)?.messagePrivacy ??
        MessagePrivacy.everyone;
    final chosen = await showModalBottomSheet<MessagePrivacy>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final privacy in MessagePrivacy.values.where(
              (value) => !personal || value != MessagePrivacy.followers,
            ))
              ListTile(
                title: Text(
                  personal && privacy == MessagePrivacy.everyone
                      ? 'Mutual followers'
                      : privacy.label,
                ),
                subtitle: Text(
                  personal && privacy == MessagePrivacy.everyone
                      ? 'You can message each other once you follow each other.'
                      : privacy.subtitle,
                ),
                trailing: privacy == current
                    ? Icon(
                        Icons.check_rounded,
                        color: Theme.of(ctx).colorScheme.primary,
                      )
                    : null,
                onTap: () => Navigator.pop(ctx, privacy),
              ),
            const SizedBox(height: AppSpacing.sm),
          ],
        ),
      ),
    );
    if (chosen == null || chosen == current) return;
    try {
      await ref
          .read(userRepositoryProvider)
          .updateProfile(messagePrivacy: chosen);
      if (!context.mounted) return;
      AppSnackbar.success(context, 'Message privacy updated');
    } catch (e) {
      if (!context.mounted) return;
      AppSnackbar.error(context, userMessageFrom(e));
    }
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.label);
  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.md,
        AppSpacing.lg,
        AppSpacing.xs,
      ),
      child: Text(
        label.toUpperCase(),
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              letterSpacing: 0.8,
            ),
      ),
    );
  }
}
