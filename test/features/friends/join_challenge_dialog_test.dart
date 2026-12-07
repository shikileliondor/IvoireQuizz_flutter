import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ivoire_quiz/features/friends/widgets/join_challenge_dialog.dart';

void main() {
  Future<String?> openAndSubmit(WidgetTester tester, String typed) async {
    String? result = 'pas encore fermé';
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async =>
                result = await showJoinChallengeDialog(context),
            child: const Text('Code défi'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('Code défi'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), typed);
    await tester.tap(find.text('Jouer'));
    // Toute l'animation de fermeture : c'est là que l'écran rouge apparaissait.
    await tester.pumpAndSettle();
    return result;
  }

  testWidgets('renvoie le code en majuscules sans erreur à la fermeture',
      (tester) async {
    final code = await openAndSubmit(tester, 'ab12cd34');

    expect(code, 'AB12CD34');
    expect(tester.takeException(), isNull);
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('ignore un code vide', (tester) async {
    final code = await openAndSubmit(tester, '   ');

    expect(code, 'pas encore fermé');
    expect(find.byType(AlertDialog), findsOneWidget);
  });
}
