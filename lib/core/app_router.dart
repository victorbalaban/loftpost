import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../features/auth/auth_controller.dart';
import '../features/auth/auth_models.dart';
import '../features/auth/auth_screen.dart';
import '../features/auth/unlock_vault_screen.dart';
import '../features/chat/e2ee_chat_view.dart';
import '../features/demo/demo_controller.dart';
import '../features/demo/demo_screen.dart';
import '../features/flights/flight_map_view.dart';
import '../features/home/loft_shell_screen.dart';
import '../features/profile/profile_view.dart';

final appRouterProvider = Provider<GoRouter>((ref) {
  final refreshListenable = _RouterRefreshListenable(ref);
  ref.onDispose(refreshListenable.dispose);
  return AppRouter.create(ref, refreshListenable: refreshListenable);
});

/// Centralizes GoRouter configuration, auth/demo redirects, and shell branches.
class AppRouter {
  const AppRouter._();

  static const String loading = '/loading';
  static const String auth = '/auth';
  static const String unlock = '/unlock';
  static const String demo = '/demo';
  static const String map = '/map';
  static const String messages = '/messages';
  static const String profile = '/profile';

  static GoRouter create(Ref ref, {required Listenable refreshListenable}) {
    return GoRouter(
      initialLocation: loading,
      refreshListenable: refreshListenable,
      redirect: (context, state) {
        final demoState = ref.read(demoControllerProvider);
        final vault = ref.read(authControllerProvider);
        final loc = state.matchedLocation;

        if (demoState.isActive) {
          return loc == demo ? null : demo;
        }

        final target = switch (vault.stage) {
          VaultStage.loading => loading,
          VaultStage.locked => unlock,
          VaultStage.unlocked => map,
          VaultStage.unconfigured || VaultStage.unauthenticated || VaultStage.needsKeySetup => auth,
        };

        if (target == map) {
          if (loc == map || loc.startsWith(messages) || loc == profile) {
            return null;
          }
          return map;
        }

        return loc == target ? null : target;
      },
      errorBuilder: (context, state) => const Scaffold(body: Center(child: CircularProgressIndicator())),
      routes: [
        GoRoute(
          path: loading,
          builder:
              (context, state) =>
                  PopScope(canPop: !kIsWeb, child: const Scaffold(body: Center(child: CircularProgressIndicator()))),
        ),
        GoRoute(path: auth, builder: (context, state) => PopScope(canPop: !kIsWeb, child: const AuthScreen())),
        GoRoute(path: unlock, builder: (context, state) => PopScope(canPop: !kIsWeb, child: const UnlockVaultScreen())),
        GoRoute(path: demo, builder: (context, state) => const DemoScreen()),
        StatefulShellRoute.indexedStack(
          builder: (context, state, navigationShell) => LoftShellScreen(navigationShell: navigationShell),
          branches: [
            StatefulShellBranch(routes: [GoRoute(path: map, builder: (context, state) => const FlightMapView())]),
            StatefulShellBranch(
              routes: [
                GoRoute(
                  path: messages,
                  builder: (context, state) => const E2eeChatView(),
                  routes: [
                    GoRoute(
                      path: ':peerId',
                      builder: (context, state) => E2eeChatView(routePeerId: state.pathParameters['peerId']),
                    ),
                  ],
                ),
              ],
            ),
            StatefulShellBranch(
              routes: [
                GoRoute(
                  path: profile,
                  builder:
                      (context, state) => ProfileView(
                        onNavigateToMap: () => Router.neglect(
                          context,
                          () => StatefulNavigationShell.of(context).goBranch(0),
                        ),
                        onNavigateToChat: (peerId) => context.go('$messages/$peerId'),
                      ),
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }
}

class _RouterRefreshListenable extends ChangeNotifier {
  _RouterRefreshListenable(Ref ref) {
    _subDemo = ref.listen(demoControllerProvider, (_, _) => notifyListeners());
    _subAuth = ref.listen(authControllerProvider, (_, _) => notifyListeners());
  }

  late final ProviderSubscription<DemoState> _subDemo;
  late final ProviderSubscription<AuthVaultState> _subAuth;

  @override
  void dispose() {
    _subDemo.close();
    _subAuth.close();
    super.dispose();
  }
}
