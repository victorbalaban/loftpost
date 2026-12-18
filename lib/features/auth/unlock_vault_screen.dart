import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../push/android_install_banner.dart';
import '../../push/ios_install_banner.dart';
import 'auth_controller.dart';

class UnlockVaultScreen extends ConsumerStatefulWidget {
  const UnlockVaultScreen({super.key});

  @override
  ConsumerState<UnlockVaultScreen> createState() => _UnlockVaultScreenState();
}

class _UnlockVaultScreenState extends ConsumerState<UnlockVaultScreen> {
  final _passphraseCtrl = TextEditingController();
  bool _obscure = true;

  @override
  void dispose() {
    _passphraseCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final vault = ref.watch(authControllerProvider);
    final ctrl = ref.read(authControllerProvider.notifier);
    final webAuthnSupported = ref.watch(webAuthnPrfClientProvider).isSupported;
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Unlock Your Messages'),
        actions: [
          TextButton.icon(
            onPressed: vault.isBusy ? null : ctrl.signOut,
            icon: const Icon(Icons.logout, size: 18),
            label: const Text('Sign Out'),
          ),
        ],
      ),
      body: Column(
        children: [
          const IosInstallBanner(),
          const AndroidInstallBanner(),
          Expanded(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: Container(
                    decoration: AppTheme.sketchBox(context),
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.lock_rounded,
                                  color: scheme.primary, size: 28),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '@${vault.profile?.username ?? 'friend'}',
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium,
                                    ),
                                    Text(
                                      'Your private messages stay locked until you unlock them on this device.',
                                      style: AppTypography.secondaryBodySmall(
                                        context,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          if (vault.errorMessage != null) ...[
                            Text(
                              vault.errorMessage!,
                              style: AppTypography.errorBody(scheme),
                            ),
                            const SizedBox(height: 12),
                          ],
                          if (vault.infoMessage != null) ...[
                            Text(
                              vault.infoMessage!,
                              style: AppTypography.secondaryBody(scheme),
                            ),
                            const SizedBox(height: 12),
                          ],
                          if (vault.hasPasskeyPrf && webAuthnSupported) ...[
                            FilledButton.icon(
                              onPressed: vault.isBusy
                                  ? null
                                  : ctrl.unlockWithPasskeyPrf,
                              icon: const Icon(Icons.fingerprint),
                              label:
                                  const Text('Unlock with Face ID / Touch ID'),
                            ),
                            const SizedBox(height: 16),
                            const Row(
                              children: [
                                Expanded(child: Divider()),
                                Padding(
                                  padding: EdgeInsets.symmetric(horizontal: 12),
                                  child: Text('or use passphrase'),
                                ),
                                Expanded(child: Divider()),
                              ],
                            ),
                            const SizedBox(height: 16),
                          ],
                          TextField(
                            controller: _passphraseCtrl,
                            obscureText: _obscure,
                            onSubmitted: (_) {
                              if (!vault.isBusy &&
                                  _passphraseCtrl.text.isNotEmpty) {
                                ctrl.unlockWithPassphrase(_passphraseCtrl.text);
                              }
                            },
                            decoration: InputDecoration(
                              labelText: 'Recovery Passphrase',
                              prefixIcon: const Icon(Icons.key_outlined),
                              suffixIcon: IconButton(
                                onPressed: () =>
                                    setState(() => _obscure = !_obscure),
                                icon: Icon(
                                  _obscure
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                          if (vault.isBusy)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: Row(
                                children: [
                                  const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(child: Text(vault.busyMessage!)),
                                ],
                              ),
                            ),
                          OutlinedButton.icon(
                            onPressed: vault.isBusy
                                ? null
                                : () => ctrl.unlockWithPassphrase(
                                    _passphraseCtrl.text),
                            icon: const Icon(Icons.lock_open_rounded),
                            label: const Text('Unlock Messages'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
