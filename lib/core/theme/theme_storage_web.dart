import 'package:web/web.dart' as web;

const String _kThemeStorageKey = 'loftpost_theme_mode';

String? loadStoredThemeModeName() {
  try {
    return web.window.localStorage.getItem(_kThemeStorageKey);
  } catch (_) {
    return null;
  }
}

void saveStoredThemeModeName(String name) {
  try {
    web.window.localStorage.setItem(_kThemeStorageKey, name);
  } catch (_) {
    // Ignore storage quota / privacy mode errors.
  }
}
