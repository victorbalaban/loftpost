import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:ui_web' as ui_web;

import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

Widget buildTurnstileWidget({
  required String siteKey,
  required ValueChanged<String?> onTokenChanged,
  required bool isDark,
  required int resetNonce,
}) {
  return _WebTurnstileWidget(
    siteKey: siteKey,
    onTokenChanged: onTokenChanged,
    isDark: isDark,
    resetNonce: resetNonce,
  );
}

class _WebTurnstileWidget extends StatefulWidget {
  const _WebTurnstileWidget({
    required this.siteKey,
    required this.onTokenChanged,
    required this.isDark,
    required this.resetNonce,
  });

  final String siteKey;
  final ValueChanged<String?> onTokenChanged;
  final bool isDark;
  final int resetNonce;

  @override
  State<_WebTurnstileWidget> createState() => _WebTurnstileWidgetState();
}

class _WebTurnstileWidgetState extends State<_WebTurnstileWidget> {
  static int _nextId = 0;

  late final String _viewType;
  late final web.HTMLDivElement _container;
  Timer? _pollTimer;
  String? _widgetId;
  bool _disposed = false;

  @override
  void initState() {
    super.initState();
    _viewType = 'loftpost-turnstile-${_nextId++}';
    _container = (web.document.createElement('div') as web.HTMLDivElement)
      ..style.width = '100%'
      ..style.display = 'flex'
      ..style.justifyContent = 'center';

    ui_web.platformViewRegistry.registerViewFactory(
      _viewType,
      (int viewId) => _container,
    );

    _scheduleRender();
  }

  @override
  void didUpdateWidget(covariant _WebTurnstileWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.resetNonce != widget.resetNonce) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_disposed) {
          _resetWidget();
        }
      });
    }
  }

  void _scheduleRender() {
    if (_tryRender()) return;
    var attempts = 0;
    _pollTimer = Timer.periodic(const Duration(milliseconds: 150), (timer) {
      attempts++;
      if (_disposed || _tryRender() || attempts >= 40) {
        timer.cancel();
      }
    });
  }

  bool _tryRender() {
    if (_disposed) return false;
    if (!globalContext.hasProperty('turnstile'.toJS).toDart) return false;
    final turnstile = globalContext.getProperty<JSObject?>('turnstile'.toJS);
    if (turnstile == null) return false;

    final options = JSObject()
      ..['sitekey'] = widget.siteKey.toJS
      ..['theme'] = (widget.isDark ? 'dark' : 'light').toJS
      ..['callback'] = ((JSString token) {
        if (!_disposed) widget.onTokenChanged(token.toDart);
      }).toJS
      ..['expired-callback'] = (() {
        if (!_disposed) widget.onTokenChanged(null);
      }).toJS
      ..['error-callback'] = (() {
        if (!_disposed) widget.onTokenChanged(null);
      }).toJS;

    final idAny = turnstile.callMethod<JSAny?>('render'.toJS, _container, options);
    if (idAny != null && idAny.isA<JSString>()) {
      _widgetId = (idAny as JSString).toDart;
    }
    return true;
  }

  void _resetWidget() {
    widget.onTokenChanged(null);
    if (!globalContext.hasProperty('turnstile'.toJS).toDart) return;
    final turnstile = globalContext.getProperty<JSObject?>('turnstile'.toJS);
    if (turnstile == null) return;
    if (_widgetId != null) {
      turnstile.callMethod<JSAny?>('reset'.toJS, _widgetId!.toJS);
    } else {
      turnstile.callMethod<JSAny?>('reset'.toJS);
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _pollTimer?.cancel();
    if (_widgetId != null &&
        globalContext.hasProperty('turnstile'.toJS).toDart) {
      final turnstile = globalContext.getProperty<JSObject?>('turnstile'.toJS);
      turnstile?.callMethod<JSAny?>('remove'.toJS, _widgetId!.toJS);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 70,
      child: HtmlElementView(viewType: _viewType),
    );
  }
}
