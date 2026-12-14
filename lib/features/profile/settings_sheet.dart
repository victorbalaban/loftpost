import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/config.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/theme_controller.dart';
import '../../core/widgets/sketch_modal_sheet.dart';
import '../../push/push_controller.dart';
import '../../push/web_push_client.dart';
import '../auth/auth_controller.dart';

/// Current app version displayed in Settings -> About.
const String kAppVersion = '1.0.0';

/// Opens the Settings modal sheet from the Profile page topbar.
Future<void> showSettingsSheet(BuildContext context) {
  return showSketchModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (_) => const SettingsSheet(),
  );
}

class SettingsSheet extends ConsumerWidget {
  const SettingsSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final vault = ref.watch(authControllerProvider);
    final authCtrl = ref.read(authControllerProvider.notifier);
    final push = ref.watch(pushControllerProvider);
    final pushCtrl = ref.read(pushControllerProvider.notifier);
    final themeMode = ref.watch(themeModeProvider);
    final themeCtrl = ref.read(themeModeProvider.notifier);
    final webAuthnSupported = ref.watch(webAuthnPrfClientProvider).isSupported;
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.78,
      minChildSize: 0.45,
      maxChildSize: 0.94,
      builder: (context, scrollController) {
        return ListView(
          controller: scrollController,
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
          children: [
            Row(
              children: [
                Icon(Icons.settings_outlined, color: scheme.primary),
                const SizedBox(width: 10),
                Text('Settings', style: textTheme.titleLarge),
              ],
            ),
            if (vault.infoMessage != null) ...[
              const SizedBox(height: 12),
              Text(
                vault.infoMessage!,
                style: AppTypography.secondaryBody(scheme),
              ),
            ],
            if (vault.errorMessage != null) ...[
              const SizedBox(height: 12),
              Text(
                vault.errorMessage!,
                style: AppTypography.errorBody(scheme),
              ),
            ],
            const SizedBox(height: 20),

            // 1. Account
            _SectionLabel(title: 'Account', icon: Icons.person_outline),
            const SizedBox(height: 8),
            if (vault.email != null || vault.profile != null) ...[
              Text(
                [
                  if (vault.profile != null) '@${vault.profile!.username}',
                  if (vault.email != null) vault.email!,
                ].join(' · '),
                style: AppTypography.secondaryBodySmall(context),
              ),
              const SizedBox(height: 10),
            ],
            OutlinedButton.icon(
              onPressed: vault.isBusy
                  ? null
                  : () => _showChangePasswordDialog(context, ref),
              icon: const Icon(Icons.key_outlined),
              label: const Text('Change Password'),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () {
                Navigator.of(context).pop();
                authCtrl.signOut();
              },
              icon: const Icon(Icons.logout),
              label: const Text('Sign Out'),
            ),
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                style: TextButton.styleFrom(foregroundColor: scheme.error),
                onPressed: vault.isBusy
                    ? null
                    : () => _showDeleteAccountDialog(context, ref),
                icon: const Icon(Icons.delete_forever_outlined),
                label: const Text('Delete Account'),
              ),
            ),

            const Divider(height: 32),

            // 2. Vault & Security
            _SectionLabel(
              title: 'Vault & Security',
              icon: Icons.shield_outlined,
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                Chip(
                  avatar: const Icon(Icons.password, size: 16),
                  label: Text(
                    vault.hasPassphrase
                        ? 'Recovery Passphrase Saved'
                        : 'No Passphrase Saved',
                  ),
                ),
                Chip(
                  avatar: const Icon(Icons.fingerprint, size: 16),
                  label: Text(
                    vault.hasPasskeyPrf
                        ? 'Face ID / Touch ID Ready'
                        : 'Biometric Unlock Off',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: (vault.isBusy || vault.identity == null)
                  ? null
                  : () => _showChangePassphraseDialog(context, ref),
              icon: const Icon(Icons.password_outlined),
              label: const Text('Change Recovery Passphrase'),
            ),
            if (!vault.hasPasskeyPrf) ...[
              const SizedBox(height: 10),
              FilledButton.icon(
                onPressed: (!webAuthnSupported || vault.isBusy)
                    ? null
                    : authCtrl.enrollPasskeyPrf,
                icon: const Icon(Icons.fingerprint),
                label: Text(
                  webAuthnSupported
                      ? 'Enable Face ID / Touch ID Unlock'
                      : 'Biometric unlock unavailable in this browser',
                ),
              ),
            ],
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () {
                Navigator.of(context).pop();
                authCtrl.lockVault();
              },
              icon: const Icon(Icons.lock_outline),
              label: const Text('Lock Messages'),
            ),

            const Divider(height: 32),

            // 3. Notifications
            _SectionLabel(
              title: 'Notifications',
              icon: push.isAlertsEnabled
                  ? Icons.notifications_active
                  : Icons.notifications_outlined,
              iconColor:
                  push.isAlertsEnabled ? scheme.secondary : scheme.primary,
            ),
            const SizedBox(height: 6),
            Text(
              push.isAlertsEnabled
                  ? 'Landing Alerts On (${push.subscriptionCount} device)'
                  : 'Get notified when a pigeon lands at your loft.',
              style: AppTypography.secondaryBodySmall(context),
            ),
            if (push.statusMessage != null) ...[
              const SizedBox(height: 6),
              Text(
                push.statusMessage!,
                style: AppTypography.secondarySmall(scheme),
              ),
            ],
            if (push.errorMessage != null) ...[
              const SizedBox(height: 6),
              Text(
                push.errorMessage!,
                style: AppTypography.errorSmall(scheme),
              ),
            ],
            const SizedBox(height: 10),
            if (push.isAlertsEnabled)
              OutlinedButton.icon(
                onPressed: push.isBusy ? null : pushCtrl.disablePigeonAlerts,
                icon: const Icon(Icons.notifications_off_outlined),
                label: const Text('Turn Off Pigeon Alerts'),
              )
            else
              FilledButton.icon(
                onPressed: (push.isBusy ||
                        !push.env.isPushSupported ||
                        !AppConfig.isPushConfigured ||
                        push.env.permission == PushPermissionState.denied)
                    ? null
                    : pushCtrl.enablePigeonAlerts,
                icon: const Icon(Icons.notifications_active_outlined),
                label: Text(
                  !AppConfig.isPushConfigured
                      ? 'Push alerts not configured yet'
                      : push.env.permission == PushPermissionState.denied
                          ? 'Notifications blocked in browser'
                          : push.env.isPushSupported
                              ? 'Enable Pigeon Alerts'
                              : 'Add to Home Screen for iOS alerts',
                ),
              ),

            const Divider(height: 32),

            // 4. Appearance
            _SectionLabel(
              title: 'Appearance',
              icon: Icons.contrast_outlined,
            ),
            const SizedBox(height: 10),
            SegmentedButton<ThemeMode>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment<ThemeMode>(
                  value: ThemeMode.system,
                  icon: Icon(Icons.brightness_auto_outlined),
                  label: Text('System'),
                ),
                ButtonSegment<ThemeMode>(
                  value: ThemeMode.light,
                  icon: Icon(Icons.light_mode_outlined),
                  label: Text('Light'),
                ),
                ButtonSegment<ThemeMode>(
                  value: ThemeMode.dark,
                  icon: Icon(Icons.dark_mode_outlined),
                  label: Text('Dark'),
                ),
              ],
              selected: {themeMode},
              onSelectionChanged: (selection) {
                themeCtrl.setThemeMode(selection.first);
              },
            ),

            const Divider(height: 32),

            // 5. About
            _SectionLabel(title: 'About', icon: Icons.info_outline),
            const SizedBox(height: 8),
            Text(
              'Loftpost v$kAppVersion',
              style: AppTypography.secondaryBodySmall(context),
            ),
          ],
        );
      },
    );
  }
}

Future<void> _showChangePasswordDialog(BuildContext context, WidgetRef ref) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => _SecretUpdateDialog(
      title: 'Change Password',
      subtitle: 'Enter a new account password (at least 8 characters).',
      fieldLabel: 'New password',
      confirmLabel: 'Confirm password',
      minLength: 8,
      tooShortError: 'Password must be at least 8 characters.',
      mismatchError: 'Passwords do not match.',
      submitLabel: 'Update Password',
      onSubmit: (value) =>
          ref.read(authControllerProvider.notifier).updatePassword(value),
    ),
  );
}

Future<void> _showChangePassphraseDialog(BuildContext context, WidgetRef ref) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => _SecretUpdateDialog(
      title: 'Change Recovery Passphrase',
      subtitle:
          'Re-wraps your E2EE private key with a new passphrase (at least 8 characters).',
      fieldLabel: 'New recovery passphrase',
      confirmLabel: 'Confirm recovery passphrase',
      minLength: 8,
      tooShortError: 'Recovery passphrase must be at least 8 characters.',
      mismatchError: 'Recovery passphrases do not match.',
      submitLabel: 'Update Passphrase',
      onSubmit: (value) => ref
          .read(authControllerProvider.notifier)
          .changeRecoveryPassphrase(newPassphrase: value),
    ),
  );
}

Future<void> _showDeleteAccountDialog(
  BuildContext sheetContext,
  WidgetRef ref,
) {
  return showDialog<void>(
    context: sheetContext,
    builder: (_) => _DeleteAccountDialog(
      onDeleted: () {
        if (sheetContext.mounted) {
          Navigator.of(sheetContext).pop();
        }
      },
    ),
  );
}

class _SecretUpdateDialog extends StatefulWidget {
  const _SecretUpdateDialog({
    required this.title,
    required this.subtitle,
    required this.fieldLabel,
    required this.confirmLabel,
    required this.minLength,
    required this.tooShortError,
    required this.mismatchError,
    required this.submitLabel,
    required this.onSubmit,
  });

  final String title;
  final String subtitle;
  final String fieldLabel;
  final String confirmLabel;
  final int minLength;
  final String tooShortError;
  final String mismatchError;
  final String submitLabel;
  final Future<String?> Function(String value) onSubmit;

  @override
  State<_SecretUpdateDialog> createState() => _SecretUpdateDialogState();
}

class _SecretUpdateDialogState extends State<_SecretUpdateDialog> {
  final _firstCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _firstCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final value = _firstCtrl.text;
    final confirm = _confirmCtrl.text;
    if (value.length < widget.minLength) {
      setState(() => _error = widget.tooShortError);
      return;
    }
    if (value != confirm) {
      setState(() => _error = widget.mismatchError);
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    final err = await widget.onSubmit(value);
    if (!mounted) return;
    if (err != null) {
      setState(() {
        _saving = false;
        _error = err;
      });
      return;
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AlertDialog(
      title: Text(widget.title),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.subtitle,
              style: AppTypography.secondaryBodySmall(context),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _firstCtrl,
              obscureText: true,
              enabled: !_saving,
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(labelText: widget.fieldLabel),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _confirmCtrl,
              obscureText: true,
              enabled: !_saving,
              onSubmitted: (_) => _submit(),
              decoration: InputDecoration(labelText: widget.confirmLabel),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(_error!, style: AppTypography.errorSmall(scheme)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving ? null : _submit,
          child: Text(_saving ? 'Saving...' : widget.submitLabel),
        ),
      ],
    );
  }
}

class _DeleteAccountDialog extends ConsumerStatefulWidget {
  const _DeleteAccountDialog({required this.onDeleted});

  final VoidCallback onDeleted;

  @override
  ConsumerState<_DeleteAccountDialog> createState() =>
      _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends ConsumerState<_DeleteAccountDialog> {
  final _confirmCtrl = TextEditingController();
  bool _deleting = false;
  String? _error;

  @override
  void dispose() {
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    if (_confirmCtrl.text.trim() != 'DELETE') {
      setState(() => _error = 'Type DELETE to confirm permanent deletion.');
      return;
    }

    setState(() {
      _deleting = true;
      _error = null;
    });

    final err = await ref.read(authControllerProvider.notifier).deleteAccount();
    if (!mounted) return;
    if (err != null) {
      setState(() {
        _deleting = false;
        _error = err;
      });
      return;
    }
    Navigator.of(context).pop();
    widget.onDeleted();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AlertDialog(
      title: const Text('Delete Account'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'This permanently deletes your account, profile, friends, key backups, and all messages. This action cannot be undone.',
              style: AppTypography.secondaryBodySmall(context),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _confirmCtrl,
              enabled: !_deleting,
              decoration: const InputDecoration(
                labelText: 'Type DELETE to confirm',
                hintText: 'DELETE',
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(_error!, style: AppTypography.errorSmall(scheme)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _deleting ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: scheme.error,
            foregroundColor: scheme.onError,
          ),
          onPressed: _deleting ? null : _delete,
          child: Text(_deleting ? 'Deleting...' : 'Delete Permanently'),
        ),
      ],
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({
    required this.title,
    required this.icon,
    this.iconColor,
  });

  final String title;
  final IconData icon;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        Icon(icon, size: 18, color: iconColor ?? scheme.primary),
        const SizedBox(width: 8),
        Text(
          title,
          style: AppTypography.semiBoldTitleSmall(context),
        ),
      ],
    );
  }
}
