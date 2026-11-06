import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ivoire_quiz/core/links/auth_app_links.dart';
import 'package:ivoire_quiz/features/auth/models/user.dart';
import 'package:ivoire_quiz/features/auth/screens/forgot_password_screen.dart';
import 'package:ivoire_quiz/features/auth/screens/reset_password_screen.dart';
import 'package:ivoire_quiz/features/auth/screens/verify_email_screen.dart';

void main() {
  test('un utilisateur inscrit non vérifié reste un utilisateur valide', () {
    final user = User.fromJson(const <String, dynamic>{
      'id': 7,
      'name': 'Aya',
      'email': 'aya@example.com',
      'email_verified_at': null,
    });
    expect(user.isEmailVerified, isFalse);
    expect(user.email, 'aya@example.com');
  });

  test('les App Links valides sont convertis sans exposer leurs paramètres',
      () {
    final verify = Uri.parse(
      'https://laravelquizz.studiobeyam.net/auth/verify-email/12/hash'
      '?expires=123&signature=secret',
    );
    final reset = Uri.parse(
      'https://laravelquizz.studiobeyam.net/auth/reset-password'
      '?token=secret-token&email=aya%40example.com',
    );
    expect(authRouteForAppLink(verify), startsWith('/verify-email?url='));
    expect(authRouteForAppLink(reset), startsWith('/reset-password?token='));
    expect(
      authRouteForAppLink(Uri.parse('https://example.com/auth/reset-password')),
      isNull,
    );
  });

  test('un App Link a froid est conserve jusqu a la fin du splash', () {
    final dispatcher = AuthAppLinkDispatcher();
    dispatcher.receiveInitial(Uri.parse(
      'https://laravelquizz.studiobeyam.net/auth/reset-password'
      '?token=t&email=aya%40example.com',
    ));
    expect(dispatcher.takeInitialRoute(), startsWith('/reset-password'));
    expect(dispatcher.takeInitialRoute(), isNull);
  });

  test('un App Link recu a chaud navigue immediatement', () {
    final dispatcher = AuthAppLinkDispatcher();
    String? destination;
    dispatcher.receiveWarm(
      Uri.parse(
        'https://laravelquizz.studiobeyam.net/auth/verify-email/1/hash'
        '?signature=s',
      ),
      (route) => destination = route,
    );
    expect(destination, startsWith('/verify-email'));
  });

  test('la validation locale compare les deux mots de passe', () {
    expect(validateResetPasswords('court', 'court'), isNotNull);
    expect(validateResetPasswords('MotDePasse123', 'différent'), isNotNull);
    expect(validateResetPasswords('MotDePasse123', 'MotDePasse123'), isNull);
  });

  testWidgets('mot de passe oublié conserve un message neutre en erreur',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: ForgotPasswordScreen(
        request: (_) => Future<void>.error(Exception('réseau')),
      ),
    ));
    await tester.enterText(
        find.byKey(const Key('forgot-email')), 'aya@example.com');
    await tester.tap(find.byKey(const Key('forgot-submit')));
    await tester.pumpAndSettle();
    expect(find.text(forgotPasswordNeutralMessage), findsOneWidget);
  });

  testWidgets('un lien de vérification valide affiche le succès',
      (tester) async {
    Uri? received;
    await tester.pumpWidget(MaterialApp(
      home: VerifyEmailScreen(
        url: Uri.parse(
          'https://laravelquizz.studiobeyam.net/auth/verify-email/1/hash'
          '?signature=secret',
        ),
        verify: (url) async => received = url,
      ),
    ));
    await tester.pumpAndSettle();
    expect(received?.queryParameters['signature'], 'secret');
    expect(find.byKey(const Key('verify-success')), findsOneWidget);
  });

  testWidgets('un lien de vérification expiré permet un renvoi neutre',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: VerifyEmailScreen(
        url: Uri.parse(
          'https://laravelquizz.studiobeyam.net/auth/verify-email/1/hash',
        ),
        verify: (_) => Future<void>.error(Exception('expiré')),
        resend: (_) => Future<void>.error(Exception('inconnu')),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('verify-error')), findsOneWidget);
    await tester.enterText(
        find.byKey(const Key('verify-email')), 'aya@example.com');
    await tester.tap(find.byKey(const Key('verify-resend')));
    await tester.pumpAndSettle();
    expect(find.text(verificationResendNeutralMessage), findsOneWidget);
  });

  testWidgets('la réinitialisation réussie supprime la session locale',
      (tester) async {
    FlutterSecureStorage.setMockInitialValues(
      <String, String>{'auth_token': 'ancienne-session'},
    );
    final router = GoRouter(
      initialLocation: '/reset',
      routes: <RouteBase>[
        GoRoute(
          path: '/reset',
          builder: (_, __) => ResetPasswordScreen(
            email: 'aya@example.com',
            token: 'secret-token',
            request: (
                {required email, required token, required password}) async {
              expect(email, 'aya@example.com');
              expect(token, 'secret-token');
            },
          ),
        ),
        GoRoute(
          path: '/auth',
          builder: (_, __) => const Scaffold(body: Text('Connexion')),
        ),
      ],
    );
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.enterText(
        find.byKey(const Key('reset-password')), 'MotDePasse123');
    await tester.enterText(
        find.byKey(const Key('reset-confirmation')), 'MotDePasse123');
    await tester.tap(find.byKey(const Key('reset-submit')));
    await tester.pumpAndSettle();
    expect(find.text('Connexion'), findsOneWidget);
    expect(
      await const FlutterSecureStorage().read(key: 'auth_token'),
      isNull,
    );
  });
}
