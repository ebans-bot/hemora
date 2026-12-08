// Génère des captures d'écran réelles des écrans d'entrée, pour la
// documentation et la revue de conception.
//
// Les captures ne sont produites que sur demande, afin que `flutter test`
// reste vert sur n'importe quelle machine (le rendu des polices peut varier
// légèrement d'une plateforme à l'autre) :
//
//   $env:HEMORA_CAPTURES='1'
//   flutter test --update-goldens test\captures_test.dart
//
// Les images sont écrites dans `docs/captures/`.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hemora_app/app_role.dart';
import 'package:hemora_app/core/storage.dart';
import 'package:hemora_app/core/theme.dart';
import 'package:hemora_app/screens/login_screen.dart';
import 'package:hemora_app/screens/onboarding_screen.dart';
import 'package:hemora_app/state/session.dart';

/// Téléphone courant, capturé en 780 × 1688 px (390 × 844 logiques, ×2).
const Size _logicalSize = Size(390, 844);
const double _pixelRatio = 2;

final GlobalKey _root = GlobalKey();

bool get _enabled => Platform.environment['HEMORA_CAPTURES'] == '1';

/// Racine du SDK Flutter, déduite du binaire Dart en cours d'exécution.
String _flutterRoot() {
  final String? fromEnv = Platform.environment['FLUTTER_ROOT'];
  if (fromEnv != null && fromEnv.isNotEmpty) return fromEnv;
  Directory directory = File(Platform.resolvedExecutable).parent;
  for (int i = 0; i < 5; i++) {
    directory = directory.parent;
  }
  return directory.path;
}

Future<void> _loadFonts() async {
  final String fonts = '${_flutterRoot()}/bin/cache/artifacts/material_fonts';

  final FontLoader roboto = FontLoader('Roboto');
  for (final String file in <String>[
    'roboto-regular.ttf',
    'roboto-medium.ttf',
    'roboto-bold.ttf',
    'roboto-black.ttf',
  ]) {
    roboto.addFont(
      Future<ByteData>.value(
        ByteData.sublistView(File('$fonts/$file').readAsBytesSync()),
      ),
    );
  }
  await roboto.load();

  final FontLoader icons = FontLoader('MaterialIcons');
  icons.addFont(
    Future<ByteData>.value(
      ByteData.sublistView(
        File('$fonts/materialicons-regular.otf').readAsBytesSync(),
      ),
    ),
  );
  await icons.load();
}

void _configureView(WidgetTester tester) {
  tester.view.devicePixelRatio = _pixelRatio;
  tester.view.physicalSize = Size(
    _logicalSize.width * _pixelRatio,
    _logicalSize.height * _pixelRatio,
  );
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

/// Laisse les photographies se décoder avant la capture.
Future<void> _settleImages(WidgetTester tester) async {
  await tester.pumpAndSettle();
  await tester.runAsync(() async {
    for (final Element element
        in find.byType(Image, skipOffstage: false).evaluate()) {
      final Image image = element.widget as Image;
      await precacheImage(image.image, element);
    }
  });
  await tester.pumpAndSettle();
}

Future<void> _capture(WidgetTester tester, String name) async {
  await expectLater(
    find.byKey(_root),
    matchesGoldenFile('../../docs/captures/$name.png'),
  );
}

Future<void> _pumpApp(WidgetTester tester, Widget home) async {
  _configureView(tester);
  await tester.pumpWidget(
    RepaintBoundary(
      key: _root,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildHemoraTheme(),
        home: home,
      ),
    ),
  );
  await _settleImages(tester);
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await _loadFonts();
  });

  group(
    'captures',
    () {
      testWidgets('captures du parcours de présentation', (
        WidgetTester tester,
      ) async {
        await _pumpApp(tester, OnboardingScreen(onFinished: () {}));

        await _capture(tester, '01-presentation-don');

        final List<String> names = <String>[
          '02-presentation-hopital',
          '03-presentation-analyses',
          '04-presentation-famille',
        ];
        for (final String name in names) {
          await tester.tap(find.text('Continuer'));
          await tester.pumpAndSettle();
          await _settleImages(tester);
          await _capture(tester, name);
        }
      });

      testWidgets('capture de la connexion', (WidgetTester tester) async {
        final SessionController session = SessionController(AppStorage(), role: AppRole.client);
        addTearDown(session.dispose);
        await _pumpApp(
          tester,
          LoginScreen(session: session, role: AppRole.client, onReplayIntro: () {}),
        );
        await _capture(tester, '05-connexion');

        await tester.tap(find.text('Première inscription'));
        await tester.pumpAndSettle();
        await tester.drag(
          find.byType(SingleChildScrollView).first,
          const Offset(0, -220),
        );
        await tester.pumpAndSettle();
        await _capture(tester, '06-connexion-inscription');
      });

      testWidgets('captures des feuilles de réglages', (
        WidgetTester tester,
      ) async {
        final SessionController session = SessionController(AppStorage(), role: AppRole.client);
        addTearDown(session.dispose);
        await _pumpApp(
          tester,
          LoginScreen(session: session, role: AppRole.client, onReplayIntro: () {}),
        );

        await tester.tap(find.byTooltip('Réglages'));
        await tester.pumpAndSettle();
        await _capture(tester, '07-reglages');

        await tester.tap(find.text('Mode présentation'));
        await tester.pumpAndSettle();
        await _capture(tester, '08-mode-presentation');
      });
    },
    skip: _enabled
        ? false
        : 'Définir HEMORA_CAPTURES=1 pour générer les captures.',
  );
}
