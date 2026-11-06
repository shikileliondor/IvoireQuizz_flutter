import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ivoire_quiz/features/quiz/utils/logo_mode.dart';
import 'package:ivoire_quiz/features/quiz/widgets/logo_legal_notice.dart';
import 'package:ivoire_quiz/features/quiz/widgets/question_image.dart';

void main() {
  testWidgets('affiche la mention légale Logos et son lien', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: LogoLegalNotice())),
    );

    expect(find.text(logoLegalNotice), findsOneWidget);
    expect(find.text('En savoir plus'), findsOneWidget);
  });

  testWidgets('affiche un fallback lorsqu’une image est absente',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: QuestionImage(
            url: null,
            status: QuestionImageStatus.failed,
            isLogo: true,
          ),
        ),
      ),
    );

    expect(find.text('Image indisponible'), findsOneWidget);
    expect(find.byIcon(Icons.image_not_supported_outlined), findsOneWidget);
  });

  testWidgets('affiche le chargement et permet une nouvelle tentative',
      (tester) async {
    var retries = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: QuestionImage(
            url: 'https://example.ci/logo.png',
            status: QuestionImageStatus.failed,
            isLogo: true,
            onRetry: () => retries++,
          ),
        ),
      ),
    );

    await tester.tap(find.text('Réessayer'));
    expect(retries, 1);
  });
}
