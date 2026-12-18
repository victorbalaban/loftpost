import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

import 'pwa_install_client.dart';

PwaInstallClient createPlatformPwaInstallClient() => _BrowserPwaInstallClient();

class _BrowserPwaInstallClient implements PwaInstallClient {
  static const String _installPromptProp = '__loftpostInstallPrompt';
  static const String _promptEventName = 'loftpost-install-prompt';
  static const String _installedEventName = 'loftpost-app-installed';

  JSFunction? _promptHandler;
  JSFunction? _installedHandler;
  bool _appInstalled = false;

  bool get _isStandalone {
    final mediaStandalone =
        web.window.matchMedia('(display-mode: standalone)').matches ||
            web.window.matchMedia('(display-mode: minimal-ui)').matches ||
            web.window.matchMedia('(display-mode: fullscreen)').matches;
    final navStandalone =
        web.window.navigator.getProperty<JSBoolean?>('standalone'.toJS)?.toDart ??
            false;
    return mediaStandalone || navStandalone;
  }

  bool get _isAndroid {
    final ua = web.window.navigator.userAgent.toLowerCase();
    return ua.contains('android');
  }

  @override
  bool get isAndroidNonStandalone =>
      _isAndroid && !_isStandalone && !_appInstalled;

  @override
  bool get canPromptInstall {
    final win = web.window as JSObject;
    return win.getProperty<JSAny?>(_installPromptProp.toJS) != null;
  }

  @override
  void initialize({required void Function() onStateChanged}) {
    if (_promptHandler != null) return;
    _promptHandler = ((web.Event _) {
      onStateChanged();
    }).toJS;
    _installedHandler = ((web.Event _) {
      _appInstalled = true;
      onStateChanged();
    }).toJS;
    web.window.addEventListener(_promptEventName, _promptHandler);
    web.window.addEventListener(_installedEventName, _installedHandler);
  }

  @override
  Future<bool> promptInstall() async {
    final win = web.window as JSObject;
    final promptEvent = win.getProperty<JSObject?>(_installPromptProp.toJS);
    if (promptEvent == null) return false;

    win[_installPromptProp] = null;
    try {
      await promptEvent.callMethod<JSPromise<JSAny?>>('prompt'.toJS).toDart;
      final userChoice =
          await promptEvent.getProperty<JSPromise<JSObject>>('userChoice'.toJS).toDart;
      final outcome =
          userChoice.getProperty<JSString?>('outcome'.toJS)?.toDart;
      final accepted = outcome == 'accepted';
      if (accepted) {
        _appInstalled = true;
      }
      return accepted;
    } catch (_) {
      return false;
    }
  }

  @override
  void dispose() {
    if (_promptHandler != null) {
      web.window.removeEventListener(_promptEventName, _promptHandler);
      _promptHandler = null;
    }
    if (_installedHandler != null) {
      web.window.removeEventListener(_installedEventName, _installedHandler);
      _installedHandler = null;
    }
  }
}
