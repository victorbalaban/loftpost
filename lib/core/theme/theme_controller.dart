import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'theme_storage_stub.dart'
    if (dart.library.js_interop) 'theme_storage_web.dart';

/// Holds the active [ThemeMode] preference for the application.
class ThemeModeNotifier extends Notifier<ThemeMode> {
  @override
  ThemeMode build() {
    final saved = loadStoredThemeModeName();
    return switch (saved) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      'system' => ThemeMode.system,
      _ => ThemeMode.light,
    };
  }

  void setThemeMode(ThemeMode mode) {
    if (state == mode) return;
    state = mode;
    saveStoredThemeModeName(mode.name);
  }
}

final themeModeProvider = NotifierProvider<ThemeModeNotifier, ThemeMode>(
  ThemeModeNotifier.new,
);
