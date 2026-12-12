import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:loftpost/main.dart';

void main() {
  testWidgets('LoftpostApp renders human-friendly AuthScreen with Demo Mode CTA', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const ProviderScope(child: LoftpostApp()));
    expect(find.text('Loftpost'), findsOneWidget);
    expect(find.text('Try Demo Mode'), findsOneWidget);
    expect(
      find.textContaining('Private messages that travel at pigeon speed'),
      findsOneWidget,
    );
  });
}
