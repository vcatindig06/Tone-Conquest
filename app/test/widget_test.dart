// Phase 0 check: the app builds and the first screen shows its name and the
// build-state card.

import 'package:flutter_test/flutter_test.dart';

import 'package:tone_conquest/main.dart';

void main() {
  testWidgets('shows the app name and the build state card', (WidgetTester tester) async {
    await tester.pumpWidget(const ToneConquestApp());

    expect(find.text('Tone Conquest'), findsOneWidget);
    expect(find.text('Build state'), findsOneWidget);
    expect(find.text('Rig strip'), findsOneWidget);
  });
}
