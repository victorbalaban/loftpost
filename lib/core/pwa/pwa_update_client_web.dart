import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

import 'pwa_update_client.dart';

PwaUpdateClient createPlatformPwaUpdateClient() => _BrowserPwaUpdateClient();

class _BrowserPwaUpdateClient implements PwaUpdateClient {
  static const String _updateFlagProp = '__loftpostUpdateAvailable';
  static const String _updateEventName = 'loftpost-sw-update';

  JSFunction? _updateHandler;

  @override
  bool get isUpdateAvailable {
    final win = web.window as JSObject;
    return win.getProperty<JSBoolean?>(_updateFlagProp.toJS)?.toDart ?? false;
  }

  @override
  void initialize({required void Function() onUpdateAvailable}) {
    if (_updateHandler != null) return;
    _updateHandler = ((web.Event _) {
      onUpdateAvailable();
    }).toJS;
    web.window.addEventListener(_updateEventName, _updateHandler);
  }

  @override
  void reloadApp() {
    web.window.location.reload();
  }

  @override
  void dispose() {
    if (_updateHandler == null) return;
    web.window.removeEventListener(_updateEventName, _updateHandler);
    _updateHandler = null;
  }
}
