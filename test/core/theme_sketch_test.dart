import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loftpost/core/theme/app_theme.dart';
import 'package:loftpost/core/theme/theme_controller.dart';
import 'package:loftpost/features/auth/auth_screen.dart';

double _relativeLuminance(Color c) {
  double channel(double v) =>
      v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * channel(c.r) +
      0.7152 * channel(c.g) +
      0.0722 * channel(c.b);
}

double _contrastRatio(Color a, Color b) {
  final l1 = _relativeLuminance(a);
  final l2 = _relativeLuminance(b);
  final lighter = math.max(l1, l2);
  final darker = math.min(l1, l2);
  return (lighter + 0.05) / (darker + 0.05);
}

void main() {
  group('Sketch Hand-Drawn Theme (Light & Dark)', () {
    for (final entry in {
      'light': AppTheme.light(),
      'dark': AppTheme.dark(),
    }.entries) {
      test('${entry.key} theme meets >= 4.5:1 WCAG AA contrast', () {
        final theme = entry.value;
        final scheme = theme.colorScheme;
        final semantic = theme.extension<LoftSemanticColors>()!;

        expect(
          _contrastRatio(semantic.inkPrimary, semantic.paperBg),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          _contrastRatio(semantic.inkSecondary, semantic.cardBg),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          _contrastRatio(semantic.inkTertiary, semantic.cardBg),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          _contrastRatio(scheme.onPrimary, scheme.primary),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          _contrastRatio(scheme.onSecondary, scheme.secondary),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          _contrastRatio(semantic.inkPrimary, semantic.bubbleOutgoing),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          _contrastRatio(semantic.inkPrimary, semantic.bubbleIncomingSealed),
          greaterThanOrEqualTo(4.5),
        );
      });
    }

    testWidgets('AuthScreen renders cleanly in light and dark modes on mobile',
        (tester) async {
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      for (final mode in [ThemeMode.light, ThemeMode.dark]) {
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: AppTheme.light(),
              darkTheme: AppTheme.dark(),
              themeMode: mode,
              home: const AuthScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Loftpost'), findsOneWidget);
        expect(find.text('Try Demo Mode'), findsOneWidget);
      }
    });

    test('themeModeProvider defaults to light and updates mode', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      expect(container.read(themeModeProvider), ThemeMode.light);

      container.read(themeModeProvider.notifier).setThemeMode(ThemeMode.dark);
      expect(container.read(themeModeProvider), ThemeMode.dark);

      container.read(themeModeProvider.notifier).setThemeMode(ThemeMode.system);
      expect(container.read(themeModeProvider), ThemeMode.system);

      container.read(themeModeProvider.notifier).setThemeMode(ThemeMode.light);
      expect(container.read(themeModeProvider), ThemeMode.light);
    });
  });
}
