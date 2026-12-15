import 'package:material_ui/material_ui.dart';

import '../../core/pwa/pwa_update_client.dart';
import '../../core/theme/app_theme.dart';

/// Displays a tappable banner when a new Service Worker version has activated.
class PwaUpdateBanner extends StatefulWidget {
  const PwaUpdateBanner({super.key, this.client});

  /// Optional client override for testing.
  final PwaUpdateClient? client;

  @override
  State<PwaUpdateBanner> createState() => _PwaUpdateBannerState();
}

class _PwaUpdateBannerState extends State<PwaUpdateBanner> {
  late final PwaUpdateClient _client;
  late final bool _ownsClient;
  bool _updateAvailable = false;
  bool _dismissed = false;

  @override
  void initState() {
    super.initState();
    _ownsClient = widget.client == null;
    _client = widget.client ?? createPwaUpdateClient();
    _updateAvailable = _client.isUpdateAvailable;
    _client.initialize(
      onUpdateAvailable: () {
        if (!mounted) return;
        setState(() => _updateAvailable = true);
      },
    );
  }

  @override
  void dispose() {
    if (_ownsClient) {
      _client.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_updateAvailable || _dismissed) {
      return const SizedBox.shrink();
    }

    final scheme = Theme.of(context).colorScheme;
    final semantic = AppColors.of(context);

    return Material(
      color: semantic.postItBg,
      shape: Border(bottom: BorderSide(color: semantic.borderSketch, width: AppTheme.borderWidth)),
      child: InkWell(
        onTap: _client.reloadApp,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(
            children: [
              Icon(Icons.refresh, color: scheme.primary, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Update available, tap to refresh',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
              IconButton(
                tooltip: 'Dismiss',
                onPressed: () => setState(() => _dismissed = true),
                icon: const Icon(Icons.close, size: 18),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
