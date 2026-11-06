import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ivoire_quiz/features/quiz/widgets/question_image.dart';
import 'package:ivoire_quiz/features/quiz/widgets/shrinkable_height.dart';

/// Taille du cadre du logo (premier Container de l'image).
Size _logoSquare(WidgetTester tester) => tester.getSize(
      find
          .descendant(
            of: find.byType(QuestionImage),
            matching: find.byType(Container),
          )
          .first,
    );

Widget _app(Widget child) => MaterialApp(home: Scaffold(body: child));

const QuestionImage _failedLogo = QuestionImage(
  url: null,
  status: QuestionImageStatus.failed,
  isLogo: true,
);

void main() {
  testWidgets('sans contrainte de hauteur, le logo garde sa taille normale',
      (tester) async {
    await tester.pumpWidget(_app(const Column(children: [_failedLogo])));

    expect(_logoSquare(tester), const Size(160, 160));
  });

  testWidgets('avec peu de hauteur, le logo se réduit sans déborder',
      (tester) async {
    await tester.pumpWidget(
      _app(const Align(
        alignment: Alignment.topCenter,
        child: SizedBox(height: 120, child: _failedLogo),
      )),
    );

    expect(_logoSquare(tester), const Size(120, 120));
    expect(tester.takeException(), isNull);
    expect(find.text('Image indisponible'), findsOneWidget);
  });

  testWidgets(
      'dans une colonne mesurée, l’image prend la place restante '
      'et les éléments du bas restent visibles', (tester) async {
    Future<void> pumpScreen(double height) => tester.pumpWidget(
          _app(Align(
            alignment: Alignment.topCenter,
            child: SizedBox(
              width: 360,
              child: SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: height),
                  child: IntrinsicHeight(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Flexible(
                          child: ShrinkableHeight(
                            minHeight: QuestionImage.minHeight(isLogo: true),
                            child: _failedLogo,
                          ),
                        ),
                        const SizedBox(key: Key('reponses'), height: 300),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          )),
        );

    // Écran haut : taille normale, sans espace vide autour du logo.
    await pumpScreen(700);
    expect(_logoSquare(tester).height, 160);
    expect(tester.getTopLeft(find.byKey(const Key('reponses'))).dy, 160);

    // Écran moyen : le logo se réduit pour que les réponses tiennent.
    await pumpScreen(430);
    expect(_logoSquare(tester).height, 130); // 430 - 300
    expect(tester.getBottomLeft(find.byKey(const Key('reponses'))).dy,
        lessThanOrEqualTo(430));

    // Écran trop petit : taille minimale, puis la page défile.
    await pumpScreen(300);
    expect(_logoSquare(tester).height, 100);
    expect(tester.takeException(), isNull);
  });
}
