// Vérifie que la feuille de réglages (hôte / port) se referme sans casser
// l'arbre de widgets : le bouton de reprise de la présentation remplace l'écran
// de connexion, et l'enregistrement reconstruit le client.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:hemora_app/app_role.dart';
import 'package:hemora_app/main.dart';

Future<void> _openSettings(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Réglages'));
  await tester.pumpAndSettle();
  expect(find.text('Réglages'), findsWidgets);
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'hemora.intro_seen': true,
    });
  });

  testWidgets('Revoir la présentation depuis les réglages', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const HemoraApp(role: AppRole.client));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 400));

    await _openSettings(tester);
    await tester.tap(find.text('Revoir la présentation'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    // Le parcours de présentation est bien revenu.
    expect(find.text('Passer'), findsOneWidget);
  });

  testWidgets('Enregistrer les réglages serveur', (WidgetTester tester) async {
    await tester.pumpWidget(const HemoraApp(role: AppRole.client));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 400));

    await _openSettings(tester);
    await tester.enterText(find.widgetWithText(TextField, 'Hôte'), '10.0.0.5');
    await tester.pump();
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Connexion'), findsWidgets);
  });

  testWidgets('Annuler les réglages serveur', (WidgetTester tester) async {
    await tester.pumpWidget(const HemoraApp(role: AppRole.client));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 400));

    await _openSettings(tester);
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Connexion'), findsWidgets);
  });
}
