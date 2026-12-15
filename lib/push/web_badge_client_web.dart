import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

import 'web_badge_client.dart';

WebBadgeClient createPlatformWebBadgeClient() => BrowserWebBadgeClient();

class BrowserWebBadgeClient implements WebBadgeClient {
  JSFunction? _focusHandler;
  JSFunction? _visibilityHandler;
  JSFunction? _swMessageHandler;
  bool _initialized = false;

  @override
  void setUnreadCount(int count) {
    final safeCount = count < 0 ? 0 : count;
    web.document.title = safeCount > 0 ? '($safeCount) Loftpost' : 'Loftpost';

    final nav = web.window.navigator as JSObject;
    if (safeCount > 0) {
      if (nav.hasProperty('setAppBadge'.toJS).toDart) {
        try {
          nav.callMethod<JSPromise<JSAny?>>('setAppBadge'.toJS, safeCount.toJS);
        } catch (_) {
          // Ignore if browser restricts Badging API in this context.
        }
      }
    } else {
      if (nav.hasProperty('clearAppBadge'.toJS).toDart) {
        try {
          nav.callMethod<JSPromise<JSAny?>>('clearAppBadge'.toJS);
        } catch (_) {
          // Ignore if browser restricts Badging API in this context.
        }
      }
    }
  }

  @override
  void clearDeliveredNotifications() {
    final nav = web.window.navigator;
    if (!nav.hasProperty('serviceWorker'.toJS).toDart) return;
    nav.serviceWorker.ready.toDart.then((registration) {
      final regObj = registration as JSObject;
      if (!regObj.hasProperty('getNotifications'.toJS).toDart) return;
      regObj
          .callMethod<JSPromise<JSArray<JSObject>>>('getNotifications'.toJS)
          .toDart
          .then((notifications) {
        for (final notif in notifications.toDart) {
          try {
            notif.callMethod<JSAny?>('close'.toJS);
          } catch (_) {
            // Non-fatal.
          }
        }
      });
    }).catchError((_) {});
  }

  @override
  void initializeListeners({
    required void Function(String route) onNavigateRoute,
  }) {
    if (_initialized) return;
    _initialized = true;

    clearDeliveredNotifications();

    _focusHandler = ((web.Event _) {
      clearDeliveredNotifications();
    }).toJS;
    web.window.addEventListener('focus', _focusHandler);

    _visibilityHandler = ((web.Event _) {
      if (web.document.visibilityState == 'visible') {
        clearDeliveredNotifications();
      }
    }).toJS;
    web.document.addEventListener('visibilitychange', _visibilityHandler);

    final nav = web.window.navigator;
    if (nav.hasProperty('serviceWorker'.toJS).toDart) {
      _swMessageHandler = ((web.MessageEvent event) {
        final data = event.data;
        if (data == null || !data.isA<JSObject>()) return;
        final obj = data as JSObject;
        final type = obj.getProperty<JSString?>('type'.toJS)?.toDart;
        if (type == 'LOFTPOST_NAVIGATE') {
          final route = obj.getProperty<JSString?>('route'.toJS)?.toDart;
          if (route != null && route.isNotEmpty) {
            onNavigateRoute(route);
          }
        }
      }).toJS;
      nav.serviceWorker.addEventListener('message', _swMessageHandler);
    }
  }

  @override
  void dispose() {
    if (!_initialized) return;
    _initialized = false;
    if (_focusHandler != null) {
      web.window.removeEventListener('focus', _focusHandler);
      _focusHandler = null;
    }
    if (_visibilityHandler != null) {
      web.document.removeEventListener('visibilitychange', _visibilityHandler);
      _visibilityHandler = null;
    }
    if (_swMessageHandler != null) {
      final nav = web.window.navigator;
      if (nav.hasProperty('serviceWorker'.toJS).toDart) {
        nav.serviceWorker.removeEventListener('message', _swMessageHandler);
      }
      _swMessageHandler = null;
    }
  }
}
