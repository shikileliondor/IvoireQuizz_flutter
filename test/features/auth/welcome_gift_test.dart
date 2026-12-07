import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ivoire_quiz/features/auth/welcome_gift.dart';

/// Réponse du serveur à une inscription (e-mail) ou à `/v1/auth/google`.
Map<String, dynamic> authResponse({required int coins, bool? created}) =>
    <String, dynamic>{
      'success': true,
      'data': <String, dynamic>{
        'token': 'jeton',
        'token_type': 'Bearer',
        if (created != null) 'created': created,
        'user': <String, dynamic>{
          'id': 7,
          'name': 'Aya',
          'email': 'aya@example.com',
          'coins': coins,
        },
      },
    };

/// Rejoue ce que fait l'accueil : il consomme le cadeau en attente et ouvre
/// le popup s'il y en a un.
Future<void> pumpHome(WidgetTester tester) async {
  await tester.pumpWidget(MaterialApp(
    home: Builder(
      builder: (context) {
        final gift = WelcomeGift.take();
        if (gift != null) {
          WidgetsBinding.instance.addPostFrameCallback(
            (_) => showWelcomeGiftDialog(context, gift.coins),
          );
        }
        return const Scaffold(body: Text('Accueil'));
      },
    ),
  ));
  await tester.pumpAndSettle();
}

void main() {
  setUp(WelcomeGift.clear);

  testWidgets('le popup s’affiche après une inscription par e-mail',
      (tester) async {
    WelcomeGift.offerFromRegister(authResponse(coins: 450));

    await pumpHome(tester);

    expect(find.text('Bienvenue !'), findsOneWidget);
    expect(find.text('Tu reçois 450 pièces pour commencer'), findsOneWidget);
  });

  testWidgets('le popup s’affiche après une première connexion Google',
      (tester) async {
    WelcomeGift.offerFromGoogle(authResponse(coins: 300, created: true));

    await pumpHome(tester);

    expect(find.text('Tu reçois 300 pièces pour commencer'), findsOneWidget);
  });

  testWidgets('aucun popup après une reconnexion Google', (tester) async {
    WelcomeGift.offerFromGoogle(authResponse(coins: 300, created: false));

    await pumpHome(tester);

    expect(find.byType(WelcomeGiftDialog), findsNothing);
  });

  testWidgets('aucun popup quand le cadeau est désactivé (0 pièce)',
      (tester) async {
    WelcomeGift.offerFromRegister(authResponse(coins: 0));
    await pumpHome(tester);
    expect(find.byType(WelcomeGiftDialog), findsNothing);

    WelcomeGift.offerFromGoogle(authResponse(coins: 0, created: true));
    await pumpHome(tester);
    expect(find.byType(WelcomeGiftDialog), findsNothing);
  });

  testWidgets('le popup ne s’affiche qu’une fois et se ferme', (tester) async {
    WelcomeGift.offerFromRegister(authResponse(coins: 300));
    await pumpHome(tester);

    await tester.tap(find.text('C’est parti !'));
    await tester.pumpAndSettle();
    expect(find.byType(WelcomeGiftDialog), findsNothing);

    // L'accueil reconstruit plus tard ne le rouvre pas.
    await pumpHome(tester);
    expect(find.byType(WelcomeGiftDialog), findsNothing);
  });

  test('le solde à afficher est celui de la réponse, sans appel au serveur',
      () {
    WelcomeGift.offerFromRegister(authResponse(coins: 450));

    expect(WelcomeGift.take()?.user['coins'], 450);
    expect(WelcomeGift.take(), isNull);
  });

  test('une connexion classique sans `created` n’offre rien côté Google', () {
    WelcomeGift.offerFromGoogle(authResponse(coins: 300));

    expect(WelcomeGift.take(), isNull);
  });
}
