import 'package:flutter_test/flutter_test.dart';
import 'package:loftpost/core/pwa/pwa_update_client.dart';
import 'package:loftpost/core/theme/app_theme.dart';
import 'package:loftpost/features/home/pwa_update_banner.dart';
import 'package:material_ui/material_ui.dart';

class _FakePwaUpdateClient implements PwaUpdateClient {
  _FakePwaUpdateClient({this.initiallyAvailable = false});

  final bool initiallyAvailable;
  void Function()? _onUpdateAvailable;
  int reloadCalls = 0;

  @override
  bool get isUpdateAvailable => initiallyAvailable;

  @override
  void initialize({required void Function() onUpdateAvailable}) {
    _onUpdateAvailable = onUpdateAvailable;
  }

  void triggerUpdate() => _onUpdateAvailable?.call();

  @override
  void reloadApp() {
    reloadCalls += 1;
  }

  @override
  void dispose() {}
}

Widget _wrap(Widget child) {
  return MaterialApp(
    theme: AppTheme.light(),
    home: Scaffold(body: child),
  );
}

void main() {
  testWidgets('hides banner until an update becomes available', (tester) async {
    final client = _FakePwaUpdateClient();
    await tester.pumpWidget(_wrap(PwaUpdateBanner(client: client)));

    expect(find.text('Update available — Tap to refresh'), findsNothing);

    client.triggerUpdate();
    await tester.pump();

    expect(find.text('Update available — Tap to refresh'), findsOneWidget);
  });

  testWidgets('shows banner immediately when update was already flagged and reloads on tap', (tester) async {
    final client = _FakePwaUpdateClient(initiallyAvailable: true);
    await tester.pumpWidget(_wrap(PwaUpdateBanner(client: client)));

    final bannerText = find.text('Update available — Tap to refresh');
    expect(bannerText, findsOneWidget);

    await tester.tap(bannerText);
    await tester.pump();

    expect(client.reloadCalls, 1);
  });

  testWidgets('dismiss button hides the banner', (tester) async {
    final client = _FakePwaUpdateClient(initiallyAvailable: true);
    await tester.pumpWidget(_wrap(PwaUpdateBanner(client: client)));

    expect(find.text('Update available — Tap to refresh'), findsOneWidget);

    await tester.tap(find.byTooltip('Dismiss'));
    await tester.pump();

    expect(find.text('Update available — Tap to refresh'), findsNothing);
  });
}
