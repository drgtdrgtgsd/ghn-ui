import 'package:flutter_test/flutter_test.dart';
import 'package:ghn_ui_example/main.dart';

void main() {
  testWidgets('GHN UI example app renders root title', (tester) async {
    await tester.pumpWidget(
      const GhnUiShowcaseApp(initialShowOnboarding: false),
    );
    await tester.pump();
    expect(find.text('GHN UI'), findsWidgets);
  });
}
