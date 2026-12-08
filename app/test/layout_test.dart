// Seuils de mise en page large : rail latéral dès 1000 px, deux colonnes dès
// 1040 px, sans débordement juste au-dessus du seuil.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hemora_app/core/ui.dart';

void main() {
  testWidgets('juste sous le seuil : une colonne, mais le rail est affiché', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1039, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    bool? twoPane;
    bool? rail;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (BuildContext context) {
            twoPane = isTwoPane(context);
            rail = usesRailLayout(context);
            return const SizedBox.shrink();
          },
        ),
      ),
    );

    expect(rail, isTrue);
    expect(twoPane, isFalse);
  });

  testWidgets('à 1040 px, le rail et les deux colonnes tiennent', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1040, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    double? mainWidth;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (BuildContext context) {
            expect(isTwoPane(context), isTrue);
            return Scaffold(
              body: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  const SizedBox(width: 76),
                  const VerticalDivider(width: 1, thickness: 1),
                  Expanded(
                    child: TwoPaneLayout(
                      side: const SizedBox.expand(),
                      main: LayoutBuilder(
                        builder: (
                          BuildContext context,
                          BoxConstraints constraints,
                        ) {
                          mainWidth = constraints.maxWidth;
                          return const SizedBox.expand();
                        },
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    expect(mainWidth, isNotNull);
    expect(mainWidth! >= twoPaneMinMainWidth, isTrue);
  });
}
