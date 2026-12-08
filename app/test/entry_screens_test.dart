// Vérifications de mise en page des écrans d'entrée : ils doivent rester
// lisibles et sans débordement sur les tailles de téléphone courantes.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hemora_app/app_role.dart';
import 'package:hemora_app/core/storage.dart';
import 'package:hemora_app/core/theme.dart';
import 'package:hemora_app/screens/login_screen.dart';
import 'package:hemora_app/screens/onboarding_screen.dart';
import 'package:hemora_app/state/session.dart';

void _setSize(WidgetTester tester, Size size) {
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> _pumpLogin(WidgetTester tester, Size size) async {
  _setSize(tester, size);
  final SessionController session = SessionController(AppStorage(), role: AppRole.client);
  addTearDown(session.dispose);
  await tester.pumpWidget(
    MaterialApp(
      theme: buildHemoraTheme(),
      home: LoginScreen(session: session, role: AppRole.client),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('la présentation se parcourt sans débordement', (
    WidgetTester tester,
  ) async {
    _setSize(tester, const Size(360, 640));
    int finished = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildHemoraTheme(),
        home: OnboardingScreen(onFinished: () => finished += 1),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Chaque poche peut sauver une vie.'), findsOneWidget);
    expect(find.text('Continuer'), findsOneWidget);

    for (int i = 0; i < 3; i++) {
      await tester.tap(find.text('Continuer'));
      await tester.pumpAndSettle();
    }
    expect(find.text('La santé de la mère et de l’enfant.'), findsOneWidget);
    expect(find.text('Commencer'), findsOneWidget);

    await tester.tap(find.text('Commencer'));
    await tester.pumpAndSettle();
    expect(finished, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('la présentation peut être passée', (WidgetTester tester) async {
    _setSize(tester, const Size(412, 915));
    int finished = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildHemoraTheme(),
        home: OnboardingScreen(onFinished: () => finished += 1),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Passer'));
    await tester.pumpAndSettle();
    expect(finished, 1);
  });

  for (final Size size in <Size>[
    const Size(320, 568),
    const Size(360, 640),
    const Size(412, 915),
  ]) {
    testWidgets(
      'la connexion tient sur ${size.width.toInt()}×${size.height.toInt()}',
      (WidgetTester tester) async {
        await _pumpLogin(tester, size);
        expect(find.text('Connexion'), findsOneWidget);
        expect(find.text('Recevoir mon code'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('la première inscription révèle le profil donneur', (
    WidgetTester tester,
  ) async {
    await _pumpLogin(tester, const Size(360, 640));
    final Finder tile = find.text('Première inscription');
    await tester.ensureVisible(tile);
    await tester.pumpAndSettle();
    await tester.tap(tile);
    await tester.pumpAndSettle();
    expect(find.text('Groupe sanguin'), findsOneWidget);
    expect(find.text('Ville de résidence'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('aucune donnée de test n’apparaît dans le parcours', (
    WidgetTester tester,
  ) async {
    await _pumpLogin(tester, const Size(412, 915));

    // Numéros, noms et libellés de démonstration : rien ne doit être visible.
    expect(find.textContaining('690000'), findsNothing);
    expect(find.textContaining('démonstration'), findsNothing);
    expect(find.text('Mode présentation'), findsNothing);
    expect(find.text('Dr Marthe Ewane'), findsNothing);
    expect(find.text('Aïcha Ngo Bassong'), findsNothing);
  });

  testWidgets('les réglages sont discrets et ne montrent aucune donnée de test', (
    WidgetTester tester,
  ) async {
    await _pumpLogin(tester, const Size(412, 915));

    await tester.tap(find.byTooltip('Réglages'));
    await tester.pumpAndSettle();
    expect(find.text('Réglages'), findsOneWidget);
    expect(find.text('Enregistrer'), findsOneWidget);
    // L'application ne contient plus aucun compte ni mode de démonstration.
    expect(find.text('COMPTES DE DÉMONSTRATION'), findsNothing);
    expect(find.text('Mode présentation'), findsNothing);
    expect(find.text('Dr Marthe Ewane'), findsNothing);

    final Finder cancel = find.text('Annuler');
    await tester.ensureVisible(cancel);
    await tester.pumpAndSettle();
    await tester.tap(cancel);
    await tester.pumpAndSettle();
    expect(find.text('Dr Marthe Ewane'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
