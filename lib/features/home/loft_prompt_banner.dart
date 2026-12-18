import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../push/android_install_banner.dart';
import '../../push/push_controller.dart';
import '../auth/auth_controller.dart';
import '../auth/auth_models.dart';

/// Displays one-tap onboarding prompts after entering the unlocked app:
/// 1. Enable biometric (Face ID / Touch ID) unlock if not yet enrolled.
/// 2. Enable pigeon landing notifications if permission has not been requested.
class LoftPromptBanner extends ConsumerStatefulWidget {
  const LoftPromptBanner({super.key});

  @override
  ConsumerState<LoftPromptBanner> createState() => _LoftPromptBannerState();
}

class _LoftPromptBannerState extends ConsumerState<LoftPromptBanner> {
  bool _biometricDismissed = false;

  @override
  Widget build(BuildContext context) {
    final push = ref.watch(pushControllerProvider);
    final pwaInstall = ref.watch(pwaInstallControllerProvider);
    if (push.showIosInstallBanner || pwaInstall.showBanner) {
      return const SizedBox.shrink();
    }

    final vault = ref.watch(authControllerProvider);
    final webAuthnSupported = ref.watch(webAuthnPrfClientProvider).isSupported;

    final showBiometricPrompt =
        vault.stage == VaultStage.unlocked &&
        !vault.hasPasskeyPrf &&
        webAuthnSupported &&
        !_biometricDismissed;

    if (showBiometricPrompt) {
      return _ActionPromptBanner(
        icon: Icons.fingerprint,
        message:
            'Sometimes pigeons get lost. Enable Face ID / Touch ID so only you can read your messages.',
        actionLabel: vault.isBusy ? 'Enabling...' : 'Enable',
        onAction: vault.isBusy
            ? null
            : () => ref.read(authControllerProvider.notifier).enrollPasskeyPrf(),
        onDismiss: () => setState(() => _biometricDismissed = true),
      );
    }

    if (push.showPermissionPrompt) {
      return _ActionPromptBanner(
        icon: Icons.notifications_active_outlined,
        message:
            'Turn on notifications so you know when a pigeon lands at your loft.',
        actionLabel: push.isBusy ? 'Enabling...' : 'Allow',
        onAction: push.isBusy
            ? null
            : () => ref.read(pushControllerProvider.notifier).enablePigeonAlerts(),
        onDismiss: () =>
            ref.read(pushControllerProvider.notifier).dismissPermissionPrompt(),
      );
    }

    return const SizedBox.shrink();
  }
}

class _ActionPromptBanner extends StatelessWidget {
  const _ActionPromptBanner({
    required this.icon,
    required this.message,
    required this.actionLabel,
    required this.onAction,
    required this.onDismiss,
  });

  final IconData icon;
  final String message;
  final String actionLabel;
  final VoidCallback? onAction;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final semantic = AppColors.of(context);
    return Material(
      color: semantic.postItBg,
      shape: Border(
        bottom: BorderSide(
          color: semantic.borderSketch,
          width: AppTheme.borderWidth,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: Row(
          children: [
            Icon(icon, color: scheme.primary, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
            const SizedBox(width: 8),
            TextButton(
              onPressed: onAction,
              child: Text(actionLabel),
            ),
            IconButton(
              tooltip: 'Dismiss',
              onPressed: onDismiss,
              icon: const Icon(Icons.close, size: 18),
            ),
          ],
        ),
      ),
    );
  }
}
