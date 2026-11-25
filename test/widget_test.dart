// This is a basic Flutter widget test.
//
// To perform an interaction with a widget in your test, use the WidgetTester
// utility in the flutter_test package. For example, you can send tap and scroll
// gestures. You can also use WidgetTester to find child widgets in the widget
// tree, read text, and verify that the values of widget properties are correct.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:agape_flutter/main.dart';
import 'package:agape_flutter/registration_page.dart';

void main() {
  testWidgets('login no longer offers demonstration profiles', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const AgapeApp());
    expect(find.byType(AgapeApp), findsOneWidget);
    expect(find.text('Perfiles de demostración'), findsNothing);
    expect(find.text('Crear una cuenta'), findsOneWidget);
  });

  testWidgets('new public account role is Usuario', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(home: RegistrationPage(onRegistered: (_) {})),
    );
    expect(find.text('Usuario'), findsOneWidget);
    expect(find.text('Cliente'), findsNothing);
  });
}
