import 'web_badge_client_stub.dart'
    if (dart.library.js_interop) 'web_badge_client_web.dart';

abstract class WebBadgeClient {
  void setUnreadCount(int count);

  void clearDeliveredNotifications();

  void initializeListeners({
    required void Function(String route) onNavigateRoute,
  });

  void dispose();
}

WebBadgeClient createWebBadgeClient() => createPlatformWebBadgeClient();
