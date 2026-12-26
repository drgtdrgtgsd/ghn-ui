import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghn_ui/ghn_ui.dart';

void main() {
  testWidgets('GHN UI core widgets mount cleanly', (tester) async {
    bool toggleValue = false;
    double sliderValue = 0.5;

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: Scaffold(
          body: Column(
            children: [
              const MochiBlurText(
                'GHN UI',
                style: TextStyle(color: Colors.white, fontSize: 16),
              ),
              KyantLiquidToggle(
                value: toggleValue,
                onChanged: (v) => toggleValue = v,
              ),
              KyantLiquidSlider(
                value: sliderValue,
                onChanged: (v) => sliderValue = v,
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('GHN UI'), findsOneWidget);
  });
}
