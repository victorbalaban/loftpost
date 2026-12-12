import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/theme_controller.dart';
import '../../geo/h3_location_service.dart';
import '../../push/push_controller.dart';
import '../../push/web_push_client.dart';
import '../auth/auth_controller.dart';
import '../demo/demo_controller.dart';
import '../flights/loft_controller.dart';

/// Opens the Settings modal sheet for Vault, Location, Push, Demo & Sign Out.
Future<void> showSettingsSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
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
    final loft = ref.watch(loftControllerProvider);
    final loftCtrl = ref.read(loftControllerProvider.notifier);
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
            _SectionLabel(title: 'Vault & Security', icon: Icons.shield_outlined),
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
            if (!vault.hasPasskeyPrf) ...[
              const SizedBox(height: 12),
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
            _SectionLabel(
              title: 'Neighborhood & Location',
              icon: Icons.location_on_outlined,
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: loft.isSyncingLocation
                  ? null
                  : loftCtrl.syncForegroundLocation,
              icon: const Icon(Icons.my_location),
              label: Text(
                loft.myLocation != null
                    ? 'Update My Neighborhood'
                    : 'Set My Neighborhood',
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final city in kFallbackCityPresets)
                  ActionChip(
                    label: Text(city.name),
                    onPressed: loft.isSyncingLocation
                        ? null
                        : () => loftCtrl.applyCityPreset(city),
                  ),
              ],
            ),
            const Divider(height: 32),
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
            _SectionLabel(title: 'Session', icon: Icons.tune_outlined),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () {
                Navigator.of(context).pop();
                ref.read(demoControllerProvider.notifier).enterDemoMode();
              },
              icon: const Icon(Icons.play_arrow_rounded),
              label: const Text('Open Demo Mode'),
            ),
            const SizedBox(height: 10),
            TextButton.icon(
              style: TextButton.styleFrom(foregroundColor: scheme.error),
              onPressed: () {
                Navigator.of(context).pop();
                authCtrl.signOut();
              },
              icon: const Icon(Icons.logout),
              label: const Text('Sign Out'),
            ),
          ],
        );
      },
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
