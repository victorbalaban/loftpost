import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/config.dart';
import '../../core/external_link_stub.dart' if (dart.library.js_interop) '../../core/external_link_web.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/loftpost_title.dart';
import '../../push/android_install_banner.dart';
import '../../push/ios_install_banner.dart';
import '../demo/demo_controller.dart';
import 'auth_controller.dart';
import 'auth_models.dart';
import 'turnstile_widget.dart';

class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key});

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _usernameCtrl = TextEditingController();
  final _passphraseCtrl = TextEditingController();
  final _passphraseConfirmCtrl = TextEditingController();

  bool _isSignUp = false;
  bool _obscurePassword = true;
  bool _obscurePassphrase = true;
  String? _captchaToken;
  int _captchaResetNonce = 0;
  String? _localError;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _usernameCtrl.dispose();
    _passphraseCtrl.dispose();
    _passphraseConfirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit(VaultStage stage) async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final ctrl = ref.read(authControllerProvider.notifier);

    if (stage == VaultStage.needsKeySetup) {
      await ctrl.completeVaultSetup(username: _usernameCtrl.text, recoveryPassphrase: _passphraseCtrl.text);
      return;
    }

    if (AppConfig.isCaptchaConfigured &&
        (_captchaToken == null || _captchaToken!.isEmpty)) {
      setState(() {
        _localError = 'Please complete the human verification check first.';
      });
      return;
    }

    setState(() => _localError = null);

    if (_isSignUp) {
      await ctrl.signUp(
        email: _emailCtrl.text,
        password: _passwordCtrl.text,
        username: _usernameCtrl.text,
        recoveryPassphrase: _passphraseCtrl.text,
        captchaToken: _captchaToken,
      );
    } else {
      await ctrl.signIn(
        email: _emailCtrl.text,
        password: _passwordCtrl.text,
        captchaToken: _captchaToken,
      );
    }

    if (mounted && AppConfig.isCaptchaConfigured) {
      setState(() {
        _captchaToken = null;
        _captchaResetNonce++;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final vault = ref.watch(authControllerProvider);
    final isSetupOnly = vault.stage == VaultStage.needsKeySetup;
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            const IosInstallBanner(),
            const AndroidInstallBanner(),
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 460),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(
                          decoration: AppTheme.sketchBox(context),
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Form(
                              key: _formKey,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Row(
                                    children: [
                                      const LoftpostLogo(size: 46),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              'Loftpost',
                                              style: AppTypography.appTitle(Theme.of(context).textTheme.headlineSmall),
                                            ),
                                            Text(
                                              'Private messages that travel at pigeon speed',
                                              style: AppTypography.secondaryBodySmall(context),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 18),
                                  Container(
                                    padding: const EdgeInsets.all(14),
                                    decoration: AppTheme.sketchBox(
                                      context,
                                      color: AppColors.of(context).postItBg,
                                      borderRadius: AppRadii.callout,
                                      shadowOffset: const Offset(3, 3),
                                    ),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.stretch,
                                      children: [
                                        Text(
                                          'Want to see how it works?',
                                          style: Theme.of(context).textTheme.titleSmall,
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          'Send an encrypted note to Pip in Tokyo with live map tracking and 10-second flights.',
                                          style: AppTypography.secondaryBodySmall(context),
                                        ),
                                        const SizedBox(height: 10),
                                        FilledButton.icon(
                                          onPressed: () => ref.read(demoControllerProvider.notifier).enterDemoMode(),
                                          icon: const Icon(Icons.play_arrow_rounded),
                                          label: const Text('Try Demo Mode'),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 18),
                                  if (vault.stage == VaultStage.unconfigured)
                                    _BannerBox(
                                      color: scheme.secondary,
                                      icon: Icons.info_outline,
                                      text:
                                          'To sign in with a real account, add your Supabase details in .env (see README). You can use Demo Mode above right away!',
                                    )
                                  else ...[
                                    if (isSetupOnly)
                                      _BannerBox(
                                        color: scheme.secondary,
                                        icon: Icons.vpn_key_outlined,
                                        text:
                                            'Pick a username and recovery passphrase to protect your private messages.',
                                      ),
                                    if (vault.errorMessage != null) ...[
                                      _BannerBox(
                                        color: scheme.error,
                                        icon: Icons.error_outline,
                                        text: vault.errorMessage!,
                                      ),
                                      const SizedBox(height: 12),
                                    ],
                                    if (vault.infoMessage != null) ...[
                                      _BannerBox(
                                        color: scheme.secondary,
                                        icon: Icons.check_circle_outline,
                                        text: vault.infoMessage!,
                                      ),
                                      const SizedBox(height: 12),
                                    ],
                                    if (!isSetupOnly) ...[
                                      SegmentedButton<bool>(
                                        segments: const [
                                          ButtonSegment(value: false, label: Text('Sign In')),
                                          ButtonSegment(value: true, label: Text('New Account')),
                                        ],
                                        selected: {_isSignUp},
                                        onSelectionChanged:
                                            vault.isBusy ? null : (sel) => setState(() => _isSignUp = sel.first),
                                      ),
                                      const SizedBox(height: 16),
                                      TextFormField(
                                        controller: _emailCtrl,
                                        keyboardType: TextInputType.emailAddress,
                                        autofillHints: const [AutofillHints.email],
                                        decoration: const InputDecoration(
                                          labelText: 'Email',
                                          prefixIcon: Icon(Icons.email_outlined),
                                        ),
                                        validator: (v) {
                                          if (v == null || !v.contains('@')) {
                                            return 'Enter a valid email address';
                                          }
                                          return null;
                                        },
                                      ),
                                      const SizedBox(height: 12),
                                      TextFormField(
                                        controller: _passwordCtrl,
                                        obscureText: _obscurePassword,
                                        autofillHints: const [AutofillHints.password],
                                        decoration: InputDecoration(
                                          labelText: 'Password',
                                          prefixIcon: const Icon(Icons.lock_outline),
                                          suffixIcon: IconButton(
                                            onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                                            icon: Icon(
                                              _obscurePassword
                                                  ? Icons.visibility_outlined
                                                  : Icons.visibility_off_outlined,
                                            ),
                                          ),
                                        ),
                                        validator: (v) {
                                          if (v == null || v.length < 6) {
                                            return 'Minimum 6 characters';
                                          }
                                          return null;
                                        },
                                      ),
                                    ],
                                    if (_isSignUp || isSetupOnly) ...[
                                      const SizedBox(height: 12),
                                      TextFormField(
                                        controller: _usernameCtrl,
                                        decoration: const InputDecoration(
                                          labelText: 'Username (e.g. alex_bird)',
                                          prefixIcon: Icon(Icons.alternate_email),
                                        ),
                                        validator: (v) {
                                          final val = (v ?? '').trim();
                                          if (val.length < 2 || val.length > 32) {
                                            return 'Username must be 2–32 characters';
                                          }
                                          if (!RegExp(r'^[a-zA-Z0-9_.-]+$').hasMatch(val)) {
                                            return 'Letters, numbers, _, ., - only';
                                          }
                                          return null;
                                        },
                                      ),
                                      const SizedBox(height: 12),
                                      TextFormField(
                                        controller: _passphraseCtrl,
                                        obscureText: _obscurePassphrase,
                                        decoration: InputDecoration(
                                          labelText: 'Recovery Passphrase',
                                          helperText:
                                              'Lets you restore your private messages on any new phone or browser.',
                                          helperMaxLines: 2,
                                          prefixIcon: const Icon(Icons.shield_outlined),
                                          suffixIcon: IconButton(
                                            onPressed: () => setState(() => _obscurePassphrase = !_obscurePassphrase),
                                            icon: Icon(
                                              _obscurePassphrase
                                                  ? Icons.visibility_outlined
                                                  : Icons.visibility_off_outlined,
                                            ),
                                          ),
                                        ),
                                        validator: (v) {
                                          if (v == null || v.length < 8) {
                                            return 'Use at least 8 characters';
                                          }
                                          return null;
                                        },
                                      ),
                                      const SizedBox(height: 12),
                                      TextFormField(
                                        controller: _passphraseConfirmCtrl,
                                        obscureText: _obscurePassphrase,
                                        decoration: const InputDecoration(
                                          labelText: 'Confirm Recovery Passphrase',
                                          prefixIcon: Icon(Icons.verified_user_outlined),
                                        ),
                                        validator: (v) {
                                          if (v != _passphraseCtrl.text) {
                                            return 'Passphrases do not match';
                                          }
                                          return null;
                                        },
                                      ),
                                    ],
                                    const SizedBox(height: 16),
                                    if (!isSetupOnly && AppConfig.isCaptchaConfigured) ...[
                                      TurnstileWidget(
                                        siteKey: AppConfig.turnstileSiteKey,
                                        isDark: Theme.of(context).brightness == Brightness.dark,
                                        resetNonce: _captchaResetNonce,
                                        onTokenChanged: (token) {
                                          if (!mounted) return;
                                          setState(() {
                                            _captchaToken = token;
                                            if (token != null) _localError = null;
                                          });
                                        },
                                      ),
                                      const SizedBox(height: 12),
                                    ],
                                    if (_localError != null)
                                      Padding(
                                        padding: const EdgeInsets.only(bottom: 12),
                                        child: Text(
                                          _localError!,
                                          style: TextStyle(color: scheme.error),
                                        ),
                                      ),
                                    if (vault.isBusy)
                                      Padding(
                                        padding: const EdgeInsets.only(bottom: 12),
                                        child: Row(
                                          children: [
                                            const SizedBox(
                                              width: 18,
                                              height: 18,
                                              child: CircularProgressIndicator(strokeWidth: 2),
                                            ),
                                            const SizedBox(width: 12),
                                            Expanded(child: Text(vault.busyMessage!)),
                                          ],
                                        ),
                                      ),
                                    OutlinedButton.icon(
                                      onPressed: vault.isBusy ? null : () => _submit(vault.stage),
                                      icon: Icon((_isSignUp || isSetupOnly) ? Icons.key_rounded : Icons.login_rounded),
                                      label: Text(
                                        isSetupOnly
                                            ? 'Finish Setup'
                                            : _isSignUp
                                            ? 'Create Account'
                                            : 'Sign In',
                                      ),
                                    ),
                                    if (isSetupOnly) ...[
                                      const SizedBox(height: 8),
                                      TextButton(
                                        onPressed:
                                            vault.isBusy
                                                ? null
                                                : () => ref.read(authControllerProvider.notifier).signOut(),
                                        child: const Text('Use a different account'),
                                      ),
                                    ],
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        const _AuthFooter(),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BannerBox extends StatelessWidget {
  const _BannerBox({required this.color, required this.icon, required this.text});

  final Color color;
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: AppTheme.sketchBox(
        context,
        color: color.withValues(alpha: 0.10),
        borderColor: color,
        borderRadius: AppRadii.input,
        withShadow: false,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: Theme.of(context).textTheme.bodySmall)),
        ],
      ),
    );
  }
}

class _AuthFooter extends StatelessWidget {
  const _AuthFooter();

  static const String _repoUrl = 'https://github.com/victorbalaban/loftpost';

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 8,
        children: [
          Text('Made for slow chat.', style: AppTypography.secondaryBodySmall(context)),
          Tooltip(
            message: _repoUrl,
            child: OutlinedButton.icon(
              onPressed: () => openExternalUrl(_repoUrl),
              style: OutlinedButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                foregroundColor: scheme.onSurfaceVariant,
                side: BorderSide(color: scheme.outlineVariant),
                textStyle: Theme.of(context).textTheme.bodySmall,
              ),
              icon: SvgPicture.asset(
                'assets/github_icon.svg',
                width: 16,
                height: 16,
                colorFilter: ColorFilter.mode(scheme.onSurfaceVariant, BlendMode.srcIn),
                semanticsLabel: 'GitHub',
              ),
              label: const Text('GitHub'),
            ),
          ),
        ],
      ),
    );
  }
}
