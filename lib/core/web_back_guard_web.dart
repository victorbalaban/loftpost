import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter/foundation.dart' show VoidCallback;
import 'package:web/web.dart' as web;

const String _kGuardKey = 'loftpostBackGuard';
bool _initialized = false;

bool _shouldGuardBackNavigation() {
  final mediaStandalone =
      web.window.matchMedia('(display-mode: standalone)').matches;
  final navStandalone =
      web.window.navigator.getProperty<JSBoolean?>('standalone'.toJS)?.toDart ??
          false;
  final isCoarsePointer =
      web.window.matchMedia('(pointer: coarse)').matches;
  return mediaStandalone || navStandalone || isCoarsePointer;
}

bool _hasGuardState() {
  final state = web.window.history.state;
  if (state == null || !state.isA<JSObject>()) return false;
  final obj = state as JSObject;
  return obj.getProperty<JSBoolean?>(_kGuardKey.toJS)?.toDart ?? false;
}

void _ensureGuardState() {
  if (_hasGuardState()) return;
  final guard = JSObject()..setProperty(_kGuardKey.toJS, true.toJS);
  web.window.history.pushState(guard, '', web.window.location.href);
}

/// Prevents mobile browsers and standalone PWAs from exiting or navigating
/// to a blank screen on back gestures/buttons when `window.history` has no
/// prior entry, and routes the gesture into Flutter's navigator via [onPopRoute].
void initWebBackGuard({required VoidCallback onPopRoute}) {
  if (_initialized || !_shouldGuardBackNavigation()) return;
  _initialized = true;

  _ensureGuardState();

  final refreshOnInteraction = ((web.Event _) {
    _ensureGuardState();
  }).toJS;
  web.window.addEventListener('pointerdown', refreshOnInteraction, true.toJS);
  web.window.addEventListener('keydown', refreshOnInteraction, true.toJS);

  web.window.addEventListener(
    'popstate',
    ((web.Event event) {
      event.stopImmediatePropagation();
      _ensureGuardState();
      onPopRoute();
    }).toJS,
    true.toJS,
  );
}
