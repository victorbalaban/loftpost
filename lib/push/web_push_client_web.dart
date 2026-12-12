import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'web_push_client.dart';

WebPushClient createPlatformWebPushClient() => BrowserWebPushClient();

class BrowserWebPushClient implements WebPushClient {
  bool get _hasApis {
    if (!web.window.isSecureContext) return false;
    final hasSw =
        web.window.navigator.hasProperty('serviceWorker'.toJS).toDart;
    final hasPushManager =
        globalContext.hasProperty('PushManager'.toJS).toDart;
    final hasNotification =
        globalContext.hasProperty('Notification'.toJS).toDart;
    return hasSw && hasPushManager && hasNotification;
  }

  bool _isStandalone() {
    final mediaStandalone =
        web.window.matchMedia('(display-mode: standalone)').matches;
    final navStandalone =
        web.window.navigator.getProperty<JSBoolean?>('standalone'.toJS)?.toDart ??
            false;
    return mediaStandalone || navStandalone;
  }

  bool _isIosDevice() {
    final ua = web.window.navigator.userAgent.toLowerCase();
    final isClassicIos =
        ua.contains('iphone') || ua.contains('ipad') || ua.contains('ipod');
    final platform = web.window.navigator.platform.toLowerCase();
    final maxTouchPoints = web.window.navigator.maxTouchPoints;
    final isIpadOsDesktopUa =
        platform.contains('mac') && maxTouchPoints > 1;
    return isClassicIos || isIpadOsDesktopUa;
  }

  PushPermissionState _currentPermission() {
    if (!_hasApis) return PushPermissionState.unsupported;
    final notifCtor = globalContext.getProperty<JSObject>('Notification'.toJS);
    final perm =
        notifCtor.getProperty<JSString?>('permission'.toJS)?.toDart ?? 'default';
    return switch (perm) {
      'granted' => PushPermissionState.granted,
      'denied' => PushPermissionState.denied,
      _ => PushPermissionState.promptNeeded,
    };
  }

  @override
  Future<PushEnvStatus> inspectEnvironment() async {
    final standalone = _isStandalone();
    final iosNonStandalone = _isIosDevice() && !standalone;
    return PushEnvStatus(
      isPushSupported: _hasApis,
      isIosSafariNonStandalone: iosNonStandalone,
      isStandalone: standalone,
      permission: _currentPermission(),
    );
  }

  @override
  Future<BrowserPushSubscription> subscribe(
    String vapidPublicKeyBase64Url,
  ) async {
    if (!_hasApis) {
      throw UnsupportedError(
        'Web Push is unavailable here. On iOS, add Loftpost to your Home Screen first.',
      );
    }

    final notifCtor = globalContext.getProperty<JSObject>('Notification'.toJS);
    final permPromise =
        notifCtor.callMethod<JSPromise<JSString>>('requestPermission'.toJS);
    final permissionResult = (await permPromise.toDart).toDart;
    if (permissionResult != 'granted') {
      throw StateError('Notification permission was $permissionResult.');
    }

    final swContainer = web.window.navigator.serviceWorker;
    final registration = await swContainer.ready.toDart;
    final pushManager =
        (registration as JSObject).getProperty<JSObject>('pushManager'.toJS);

    var subAny =
        await pushManager.callMethod<JSPromise<JSAny?>>('getSubscription'.toJS).toDart;

    if (subAny == null) {
      final appServerKey = _base64UrlDecode(vapidPublicKeyBase64Url);
      final subscribeOpts = JSObject()
        ..['userVisibleOnly'] = true.toJS
        ..['applicationServerKey'] = appServerKey.toJS;
      subAny = await pushManager
          .callMethod<JSPromise<JSAny?>>('subscribe'.toJS, subscribeOpts)
          .toDart;
    }

    if (subAny == null) {
      throw StateError('Browser did not return a PushSubscription.');
    }

    final sub = subAny as JSObject;
    final subJson = sub.callMethod<JSObject>('toJSON'.toJS);
    final endpoint = subJson.getProperty<JSString?>('endpoint'.toJS)?.toDart;
    final keys = subJson.getProperty<JSObject?>('keys'.toJS);
    final p256dh = keys?.getProperty<JSString?>('p256dh'.toJS)?.toDart;
    final auth = keys?.getProperty<JSString?>('auth'.toJS)?.toDart;

    if (endpoint == null || p256dh == null || auth == null) {
      throw StateError('PushSubscription JSON is missing endpoint or keys.');
    }

    return BrowserPushSubscription(
      endpoint: endpoint,
      p256dh: p256dh,
      authSecret: auth,
    );
  }

  @override
  Future<String?> unsubscribeAndGetEndpoint() async {
    if (!_hasApis) return null;
    final swContainer = web.window.navigator.serviceWorker;
    final registration = await swContainer.ready.toDart;
    final pushManager =
        (registration as JSObject).getProperty<JSObject>('pushManager'.toJS);
    final subAny = await pushManager
        .callMethod<JSPromise<JSAny?>>('getSubscription'.toJS)
        .toDart;
    if (subAny == null) return null;

    final sub = subAny as JSObject;
    final endpoint = sub.getProperty<JSString?>('endpoint'.toJS)?.toDart;
    await sub.callMethod<JSPromise<JSBoolean>>('unsubscribe'.toJS).toDart;
    return endpoint;
  }

  static Uint8List _base64UrlDecode(String input) {
    final normalized = base64Url.normalize(input.trim());
    return Uint8List.fromList(base64Decode(normalized));
  }
}
