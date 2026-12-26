import 'package:flutter_test/flutter_test.dart';
import 'package:ghn_ui/main.dart';

void main() {
  testWidgets('GHN UI showcase app renders root title', (tester) async {
    await tester.pumpWidget(
      const GhnUiShowcaseApp(initialShowOnboarding: false),
    );
    await tester.pump();
    expect(find.text('GHN UI'), findsWidgets);
  });
}
