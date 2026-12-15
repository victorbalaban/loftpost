import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/loftpost_title.dart';
import '../../push/ios_install_banner.dart';
import '../auth/auth_controller.dart';
import '../flights/loft_controller.dart';
import 'loft_prompt_banner.dart';
import '../profile/settings_sheet.dart';

/// Authenticated & unlocked application shell with Map, Messages, and Profile tabs.
class LoftShellScreen extends ConsumerWidget {
  const LoftShellScreen({
    super.key,
    required this.navigationShell,
  });

  final StatefulNavigationShell navigationShell;

  void _selectTab(BuildContext context, int idx) {
    final tabIndex = navigationShell.currentIndex;
    final router = GoRouter.of(context);
    if (idx != tabIndex && tabIndex == 1 && router.canPop()) {
      router.pop();
    }
    Router.neglect(
      context,
      () => navigationShell.goBranch(
        idx,
        initialLocation: idx == tabIndex,
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final loft = ref.watch(loftControllerProvider);
    final myUserId = ref.watch(authControllerProvider).userId;
    final activeCount = loft.activeFlights.length;
    final incomingRequestsCount =
        myUserId == null ? 0 : loft.incomingRequests(myUserId).length;
    final tabIndex = navigationShell.currentIndex;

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
            const IosInstallBanner(),
            const LoftPromptBanner(),
            Expanded(child: navigationShell),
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
                    const NavigationDestination(
                      icon: Icon(Icons.chat_bubble_outline),
                      selectedIcon: Icon(Icons.chat_bubble),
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
