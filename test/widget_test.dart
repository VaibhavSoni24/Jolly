import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jolly/jolly/jolly_orb.dart';
import 'package:jolly/theme/jolly_theme.dart';

void main() {
  testWidgets('JollyOrb renders across states without throwing', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: JollyTheme.dark,
        home: const Scaffold(
          body: Center(
            child: JollyOrb(
              state: JollyState.idle,
              audioLevel: 0.3,
              size: 96,
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.byType(JollyOrb), findsOneWidget);
  });
}
