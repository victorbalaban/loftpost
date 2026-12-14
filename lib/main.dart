import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/config.dart';
import 'core/web_back_guard.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_controller.dart';
import 'features/auth/auth_controller.dart';
import 'features/auth/auth_models.dart';
import 'features/auth/auth_screen.dart';
import 'features/auth/unlock_vault_screen.dart';
import 'features/demo/demo_controller.dart';
import 'features/demo/demo_screen.dart';
import 'features/home/loft_shell_screen.dart';

final GlobalKey<NavigatorState> _rootNavigatorKey = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (AppConfig.isSupabaseConfigured) {
    await Supabase.initialize(
      url: AppConfig.supabaseUrl,
      publishableKey: AppConfig.supabaseAnonKey,
    );
  }

  runApp(const ProviderScope(child: LoftpostApp()));

  if (kIsWeb) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      initWebBackGuard(
        onPopRoute: () => _rootNavigatorKey.currentState?.maybePop(),
      );
    });
  }
}

class LoftpostApp extends ConsumerWidget {
  const LoftpostApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final demo = ref.watch(demoControllerProvider);
    final vault = ref.watch(authControllerProvider);
    final themeMode = ref.watch(themeModeProvider);

    return MaterialApp(
      navigatorKey: _rootNavigatorKey,
      title: 'Loftpost',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: themeMode,
      home: PopScope(
        canPop: !kIsWeb,
        child: demo.isActive
            ? const DemoScreen()
            : switch (vault.stage) {
                VaultStage.loading => const Scaffold(
                    body: Center(child: CircularProgressIndicator()),
                  ),
                VaultStage.locked => const UnlockVaultScreen(),
                VaultStage.unlocked => const LoftShellScreen(),
                VaultStage.unconfigured ||
                VaultStage.unauthenticated ||
                VaultStage.needsKeySetup =>
                  const AuthScreen(),
              },
      ),
    );
  }
}
