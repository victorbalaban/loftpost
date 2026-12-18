import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/pwa/pwa_install_client.dart';
import '../core/theme/app_theme.dart';

final pwaInstallClientProvider =
    Provider<PwaInstallClient>((ref) => createPwaInstallClient());

class PwaInstallState {
  const PwaInstallState({
    this.isAndroidNonStandalone = false,
    this.canPromptInstall = false,
    this.dismissed = false,
    this.isBusy = false,
  });

  final bool isAndroidNonStandalone;
  final bool canPromptInstall;
  final bool dismissed;
  final bool isBusy;

  bool get showBanner => isAndroidNonStandalone && !dismissed;

  PwaInstallState copyWith({
    bool? isAndroidNonStandalone,
    bool? canPromptInstall,
    bool? dismissed,
    bool? isBusy,
  }) {
    return PwaInstallState(
      isAndroidNonStandalone:
          isAndroidNonStandalone ?? this.isAndroidNonStandalone,
      canPromptInstall: canPromptInstall ?? this.canPromptInstall,
      dismissed: dismissed ?? this.dismissed,
      isBusy: isBusy ?? this.isBusy,
    );
  }
}

final pwaInstallControllerProvider =
    NotifierProvider<PwaInstallController, PwaInstallState>(
  PwaInstallController.new,
);

class PwaInstallController extends Notifier<PwaInstallState> {
  @override
  PwaInstallState build() {
    final client = ref.watch(pwaInstallClientProvider);
    client.initialize(onStateChanged: _syncFromClient);
    ref.onDispose(client.dispose);
    return PwaInstallState(
      isAndroidNonStandalone: client.isAndroidNonStandalone,
      canPromptInstall: client.canPromptInstall,
    );
  }

  void _syncFromClient() {
    final client = ref.read(pwaInstallClientProvider);
    state = state.copyWith(
      isAndroidNonStandalone: client.isAndroidNonStandalone,
      canPromptInstall: client.canPromptInstall,
    );
  }

  void dismiss() {
    state = state.copyWith(dismissed: true);
  }

  Future<void> installApp() async {
    if (state.isBusy) return;
    state = state.copyWith(isBusy: true);
    final client = ref.read(pwaInstallClientProvider);
    await client.promptInstall();
    state = state.copyWith(
      isBusy: false,
      dismissed: true,
      isAndroidNonStandalone: client.isAndroidNonStandalone,
      canPromptInstall: client.canPromptInstall,
    );
  }
}

/// Guides non-standalone Android users to install Loftpost as a PWA,
/// triggering the native browser install prompt when `beforeinstallprompt`
/// is available or showing manual Chrome menu instructions otherwise.
class AndroidInstallBanner extends ConsumerWidget {
  const AndroidInstallBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final install = ref.watch(pwaInstallControllerProvider);
    if (!install.showBanner) return const SizedBox.shrink();

    final scheme = Theme.of(context).colorScheme;
    final semantic = AppColors.of(context);
    final ctrl = ref.read(pwaInstallControllerProvider.notifier);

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
            Icon(Icons.install_mobile, color: scheme.primary, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                install.canPromptInstall
                    ? 'Install Loftpost for full-screen mode & Pigeon Alerts.'
                    : 'Install Loftpost for full-screen mode & Pigeon Alerts: tap Menu (⋮) -> Install app.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
            if (install.canPromptInstall) ...[
              const SizedBox(width: 8),
              TextButton(
                onPressed: install.isBusy ? null : ctrl.installApp,
                child: Text(install.isBusy ? 'Installing...' : 'Install'),
              ),
            ],
            IconButton(
              tooltip: 'Dismiss',
              onPressed: ctrl.dismiss,
              icon: const Icon(Icons.close, size: 18),
            ),
          ],
        ),
      ),
    );
  }
}
