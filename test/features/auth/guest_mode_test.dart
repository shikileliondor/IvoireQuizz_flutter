import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ivoire_quiz/core/config/api_config.dart';
import 'package:ivoire_quiz/core/router/app_router.dart';
import 'package:ivoire_quiz/features/account/guest_account.dart';
import 'package:ivoire_quiz/features/auth/data/guest_auth_service.dart';
import 'package:ivoire_quiz/features/auth/screens/save_account_screen.dart';
import 'package:ivoire_quiz/features/auth/screens/welcome_screen.dart';
import 'package:ivoire_quiz/features/auth/widgets/password_field.dart';
import 'package:shared_preferences/shared_preferences.dart';

typedef FakeRoute = (int status, Object? body);

/// Dio de test : chaque chemin rend la réponse donnée ; un chemin absent
/// simule l'absence de réseau.
DioFactory fakeApi(Map<String, FakeRoute> routes, {List<String>? calls}) =>
    ({String? authToken}) {
      final Dio dio = Dio(BaseOptions(baseUrl: 'https://test/api'));
      dio.interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
        calls?.add('${options.method} ${options.path} '
            '${authToken ?? 'sans-jeton'} ${jsonEncode(options.data)}');
        final FakeRoute? route = routes[options.path];
        if (route == null) {
          handler.reject(DioException(
            requestOptions: options,
            type: DioExceptionType.connectionError,
          ));
          return;
        }
        final Response<dynamic> response = Response<dynamic>(
          requestOptions: options,
          statusCode: route.$1,
          data: route.$2,
        );
        if (route.$1 >= 400) {
          handler.reject(DioException(
            requestOptions: options,
            response: response,
            type: DioExceptionType.badResponse,
          ));
        } else {
          handler.resolve(response);
        }
      }));
      return dio;
    };

const FakeRoute meGuest = (
  200,
  <String, dynamic>{
    'success': true,
    'data': <String, dynamic>{
      'user': <String, dynamic>{
        'id': 9,
        'pseudo': 'Invite42',
        'is_guest': true
      },
    },
  },
);

Future<String?> readToken() =>
    const FlutterSecureStorage().read(key: 'auth_token');

Future<String?> readRequestKey() =>
    const FlutterSecureStorage().read(key: GuestAuthService.guestRequestKey);

const FakeRoute guestCreated = (
  201,
  <String, dynamic>{
    'success': true,
    'data': <String, dynamic>{
      'user': <String, dynamic>{
        'id': 9,
        'pseudo': 'Invite42',
        'is_guest': true
      },
      'token': 'jeton-invite',
      'token_type': 'Bearer',
    },
  },
);

/// Réponses successives de `POST /v1/auth/guest`, une par essai ; `null`
/// simule un délai de réponse dépassé. Chaque requête envoyée est gardée.
DioFactory guestApi(List<FakeRoute?> outcomes, List<RequestOptions> sent) =>
    ({String? authToken}) {
      final Dio dio = Dio(BaseOptions(baseUrl: 'https://test/api'));
      dio.interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
        sent.add(options);
        final FakeRoute? outcome = outcomes.removeAt(0);
        if (outcome == null) {
          handler.reject(DioException(
            requestOptions: options,
            type: DioExceptionType.receiveTimeout,
          ));
          return;
        }
        final Response<dynamic> response = Response<dynamic>(
          requestOptions: options,
          statusCode: outcome.$1,
          data: outcome.$2,
        );
        if (outcome.$1 >= 400) {
          handler.reject(DioException(
            requestOptions: options,
            response: response,
            type: DioExceptionType.badResponse,
          ));
        } else {
          handler.resolve(response);
        }
      }));
      return dio;
    };

String? sentKey(RequestOptions options) =>
    options.headers['Idempotency-Key'] as String?;

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    await GuestAccount.clear();
  });

  group('création du compte invité', () {
    test('un 201 enregistre le jeton et marque le joueur invité', () async {
      final List<String> calls = <String>[];
      final GuestAuthService service = GuestAuthService(
        dio: fakeApi(<String, FakeRoute>{
          '/v1/auth/guest': (
            201,
            <String, dynamic>{
              'success': true,
              'data': <String, dynamic>{
                'user': <String, dynamic>{
                  'id': 9,
                  'pseudo': 'Invite42',
                  'email': null,
                  'is_guest': true,
                  'coins': 0,
                },
                'token': 'jeton-invite',
                'token_type': 'Bearer',
              },
            },
          ),
        }, calls: calls),
      );

      expect(await service.createGuest(), GuestStartStatus.created);
      expect(await readToken(), 'jeton-invite');
      expect(GuestAccount.isGuest.value, isTrue);
      // Sans corps ni jeton.
      expect(calls.single, 'POST /v1/auth/guest sans-jeton null');
    });

    test('429 et absence de réseau ne créent rien', () async {
      final GuestAuthService limited = GuestAuthService(
        dio: fakeApi(<String, FakeRoute>{
          '/v1/auth/guest': (429, <String, dynamic>{'message': 'Trop'}),
        }),
      );
      expect(await limited.createGuest(), GuestStartStatus.rateLimited);

      final GuestAuthService offline =
          GuestAuthService(dio: fakeApi(<String, FakeRoute>{}));
      expect(await offline.createGuest(), GuestStartStatus.offline);
      expect(await readToken(), isNull);
      expect(GuestAccount.isGuest.value, isFalse);
    });
  });

  group('création du compte invité : un seul invité même après un échec', () {
    test('un nouvel essai après un délai dépassé renvoie la même clé',
        () async {
      final List<RequestOptions> sent = <RequestOptions>[];
      final GuestAuthService service = GuestAuthService(
        dio: guestApi(<FakeRoute?>[
          null, // délai dépassé : le serveur a peut-être créé l'invité
          (503, <String, dynamic>{'message': 'Indisponible'}),
          guestCreated,
        ], sent),
      );

      expect(await service.createGuest(), GuestStartStatus.offline);
      final String? key = sentKey(sent.first);
      expect(key, matches(RegExp(r'^[A-Za-z0-9_-]{32}$')));
      // Enregistrée avant l'appel, gardée après l'échec.
      expect(await readRequestKey(), key);

      expect(await service.createGuest(), GuestStartStatus.failed);
      expect(await service.createGuest(), GuestStartStatus.created);
      expect(sent.map(sentKey), <String?>[key, key, key]);
      // 30 s pour cet appel, au lieu des 10 s habituelles.
      expect(sent.first.receiveTimeout, const Duration(seconds: 30));
    });

    test(
        'la clé est effacée après un 201 ; la création suivante en prend '
        'une nouvelle', () async {
      final List<RequestOptions> sent = <RequestOptions>[];
      final GuestAuthService service = GuestAuthService(
        dio: guestApi(<FakeRoute?>[guestCreated, guestCreated], sent),
      );

      expect(await service.createGuest(), GuestStartStatus.created);
      expect(await readToken(), 'jeton-invite');
      expect(await readRequestKey(), isNull);

      expect(await service.createGuest(), GuestStartStatus.created);
      expect(sentKey(sent[1]), isNot(sentKey(sent[0])));
    });

    testWidgets(
        '409 request_in_progress : « Réessaie dans un instant », clé '
        'gardée', (tester) async {
      final List<RequestOptions> sent = <RequestOptions>[];
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: GuestStartActions(
            service: GuestAuthService(
              dio: guestApi(<FakeRoute?>[
                (
                  409,
                  <String, dynamic>{
                    'success': false,
                    'message': 'Demande en cours',
                    'errors': <String, dynamic>{
                      'reason': 'request_in_progress'
                    },
                  },
                ),
              ], sent),
            ),
          ),
        ),
      ));

      await tester.tap(find.byKey(const Key('play-now')));
      await tester.pumpAndSettle();

      expect(find.text(guestInProgressMessage), findsOneWidget);
      expect(await readRequestKey(), sentKey(sent.single));
      expect(await readToken(), isNull);
    });
  });

  group('invité qui se connecte à un compte existant', () {
    const MethodChannel pathProvider =
        MethodChannel('plugins.flutter.io/path_provider');
    late Directory appDirectory;

    setUp(() async {
      // La connexion efface les paquets hors ligne de l'invité.
      TestWidgetsFlutterBinding.ensureInitialized();
      appDirectory = Directory.systemTemp.createTempSync('guest_login_');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
              pathProvider, (_) async => appDirectory.path);
      FlutterSecureStorage.setMockInitialValues(
        <String, String>{'auth_token': 'jeton-invite'},
      );
      await GuestAccount.set(true);
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(pathProvider, null);
      appDirectory.deleteSync(recursive: true);
    });

    test('l’invité abandonné est fermé une fois la connexion réussie',
        () async {
      final List<String> calls = <String>[];
      final GuestAuthService service = GuestAuthService(
        dio: fakeApi(<String, FakeRoute>{
          '/v1/auth/google': (
            200,
            <String, dynamic>{
              'success': true,
              'data': <String, dynamic>{
                'user': <String, dynamic>{'id': 3, 'is_guest': false},
                'token': 'jeton-compte',
              },
            },
          ),
          '/auth/logout': (200, <String, dynamic>{'success': true}),
        }, calls: calls),
      );

      expect(await service.loginWithGoogle('id-token-google'), isTrue);
      await pumpEventQueue();

      expect(await readToken(), 'jeton-compte');
      expect(calls, <String>[
        'POST /v1/auth/google sans-jeton {"id_token":"id-token-google"}',
        'POST /auth/logout jeton-invite null',
      ]);
    });

    test('connexion refusée : l’invité reste intact', () async {
      final List<String> calls = <String>[];
      final GuestAuthService service = GuestAuthService(
        dio: fakeApi(<String, FakeRoute>{
          '/v1/auth/google': (401, <String, dynamic>{'message': 'Refusé'}),
          '/auth/logout': (200, <String, dynamic>{'success': true}),
        }, calls: calls),
      );

      await expectLater(service.loginWithGoogle('id-token-google'),
          throwsA(isA<DioException>()));
      await pumpEventQueue();

      expect(await readToken(), 'jeton-invite');
      expect(calls.where((c) => c.contains('/auth/logout')), isEmpty);
    });
  });

  group('Amis et Défis réservés', () {
    test('un invité qui ouvre un Défi est redirigé vers la sauvegarde',
        () async {
      await GuestAccount.set(true);
      expect(
          guestRedirect('/challenge/ABC123'), '/save-account?reason=friends');
      expect(guestRedirect('/leaderboard'), isNull);
      expect(guestRedirect('/campaign'), isNull);

      await GuestAccount.set(false);
      expect(guestRedirect('/challenge/ABC123'), isNull);
    });

    testWidgets('les onglets Amis et Profil affichent la sauvegarde',
        (tester) async {
      await GuestAccount.set(true);
      final GuestAuthService service = GuestAuthService(
        dio: fakeApi(<String, FakeRoute>{'/v1/me': meGuest}),
      );
      await tester.pumpWidget(MaterialApp(
        home: GuestTabGate(
          reason: saveReasonFriends,
          service: service,
          child: const Scaffold(body: Text('Amis')),
        ),
      ));
      await tester.pumpAndSettle();

      expect(find.text('Amis'), findsNothing);
      expect(find.text(saveFriendsMessage), findsOneWidget);
      // Dans l'onglet : pas de croix, la barre du bas reste.
      expect(find.byTooltip('Fermer'), findsNothing);

      // Compte sauvegardé : le vrai contenu revient seul.
      await GuestAccount.set(false);
      await tester.pumpAndSettle();
      expect(find.text('Amis'), findsOneWidget);
    });

    test('un 403 guest_account ouvre la sauvegarde', () async {
      int opened = 0;
      ApiConfig.onGuestAccountRequired = () => opened++;
      final Dio dio = ApiConfig.createDio(authToken: 'jeton-invite')
        ..httpClientAdapter = _JsonAdapter(403, <String, dynamic>{
          'success': false,
          'message': 'Réservé aux comptes sauvegardés',
          'errors': <String, dynamic>{'reason': 'guest_account'},
        });

      await expectLater(
          dio.get<dynamic>('/friends'), throwsA(isA<DioException>()));
      expect(opened, 1);
      ApiConfig.onGuestAccountRequired = null;
    });
  });

  group('écran de sauvegarde', () {
    testWidgets('succès : même compte, plus invité, cadeau affiché',
        (tester) async {
      FlutterSecureStorage.setMockInitialValues(
        <String, String>{'auth_token': 'jeton-invite'},
      );
      await GuestAccount.set(true);
      final List<String> calls = <String>[];
      await tester.pumpWidget(MaterialApp(
        home: SaveAccountScreen(
          googleIdToken: () async => 'id-token-google',
          service: GuestAuthService(
            dio: fakeApi(<String, FakeRoute>{
              '/v1/me': meGuest,
              '/v1/auth/guest/save-google': (
                200,
                <String, dynamic>{
                  'success': true,
                  'data': <String, dynamic>{
                    'user': <String, dynamic>{
                      'id': 9,
                      'is_guest': false,
                      'coins': 450,
                    },
                    'welcome_coins': 300,
                  },
                },
              ),
            }, calls: calls),
          ),
        ),
      ));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('save-google')));
      await tester.pumpAndSettle();

      expect(find.text('Compte sauvegardé !'), findsOneWidget);
      expect(find.text('+300'), findsOneWidget);
      expect(GuestAccount.isGuest.value, isFalse);
      // Le jeton invité reste valable : même compte.
      expect(await readToken(), 'jeton-invite');
      expect(
        calls.last,
        'POST /v1/auth/guest/save-google jeton-invite '
        '{"id_token":"id-token-google"}',
      );
    });

    testWidgets('compte existant : propose la connexion, e-mail prérempli',
        (tester) async {
      FlutterSecureStorage.setMockInitialValues(
        <String, String>{'auth_token': 'jeton-invite'},
      );
      await GuestAccount.set(true);
      final GoRouter router = GoRouter(
        initialLocation: '/save-account',
        routes: <RouteBase>[
          GoRoute(
            path: '/save-account',
            builder: (_, __) => SaveAccountScreen(
              service: GuestAuthService(
                dio: fakeApi(<String, FakeRoute>{
                  '/v1/me': meGuest,
                  '/v1/auth/guest/save': (
                    409,
                    <String, dynamic>{
                      'success': false,
                      'message': 'Compte existant',
                      'errors': <String, dynamic>{'reason': 'account_exists'},
                    },
                  ),
                }),
              ),
            ),
          ),
          GoRoute(
            path: '/auth',
            builder: (_, state) => Scaffold(
              body: Text('Connexion ${state.uri.queryParameters['email']}'),
            ),
          ),
        ],
      );
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('save-with-email')));
      await tester.pumpAndSettle();
      await tester.enterText(
          find.byKey(const Key('save-email')), 'aya@example.com');
      await tester.enterText(
          find.descendant(
            of: find.byKey(const Key('save-password')),
            matching: find.byType(TextField),
          ),
          'secret1');
      await tester.ensureVisible(find.byKey(const Key('save-submit')));
      await tester.tap(find.byKey(const Key('save-submit')));
      await tester.pumpAndSettle();

      expect(find.text(accountExistsMessage), findsOneWidget);
      await tester.tap(find.byKey(const Key('account-exists-login')));
      await tester.pumpAndSettle();

      expect(find.text('Connexion aya@example.com'), findsOneWidget);
    });

    testWidgets('422 : erreurs affichées sous les champs', (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: SaveAccountScreen(
          service: GuestAuthService(
            dio: fakeApi(<String, FakeRoute>{
              '/v1/me': meGuest,
              '/v1/auth/guest/save': (
                422,
                <String, dynamic>{
                  'success': false,
                  'message': 'Données invalides',
                  'errors': <String, dynamic>{
                    'email': <String>['Cette adresse est déjà utilisée.'],
                  },
                },
              ),
            }),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('save-with-email')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('save-email')), 'a@b.ci');
      await tester.enterText(
          find.descendant(
            of: find.byKey(const Key('save-password')),
            matching: find.byType(TextField),
          ),
          'secret1');
      await tester.ensureVisible(find.byKey(const Key('save-submit')));
      await tester.tap(find.byKey(const Key('save-submit')));
      await tester.pumpAndSettle();

      expect(find.text('Cette adresse est déjà utilisée.'), findsOneWidget);
    });
  });

  group('mot de passe', () {
    test('6 caractères minimum', () {
      expect(validatePassword('12345'), '6 caractères minimum');
      expect(validatePassword('123456'), isNull);
    });

    testWidgets('un seul champ, avec l’œil pour l’afficher', (tester) async {
      final TextEditingController controller = TextEditingController();
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(body: PasswordField(controller: controller)),
      ));

      expect(find.byType(TextField), findsOneWidget);
      TextField field() => tester.widget<TextField>(find.byType(TextField));
      expect(field().obscureText, isTrue);
      await tester.tap(find.byIcon(Icons.visibility_outlined));
      await tester.pump();
      expect(field().obscureText, isFalse);
    });

    testWidgets('la sauvegarde refuse un mot de passe trop court',
        (tester) async {
      final List<String> calls = <String>[];
      await tester.pumpWidget(MaterialApp(
        home: SaveAccountScreen(
          service: GuestAuthService(
            dio: fakeApi(<String, FakeRoute>{'/v1/me': meGuest}, calls: calls),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('save-with-email')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('save-email')), 'a@b.ci');
      await tester.enterText(
          find.descendant(
            of: find.byKey(const Key('save-password')),
            matching: find.byType(TextField),
          ),
          '12345');
      await tester.ensureVisible(find.byKey(const Key('save-submit')));
      await tester.tap(find.byKey(const Key('save-submit')));
      await tester.pumpAndSettle();

      final TextField field = tester.widget<TextField>(find.descendant(
        of: find.byKey(const Key('save-password')),
        matching: find.byType(TextField),
      ));
      expect(field.decoration?.errorText, '6 caractères minimum');
      expect(calls.where((c) => c.contains('/v1/auth/guest/save')), isEmpty);
    });
  });

  group('rappels de sauvegarde', () {
    final DateTime day1 = DateTime(2026, 12, 8, 10);
    final DateTime day2 = DateTime(2026, 12, 9, 10);

    test('après la 3e partie, une fois par jour au plus', () async {
      await GuestAccount.set(true);
      expect(await SaveReminder.onGameFinished(campaignWon: false, now: day1),
          isFalse);
      expect(await SaveReminder.onGameFinished(campaignWon: false, now: day1),
          isFalse);
      expect(await SaveReminder.onGameFinished(campaignWon: false, now: day1),
          isTrue);
      expect(await SaveReminder.onGameFinished(campaignWon: false, now: day1),
          isFalse);
    });

    test('première victoire en Campagne ; un rappel dû attend le lendemain',
        () async {
      await GuestAccount.set(true);
      expect(await SaveReminder.onGameFinished(campaignWon: true, now: day1),
          isTrue);
      // 3e partie le même jour : limite atteinte, le rappel reste dû.
      await SaveReminder.onGameFinished(campaignWon: false, now: day1);
      expect(await SaveReminder.onGameFinished(campaignWon: false, now: day1),
          isFalse);
      expect(await SaveReminder.onGameFinished(campaignWon: false, now: day2),
          isTrue);
      // Plus rien ensuite.
      expect(await SaveReminder.onGameFinished(campaignWon: true, now: day2),
          isFalse);
    });

    test('jamais pour un compte sauvegardé', () async {
      await GuestAccount.set(false);
      for (int i = 0; i < 4; i++) {
        expect(await SaveReminder.onGameFinished(campaignWon: true, now: day1),
            isFalse);
      }
    });
  });
}

class _JsonAdapter implements HttpClientAdapter {
  _JsonAdapter(this.status, this.body);

  final int status;
  final Object body;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async =>
      ResponseBody.fromString(
        jsonEncode(body),
        status,
        headers: <String, List<String>>{
          Headers.contentTypeHeader: <String>['application/json'],
        },
      );

  @override
  void close({bool force = false}) {}
}
