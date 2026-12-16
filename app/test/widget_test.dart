import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:tone_conquest/main.dart';

void main() {
  testWidgets('startup shows only guitar connection and account access',
      (WidgetTester tester) async {
    await tester.view.setPhysicalSize(const Size(1000, 900));
    await tester.view.setDevicePixelRatio(1);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const ToneConquestApp());
    await tester.pump();

    expect(find.text('Connect your guitar'), findsOneWidget);
    expect(find.text('Log in'), findsOneWidget);
    expect(find.text('Sign up'), findsOneWidget);
    expect(find.text('Build state'), findsNothing);
    expect(find.text('Rig strip'), findsNothing);
  });

  testWidgets('sign-up mode displays password confirmation',
      (WidgetTester tester) async {
    await tester.view.setPhysicalSize(const Size(1000, 900));
    await tester.view.setDevicePixelRatio(1);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const ToneConquestApp());
    await tester.tap(find.text('Sign up'));
    await tester.pump();

    expect(find.text('Create your account'), findsOneWidget);
    expect(find.text('Confirm password'), findsOneWidget);
  });

  testWidgets('wide app shell exposes four core destinations and 2x8 rig',
      (WidgetTester tester) async {
    await tester.view.setPhysicalSize(const Size(1400, 1000));
    await tester.view.setDevicePixelRatio(1);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(home: ToneConquestShell()),
    );
    await tester.pump();

    expect(find.text('Rig'), findsWidgets);
    expect(find.text('Community'), findsOneWidget);
    expect(find.text('Library'), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('Effect slots'), findsOneWidget);
    expect(find.text('Input'), findsOneWidget);
    expect(find.text('Output'), findsOneWidget);
  });
}
