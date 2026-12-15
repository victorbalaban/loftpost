import 'web_badge_client.dart';

WebBadgeClient createPlatformWebBadgeClient() => _StubWebBadgeClient();

class _StubWebBadgeClient implements WebBadgeClient {
  @override
  void setUnreadCount(int count) {}

  @override
  void clearDeliveredNotifications() {}

  @override
  void initializeListeners({
    required void Function(String route) onNavigateRoute,
  }) {}

  @override
  void dispose() {}
}
