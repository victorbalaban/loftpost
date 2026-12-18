import 'package:flutter/widgets.dart';

import 'turnstile_widget_stub.dart'
    if (dart.library.js_interop) 'turnstile_widget_web.dart' as impl;

/// Renders a Cloudflare Turnstile verification widget on Web when
/// [siteKey] is non-empty, and reports the single-use verification token.
class TurnstileWidget extends StatelessWidget {
  const TurnstileWidget({
    super.key,
    required this.siteKey,
    required this.onTokenChanged,
    this.isDark = false,
    this.resetNonce = 0,
  });

  final String siteKey;
  final ValueChanged<String?> onTokenChanged;
  final bool isDark;
  final int resetNonce;

  @override
  Widget build(BuildContext context) {
    if (siteKey.trim().isEmpty) return const SizedBox.shrink();
    return impl.buildTurnstileWidget(
      siteKey: siteKey.trim(),
      onTokenChanged: onTokenChanged,
      isDark: isDark,
      resetNonce: resetNonce,
    );
  }
}
