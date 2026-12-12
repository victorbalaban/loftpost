import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme/app_theme.dart';
import 'push_controller.dart';

/// Guides non-standalone iOS Safari users to install Loftpost to the Home Screen
/// so full-screen mode, persistent storage, and Web Push alerts work.
class IosInstallBanner extends ConsumerWidget {
  const IosInstallBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final push = ref.watch(pushControllerProvider);
    if (!push.showIosInstallBanner) return const SizedBox.shrink();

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
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            Icon(Icons.ios_share, color: scheme.primary, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Install Loftpost for Pigeon Alerts & persistent storage: tap Share -> Add to Home Screen.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
            IconButton(
              tooltip: 'Dismiss',
              onPressed:
                  ref.read(pushControllerProvider.notifier).dismissIosBanner,
              icon: const Icon(Icons.close, size: 18),
            ),
          ],
        ),
      ),
    );
  }
}
