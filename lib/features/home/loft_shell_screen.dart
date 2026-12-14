import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/loftpost_title.dart';
import '../../push/ios_install_banner.dart';
import '../auth/auth_controller.dart';
import '../chat/e2ee_chat_view.dart';
import '../flights/flight_map_view.dart';
import '../flights/loft_controller.dart';
import 'loft_prompt_banner.dart';
import '../profile/profile_view.dart';
import '../profile/settings_sheet.dart';

/// Authenticated & unlocked application shell with Map, Messages, and Profile tabs.
class LoftShellScreen extends ConsumerStatefulWidget {
  const LoftShellScreen({super.key});

  @override
  ConsumerState<LoftShellScreen> createState() => _LoftShellScreenState();
}

class _LoftShellScreenState extends ConsumerState<LoftShellScreen> {
  int _tabIndex = 0;

  @override
  Widget build(BuildContext context) {
    final loft = ref.watch(loftControllerProvider);
    final myUserId = ref.watch(authControllerProvider).userId;
    final activeCount = loft.activeFlights.length;
    final incomingRequestsCount =
        myUserId == null ? 0 : loft.incomingRequests(myUserId).length;

    final semantic = AppColors.of(context);

    return PopScope(
      canPop: _tabIndex == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _tabIndex != 0 && mounted) {
          setState(() => _tabIndex = 0);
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
          if (_tabIndex == 2)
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
          Expanded(
            child: IndexedStack(
              index: _tabIndex,
              children: [
                const FlightMapView(),
                E2eeChatView(isActive: _tabIndex == 1),
                ProfileView(
                  onNavigateToMap: () => setState(() => _tabIndex = 0),
                ),
              ],
            ),
          ),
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
                selectedIndex: _tabIndex,
                onDestinationSelected: (idx) =>
                    setState(() => _tabIndex = idx),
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
