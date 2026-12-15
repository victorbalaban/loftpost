import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/loftpost_title.dart';
import '../../push/ios_install_banner.dart';
import '../../push/web_badge_client.dart';
import '../auth/auth_controller.dart';
import '../flights/loft_controller.dart';
import 'loft_prompt_banner.dart';
import 'pwa_update_banner.dart';
import '../profile/settings_sheet.dart';

/// Authenticated & unlocked application shell with Map, Messages, and Profile tabs.
class LoftShellScreen extends ConsumerStatefulWidget {
  const LoftShellScreen({
    super.key,
    required this.navigationShell,
  });

  final StatefulNavigationShell navigationShell;

  @override
  ConsumerState<LoftShellScreen> createState() => _LoftShellScreenState();
}

class _LoftShellScreenState extends ConsumerState<LoftShellScreen> {
  late final WebBadgeClient _badgeClient;

  @override
  void initState() {
    super.initState();
    _badgeClient = createWebBadgeClient();
    _badgeClient.initializeListeners(
      onNavigateRoute: (route) {
        if (!mounted) return;
        GoRouter.of(context).go(route);
      },
    );
  }

  @override
  void dispose() {
    _badgeClient.setUnreadCount(0);
    _badgeClient.dispose();
    super.dispose();
  }

  void _selectTab(BuildContext context, int idx) {
    final tabIndex = widget.navigationShell.currentIndex;
    final router = GoRouter.of(context);
    if (idx != tabIndex && tabIndex == 1 && router.canPop()) {
      router.pop();
    }
    Router.neglect(
      context,
      () => widget.navigationShell.goBranch(
        idx,
        initialLocation: idx == tabIndex,
      ),
    );
  }

  bool _isViewingSenderThread(BuildContext context, String senderId, LoftState loft) {
    if (widget.navigationShell.currentIndex != 1) return false;
    final path = GoRouterState.of(context).uri.path;
    if (path == '/messages/$senderId') return true;
    final isDesktop = MediaQuery.sizeOf(context).width >= 720;
    return isDesktop && loft.selectedPeerId == senderId;
  }

  @override
  Widget build(BuildContext context) {
    final loft = ref.watch(loftControllerProvider);
    final myUserId = ref.watch(authControllerProvider).userId;
    final activeCount = loft.activeFlights.length;
    final unreadMessagesCount = loft.totalUnreadCount(myUserId);
    final incomingRequestsCount =
        myUserId == null ? 0 : loft.incomingRequests(myUserId).length;
    final totalOsBadge = unreadMessagesCount + incomingRequestsCount;
    final tabIndex = widget.navigationShell.currentIndex;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _badgeClient.setUnreadCount(totalOsBadge);
      }
    });

    ref.listen<ArrivalCue?>(
      loftControllerProvider.select((s) => s.latestArrivalCue),
      (previous, next) {
        if (next == null || next.flightId == previous?.flightId) return;
        if (!mounted) return;
        final currentLoft = ref.read(loftControllerProvider);
        if (_isViewingSenderThread(context, next.senderId, currentLoft)) {
          ref.read(loftControllerProvider.notifier).markPeerAsRead(next.senderId);
          return;
        }
        final messenger = ScaffoldMessenger.maybeOf(context);
        if (messenger == null) return;
        messenger.hideCurrentSnackBar();
        messenger.showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 5),
            content: Text('Pigeon from ${next.senderName} landed!'),
            action: SnackBarAction(
              label: 'View',
              onPressed: () {
                ref
                    .read(loftControllerProvider.notifier)
                    .selectPeer(next.senderId);
                GoRouter.of(context).go('/messages/${next.senderId}');
              },
            ),
          ),
        );
      },
    );

    final semantic = AppColors.of(context);

    return PopScope(
      canPop: tabIndex == 0 && !kIsWeb,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && tabIndex != 0) {
          _selectTab(context, 0);
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: const LoftpostAppBarTitle(),
          shape: Border(
            bottom: BorderSide(
              color: semantic.borderSketch,
              width: AppTheme.borderWidth,
            ),
          ),
          actions: [
            if (activeCount > 0)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Chip(
                  avatar: const Icon(Icons.flight, size: 16),
                  label: Text('$activeCount flying'),
                ),
              ),
            if (tabIndex == 2)
              IconButton(
                tooltip: 'Settings',
                onPressed: () => showSettingsSheet(context),
                icon: const Icon(Icons.settings_outlined),
              ),
            IconButton(
              tooltip: 'Lock messages',
              onPressed: ref.read(authControllerProvider.notifier).lockVault,
              icon: const Icon(Icons.lock_outline),
            ),
          ],
        ),
        body: Column(
          children: [
            const PwaUpdateBanner(),
            const IosInstallBanner(),
            const LoftPromptBanner(),
            Expanded(child: widget.navigationShell),
          ],
        ),
        bottomNavigationBar: Container(
          decoration: BoxDecoration(
            border: Border(
              top: BorderSide(
                color: semantic.borderSketch,
                width: AppTheme.borderWidth,
              ),
            ),
          ),
          child: Builder(
            builder: (context) {
              final mq = MediaQuery.of(context);
              return MediaQuery(
                data: mq.copyWith(
                  padding: mq.padding.copyWith(
                    bottom: math.min(mq.padding.bottom, 8.0),
                  ),
                ),
                child: NavigationBar(
                  selectedIndex: tabIndex,
                  onDestinationSelected: (idx) => _selectTab(context, idx),
                  destinations: [
                    NavigationDestination(
                      icon: Badge(
                        isLabelVisible: activeCount > 0,
                        label: Text('$activeCount'),
                        child: const Icon(Icons.map_outlined),
                      ),
                      selectedIcon: const Icon(Icons.map),
                      label: 'Map',
                    ),
                    NavigationDestination(
                      icon: Badge(
                        isLabelVisible: unreadMessagesCount > 0,
                        label: Text('$unreadMessagesCount'),
                        child: const Icon(Icons.chat_bubble_outline),
                      ),
                      selectedIcon: Badge(
                        isLabelVisible: unreadMessagesCount > 0,
                        label: Text('$unreadMessagesCount'),
                        child: const Icon(Icons.chat_bubble),
                      ),
                      label: 'Messages',
                    ),
                    NavigationDestination(
                      icon: Badge(
                        isLabelVisible: incomingRequestsCount > 0,
                        label: Text('$incomingRequestsCount'),
                        child: const Icon(Icons.person_outline),
                      ),
                      selectedIcon: Badge(
                        isLabelVisible: incomingRequestsCount > 0,
                        label: Text('$incomingRequestsCount'),
                        child: const Icon(Icons.person),
                      ),
                      label: 'Profile',
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
