import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../geo/h3_location_service.dart';
import '../chat/e2ee_chat_view.dart';
import '../flights/flight_gamification.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/loftpost_title.dart';
import '../flights/flight_map_view.dart';
import 'demo_controller.dart';

class DemoScreen extends ConsumerStatefulWidget {
  const DemoScreen({super.key});

  @override
  ConsumerState<DemoScreen> createState() => _DemoScreenState();
}

class _DemoScreenState extends ConsumerState<DemoScreen> {
  int _tabIndex = 0;
  final _msgCtrl = TextEditingController();

  @override
  void dispose() {
    _msgCtrl.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _msgCtrl.text;
    if (text.trim().isEmpty) return;
    _msgCtrl.clear();
    await ref.read(demoControllerProvider.notifier).sendDemoMessage(text);
  }

  @override
  Widget build(BuildContext context) {
    final demo = ref.watch(demoControllerProvider);
    final ctrl = ref.read(demoControllerProvider.notifier);
    final activeCount = demo.activeFlights.length;
    final stats = FlightStats.fromFlights(demo.flights, demo.nowUtc);
    final scheme = Theme.of(context).colorScheme;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_tabIndex != 0) {
          setState(() => _tabIndex = 0);
        } else {
          ctrl.exitDemoMode();
        }
      },
      child: Scaffold(
      appBar: AppBar(
        title: const LoftpostAppBarTitle(),
        actions: [
          if (activeCount > 0)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: Chip(
                avatar: const Icon(Icons.flight, size: 15),
                label: Text('$activeCount flying'),
              ),
            ),
          TextButton.icon(
            onPressed: ctrl.exitDemoMode,
            icon: const Icon(Icons.close, size: 18),
            label: const Text('Exit Demo'),
          ),
        ],
      ),
      body: Column(
        children: [
          Material(
            color: AppColors.of(context).postItBg,
            shape: Border(
              bottom: BorderSide(
                color: AppColors.of(context).borderSketch,
                width: AppTheme.borderWidth,
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(
                children: [
                  Icon(Icons.auto_awesome, color: scheme.primary, size: 18),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Demo Mode • Messages are encrypted live & pigeons fly in 10 seconds.',
                      style: AppTypography.demoBanner,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (demo.landingNotice != null)
            Material(
              color: AppColors.of(context).bubbleIncomingSealed,
              shape: Border(
                bottom: BorderSide(
                  color: AppColors.of(context).borderSketch,
                  width: AppTheme.borderWidth,
                ),
              ),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                child: Row(
                  children: [
                    Icon(
                      Icons.notifications_active,
                      color: scheme.secondary,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        demo.landingNotice!,
                        style: AppTypography.demoNotice,
                      ),
                    ),
                    TextButton(
                      onPressed: () {
                        ctrl.clearNotice();
                        setState(() => _tabIndex = 1);
                      },
                      child: const Text('Read'),
                    ),
                    IconButton(
                      onPressed: ctrl.clearNotice,
                      icon: const Icon(Icons.close, size: 16),
                    ),
                  ],
                ),
              ),
            ),
          Expanded(
            child: IndexedStack(
              index: _tabIndex,
              children: [
                FlightMapCanvas(
                  myLocation: demo.myLocation,
                  flights: demo.flights,
                  nowUtc: demo.nowUtc,
                  myUserId: DemoState.myUserId,
                  contactNames: const {DemoState.pipUserId: '@pip_tokyo'},
                  windByFlightId: demo.windByFlightId,
                  isSyncingLocation: false,
                  onSelectCity: ctrl.setDemoCity,
                ),
                _DemoChatTab(
                  demo: demo,
                  controller: _msgCtrl,
                  onSend: _send,
                ),
                _DemoStatsTab(
                  stats: stats,
                  onPickCity: ctrl.setDemoCity,
                  onExitDemo: ctrl.exitDemoMode,
                ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tabIndex,
        onDestinationSelected: (idx) => setState(() => _tabIndex = idx),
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
          const NavigationDestination(
            icon: Icon(Icons.emoji_events_outlined),
            selectedIcon: Icon(Icons.emoji_events),
            label: 'Flight Log',
          ),
        ],
      ),
    ),
    );
  }
}

class _DemoChatTab extends StatelessWidget {
  const _DemoChatTab({
    required this.demo,
    required this.controller,
    required this.onSend,
  });

  final DemoState demo;
  final TextEditingController controller;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    final sorted = [...demo.flights]
      ..sort((a, b) => a.sentAt.compareTo(b.sentAt));

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
          child: Row(
            children: [
              const CircleAvatar(
                radius: 16,
                child: Icon(Icons.flutter_dash, size: 18),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Pip in Tokyo (@pip_tokyo)',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    Text(
                      'Replies automatically after your pigeon lands',
                      style: AppTypography.mutedBodySmall(context),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: ListView.builder(
            reverse: true,
            padding: const EdgeInsets.all(12),
            itemCount: sorted.length,
            itemBuilder: (context, index) {
              final flight = sorted[sorted.length - 1 - index];
              return PigeonMessageBubble(
                flight: flight,
                isMine: flight.senderId == DemoState.myUserId,
                nowUtc: demo.nowUtc,
                clearText: demo.decryptedById[flight.id],
                wind: demo.windByFlightId[flight.id],
              );
            },
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: controller,
                    minLines: 1,
                    maxLines: 3,
                    keyboardType: TextInputType.multiline,
                    textInputAction: TextInputAction.newline,
                    decoration: const InputDecoration(
                      hintText: 'Write a note to Pip in Tokyo...',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: demo.isSending ? null : onSend,
                  icon: const Icon(Icons.send_rounded),
                  label: const Text('Send'),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _DemoStatsTab extends StatelessWidget {
  const _DemoStatsTab({
    required this.stats,
    required this.onPickCity,
    required this.onExitDemo,
  });

  final FlightStats stats;
  final ValueChanged<CoarseCityPreset> onPickCity;
  final VoidCallback onExitDemo;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 500),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(Icons.emoji_events, color: scheme.primary),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Rank: ${stats.rankTitle}',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      Chip(label: Text('${stats.totalFlights} flights')),
                      Chip(
                        label: Text(
                          '${stats.totalKm.toStringAsFixed(0)} km flown',
                        ),
                      ),
                      Chip(
                        label: Text(
                          'Best: ${stats.longestKm.toStringAsFixed(0)} km',
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: 28),
                  Text(
                    'Change your starting city',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final city in kFallbackCityPresets)
                        ActionChip(
                          label: Text(city.name),
                          onPressed: () => onPickCity(city),
                        ),
                    ],
                  ),
                  const Divider(height: 28),
                  Text(
                    'How Loftpost protects you',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '• Only you and your friend can read message text.\n'
                    '• Your exact GPS coordinates never leave your device.\n'
                    '• Incoming messages stay sealed until the pigeon lands.',
                    style: AppTypography.helperBody(context),
                  ),
                  const SizedBox(height: 18),
                  OutlinedButton.icon(
                    onPressed: onExitDemo,
                    icon: const Icon(Icons.logout),
                    label: const Text('Back to Sign In'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
