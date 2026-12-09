import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ivoire_quiz/features/collection/data/collection_api.dart';
import 'package:ivoire_quiz/features/collection/widgets/new_card_announcement.dart';
import 'package:ivoire_quiz/features/league/data/league_api.dart';
import 'package:ivoire_quiz/features/league/data/league_shared_timer.dart';
import 'package:ivoire_quiz/features/league/screens/league_game_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Réponse d'une route du faux serveur : pas de réseau.
final Object networkDown = Object();

/// Réponse d'une route du faux serveur : erreur avec `errors.reason`.
class ServerError {
  const ServerError(this.status, this.reason);
  final int status;
  final String reason;
}

/// Faux serveur de Ligue : une réponse par chemin (valeur ou fonction de la
/// requête). Un chemin « retenu » ne répond qu'une fois relâché.
class FakeLeagueServer {
  FakeLeagueServer(this.routes);

  final Map<String, Object? Function(RequestOptions request)> routes;
  final List<String> calls = <String>[];
  final Map<String, Completer<void>> _held = <String, Completer<void>>{};

  void hold(String path) => _held[path] = Completer<void>();
  void release(String path) => _held.remove(path)?.complete();

  Iterable<String> callsTo(String path) =>
      calls.where((call) => call.startsWith('POST $path '));

  LeagueApi api() => LeagueApi(
        dio: ({String? authToken}) {
          final Dio dio = Dio(BaseOptions(baseUrl: 'https://test/api'));
          dio.interceptors
              .add(InterceptorsWrapper(onRequest: (request, handler) async {
            calls.add('${request.method} ${request.path} '
                '${jsonEncode(request.data)}');
            final Completer<void>? held = _held[request.path];
            if (held != null) await held.future;
            final Object? Function(RequestOptions)? route =
                routes[request.path];
            final Object? data = route?.call(request);
            if (route == null || identical(data, networkDown)) {
              handler.reject(DioException(
                requestOptions: request,
                type: DioExceptionType.connectionError,
              ));
              return;
            }
            if (data is ServerError) {
              handler.reject(DioException(
                requestOptions: request,
                type: DioExceptionType.badResponse,
                response: Response<dynamic>(
                  requestOptions: request,
                  statusCode: data.status,
                  data: <String, dynamic>{
                    'success': false,
                    'errors': <String, dynamic>{'reason': data.reason},
                  },
                ),
              ));
              return;
            }
            handler.resolve(Response<dynamic>(
              requestOptions: request,
              statusCode: 200,
              data: <String, dynamic>{'success': true, 'data': data},
            ));
          }));
          return dio;
        },
      );
}

Map<String, dynamic> question(int id) => <String, dynamic>{
      'id': id,
      'text': 'Question $id ?',
      'image_url': null,
      'options': <Map<String, dynamic>>[
        <String, dynamic>{'id': id * 10 + 1, 'text': 'Réponse A$id'},
        <String, dynamic>{'id': id * 10 + 2, 'text': 'Réponse B$id'},
      ],
    };

const String answersPath = '/v1/league/games/77/answers';
const String finishPath = '/v1/league/games/77/finish';

Map<String, dynamic> sharedGame(int questions) => <String, dynamic>{
      'game_id': 77,
      'timer': 'shared',
      'seconds_per_question': 10,
      'start_seconds': 10,
      'bonus_seconds': 5,
      'points_per_correct': 10,
      'points_per_second': 1,
      'questions': <Map<String, dynamic>>[
        for (int id = 1; id <= questions; id++) question(id),
      ],
    };

Map<String, dynamic> verdict({
  required bool correct,
  required int remainingMs,
  bool timeOver = false,
}) =>
    <String, dynamic>{
      'is_correct': correct,
      'correct_option_id': null,
      'points_earned': correct ? 10 : 0,
      'seconds_added': correct ? 5 : 0,
      'remaining_ms': remainingMs,
      'time_over': timeOver,
    };

final Map<String, dynamic> finished = <String, dynamic>{
  'correct_answers': 2,
  'total_questions': 3,
  'league_points': 32,
  'total_points': 140,
  'rank_before': 4,
  'rank_after': 2,
  'group_size': 30,
  'timer': 'shared',
  'time_bonus_points': 12,
  'remaining_seconds': 12,
  'recap': <Map<String, dynamic>>[
    <String, dynamic>{
      'question_id': 1,
      'text': 'Question 1 ?',
      'image_url': null,
      'answered': true,
      'is_correct': true,
      'points': 10,
      'your_option': <String, dynamic>{'id': 11, 'text': 'Réponse A1'},
      'correct_option': <String, dynamic>{'id': 11, 'text': 'Réponse A1'},
    },
    <String, dynamic>{
      'question_id': 2,
      'text': 'Question 2 ?',
      'image_url': null,
      'answered': true,
      'is_correct': false,
      'points': 0,
      'your_option': <String, dynamic>{'id': 21, 'text': 'Réponse A2'},
      'correct_option': <String, dynamic>{'id': 22, 'text': 'Réponse B2'},
    },
    <String, dynamic>{
      'question_id': 3,
      'text': 'Question 3 ?',
      'image_url': null,
      'answered': false,
      'is_correct': false,
      'points': 0,
      'your_option': null,
      'correct_option': <String, dynamic>{'id': 31, 'text': 'Réponse A3'},
    },
  ],
};

Map<dynamic, dynamic> bodyOf(String call) =>
    jsonDecode(call.substring(call.indexOf('{'))) as Map;

int timeMsOf(String call) => bodyOf(call)['time_ms'] as int;

/// Partie au chrono partagé avec aides ; [withHint] : questions à indice.
Map<String, dynamic> helpedGame(
  int questions, {
  bool hint = true,
  bool skip = true,
  Set<int> withHint = const <int>{},
}) =>
    <String, dynamic>{
      ...sharedGame(questions),
      'helpers': <String, dynamic>{
        'hint': <String, dynamic>{'available': hint, 'price': 30},
        'skip': <String, dynamic>{'available': skip, 'price': 0},
        'pause_on_hint': true,
        'pause_seconds': 5,
      },
      'questions': <Map<String, dynamic>>[
        for (int id = 1; id <= questions; id++)
          <String, dynamic>{...question(id), 'has_hint': withHint.contains(id)},
      ],
    };

String hintPath(int questionId) =>
    '/v1/league/games/77/questions/$questionId/hint';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{
      'auth_token': 'jeton',
    });
  });

  group('données du chrono partagé', () {
    test('la partie annonce son chrono ; sans `timer`, ancien mode', () {
      final LeagueGame shared = LeagueGame.fromJson(sharedGame(2));
      expect(shared.timer, LeagueTimer.shared);
      expect(shared.startSeconds, 10);
      expect(shared.bonusSeconds, 5);
      expect(shared.pointsPerCorrect, 10);

      final LeagueGame old = LeagueGame.fromJson(<String, dynamic>{
        'game_id': 1,
        'seconds_per_question': 10,
        'questions': <Object>[],
      });
      expect(old.timer, LeagueTimer.perQuestion);
    });

    test('verdict et fin de partie : temps, bonus et récapitulatif', () {
      final LeagueAnswerResult answer = LeagueAnswerResult.fromJson(
          verdict(correct: true, remainingMs: 13000));
      expect(answer.secondsAdded, 5);
      expect(answer.remainingMs, 13000);
      expect(answer.timeOver, isFalse);

      final LeagueGameResult result = LeagueGameResult.fromJson(finished);
      expect(result.timer, LeagueTimer.shared);
      expect(result.timeBonusPoints, 12);
      expect(result.remainingSeconds, 12);
      expect(result.recap, hasLength(3));
      expect(result.recap[1].correctOption!.text, 'Réponse B2');
      expect(result.recap[2].yourOption, isNull);
      expect(result.recap[2].answered, isFalse);
      expect(result.recap[0].hintUsed, isFalse);
    });

    test('aides : indice payant, passer gratuit ; aucune en ancien mode', () {
      final LeagueGame game =
          LeagueGame.fromJson(helpedGame(2, withHint: <int>{1}));
      expect(game.helpers.hint.available, isTrue);
      expect(game.helpers.hint.price, 30);
      expect(game.helpers.skip.available, isTrue);
      expect(game.helpers.skip.price, 0);
      expect(game.helpers.pauseOnHint, isTrue);
      expect(game.helpers.pauseSeconds, 5);
      expect(game.questions[0].hasHint, isTrue);
      expect(game.questions[1].hasHint, isFalse);

      final LeagueGame old = LeagueGame.fromJson(sharedGame(1));
      expect(old.helpers.hint.available, isFalse);
      expect(old.helpers.skip.available, isFalse);

      final LeagueHintResult hint = LeagueHintResult.fromJson(<String, dynamic>{
        'hint': 'Pense au sud',
        'cost': 30,
        'coins_balance': 70,
        'pause_seconds': 5,
      });
      expect(hint.hint, 'Pense au sud');
      expect(hint.coinsBalance, 70);
      expect(hint.pauseSeconds, 5);

      expect(
        LeagueRecapItem.fromJson(<String, dynamic>{'hint_used': true}).hintUsed,
        isTrue,
      );
      expect(
        leagueHintErrorMessage(
          DioException(
            requestOptions: RequestOptions(),
            response: Response<dynamic>(
              requestOptions: RequestOptions(),
              statusCode: 422,
              data: <String, dynamic>{
                'errors': <String, dynamic>{'reason': 'insufficient_coins'},
              },
            ),
          ),
          price: 30,
        ),
        contains('Pas assez de pièces'),
      );
    });
  });

  test('le chrono recale sur le serveur, moins le temps depuis l’envoi', () {
    int now = 0;
    final LeagueSharedTimer timer =
        LeagueSharedTimer(startMs: 10000, clock: () => now)..start();
    now = 4000;
    expect(timer.remainingMs, 6000);
    // Réponse envoyée à 4 s, verdict à 4,3 s : 11 s restantes selon le
    // serveur au moment de l'envoi (+5 s).
    now = 4300;
    timer.sync(11000, sentAt: 4000);
    expect(timer.remainingMs, 10700);
    now = 20000;
    expect(timer.remainingMs, 0);
    timer.stop();
    now = 30000;
    expect(timer.remainingMs, 0);
  });

  test('pause d’indice : le chrono s’arrête, jusqu’à la réponse au plus tard',
      () {
    int now = 0;
    final LeagueSharedTimer timer =
        LeagueSharedTimer(startMs: 10000, clock: () => now)..start();
    now = 2000;
    timer.pause(5000);
    now = 6000;
    expect(timer.isPaused, isTrue);
    expect(timer.remainingMs, 8000);
    // Pause finie à 7 s.
    now = 8000;
    expect(timer.isPaused, isFalse);
    expect(timer.remainingMs, 7000);
    expect(timer.activeMsBetween(0, 8000), 3000);

    // Réponse 1 s après l'achat : la pause s'arrête là.
    timer.pause(5000);
    now = 9000;
    timer.endPause();
    now = 10000;
    expect(timer.remainingMs, 6000);
    expect(timer.activeMsBetween(8000, 10000), 1000);
  });

  test('la réponse attend la fin de l’achat d’indice, même s’il échoue',
      () async {
    final List<int> sent = <int>[];
    final Completer<void> hint = Completer<void>();
    final LeagueAnswerQueue queue = LeagueAnswerQueue(
      send: (answer) async {
        sent.add(answer.index);
        return const LeagueAnswerResult(
            isCorrect: true, correctOptionId: 1, pointsEarned: 10);
      },
      onVerdict: (_, __, ___) {},
      clock: () => 0,
    );
    queue
      ..add(LeagueQueuedAnswer(
          index: 0,
          questionId: 1,
          optionId: 1,
          timeMs: 900,
          after: hint.future))
      ..add(const LeagueQueuedAnswer(
          index: 1, questionId: 2, optionId: 1, timeMs: 900));
    await pumpEventQueue();
    expect(sent, isEmpty);
    expect(queue.pending, 2);

    hint.completeError(StateError('409'));
    await queue.whenIdle();
    expect(sent, <int>[0, 1]);
  });

  test('la file envoie une réponse à la fois, dans l’ordre', () async {
    final List<Completer<LeagueAnswerResult>> inFlight =
        <Completer<LeagueAnswerResult>>[];
    final List<int> verdicts = <int>[];
    final LeagueAnswerQueue queue = LeagueAnswerQueue(
      send: (_) {
        final Completer<LeagueAnswerResult> sent =
            Completer<LeagueAnswerResult>();
        inFlight.add(sent);
        return sent.future;
      },
      onVerdict: (answer, _, __) => verdicts.add(answer.index),
      clock: () => 0,
    );
    LeagueQueuedAnswer answer(int index) => LeagueQueuedAnswer(
        index: index, questionId: index, optionId: 1, timeMs: 100);

    queue
      ..add(answer(0))
      ..add(answer(1))
      ..add(answer(2));
    await pumpEventQueue();
    expect(inFlight, hasLength(1));
    expect(queue.pending, 3);

    const LeagueAnswerResult ok = LeagueAnswerResult(
        isCorrect: true, correctOptionId: 1, pointsEarned: 10);
    inFlight[0].complete(ok);
    await pumpEventQueue();
    expect(verdicts, <int>[0]);
    expect(inFlight, hasLength(2));

    // Temps écoulé côté serveur : la réponse pas encore partie est abandonnée.
    queue.close();
    inFlight[1].complete(ok);
    await queue.whenIdle();
    expect(verdicts, <int>[0, 1]);
    expect(inFlight, hasLength(2));
    expect(queue.pending, 0);
  });

  test('ready en tête de file : les réponses partent après, même s’il échoue',
      () async {
    final List<String> sent = <String>[];
    final Completer<void> ready = Completer<void>();
    final LeagueAnswerQueue queue = LeagueAnswerQueue(
      send: (answer) async {
        sent.add('réponse ${answer.index}');
        return const LeagueAnswerResult(
            isCorrect: true, correctOptionId: 1, pointsEarned: 10);
      },
      onVerdict: (_, __, ___) {},
      clock: () => 0,
    );
    queue.runFirst(() async {
      sent.add('ready');
      await ready.future;
    });
    queue.add(const LeagueQueuedAnswer(
        index: 0, questionId: 1, optionId: 1, timeMs: 900));
    await pumpEventQueue();
    expect(sent, <String>['ready']);
    expect(queue.pending, 1);

    ready.completeError(StateError('réseau'));
    await queue.whenIdle();
    expect(sent, <String>['ready', 'réponse 0']);
  });

  group('partie au chrono partagé', () {
    late int now;
    late FakeLeagueServer server;

    Future<void> pumpGame(WidgetTester tester) async {
      final GoRouter router = GoRouter(
        initialLocation: '/league/play',
        routes: <RouteBase>[
          GoRoute(
            path: '/league/play',
            builder: (_, __) =>
                LeagueGameScreen(api: server.api(), clock: () => now),
          ),
        ],
      );
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      // Départ de la partie (faux serveur) : 50 ms, loin de la 1re seconde.
      for (int i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 10));
      }
    }

    /// Le temps passe : horloge du chrono et minuteries de l'écran.
    Future<void> wait(WidgetTester tester, int ms) async {
      now += ms;
      await tester.pump(Duration(milliseconds: ms));
    }

    /// Laisse répondre le faux serveur (quelques ms), sans toucher au chrono.
    Future<void> settle(WidgetTester tester) async {
      for (int i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 10));
      }
    }

    setUp(() {
      now = 0;
    });

    testWidgets(
        '3-2-1, ready, réponses sans attendre le verdict, ✓ et +5 s, '
        'récapitulatif', (tester) async {
      int answered = 0;
      server = FakeLeagueServer(<String, Object? Function(RequestOptions)>{
        '/v1/league/games': (_) => sharedGame(3),
        '/v1/league/games/77/ready': (_) =>
            <String, dynamic>{'game_id': 77, 'remaining_ms': 10000},
        answersPath: (_) => switch (answered++) {
              0 => verdict(correct: true, remainingMs: 13000),
              1 => verdict(correct: false, remainingMs: 12000),
              _ => verdict(correct: true, remainingMs: 16500),
            },
        finishPath: (_) => finished,
      });
      await pumpGame(tester);

      expect(find.byKey(const Key('league-countdown')), findsOneWidget);
      expect(find.text('3'), findsOneWidget);
      expect(server.callsTo('/v1/league/games/77/ready'), isEmpty);
      for (int i = 0; i < 3; i++) {
        await wait(tester, 1000);
      }
      await tester.pump();

      // La 1re question s'affiche : le chrono part.
      expect(find.text('Question 1 ?'), findsOneWidget);
      expect(server.callsTo('/v1/league/games/77/ready'), hasLength(1));

      // Serveur lent : le joueur enchaîne quand même.
      server.hold(answersPath);
      await wait(tester, 2000);
      expect(find.text('8s'), findsOneWidget);
      await tester.tap(find.byKey(const Key('league-option-11')));
      await tester.pump();
      expect(find.text('Question 2 ?'), findsOneWidget);

      await wait(tester, 1000);
      await tester.tap(find.byKey(const Key('league-option-21')));
      await tester.pump();
      expect(find.text('Question 3 ?'), findsOneWidget);
      // Une seule réponse envoyée à la fois.
      expect(server.callsTo(answersPath), hasLength(1));
      expect(timeMsOf(server.callsTo(answersPath).first), 2000);

      // Les verdicts arrivent : ✓ puis ✗, « +5 s », chrono recalé.
      server.release(answersPath);
      await settle(tester);
      expect(server.callsTo(answersPath), hasLength(2));
      expect(timeMsOf(server.callsTo(answersPath).last), 1000);
      expect(
        find.descendant(
          of: find.byKey(const Key('league-verdict-0')),
          matching: find.byIcon(Icons.check_rounded),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('league-verdict-1')),
          matching: find.byIcon(Icons.close_rounded),
        ),
        findsOneWidget,
      );
      expect(find.text('+5 s'), findsOneWidget);
      expect(find.text('10 pts'), findsOneWidget);
      // 12 s selon le serveur à l'envoi de la 2e réponse, envoyée à
      // l'instant : le chrono affiche 12 s.
      expect(find.text('12s'), findsOneWidget);

      // Dernière réponse : vérification, puis fin de partie.
      await wait(tester, 500);
      await tester.tap(find.byKey(const Key('league-option-31')));
      for (int i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }

      expect(server.callsTo(finishPath), hasLength(1));
      expect(find.text('+32 points de Ligue'), findsOneWidget);
      expect(find.text('dont +12 pts de bonus de temps (12 s restantes)'),
          findsOneWidget);
      expect(find.text('Bonne réponse : Réponse B2', skipOffstage: false),
          findsOneWidget);
      expect(find.text('Pas de réponse', skipOffstage: false), findsOneWidget);
      expect(
        server.calls
            .where((call) => call.startsWith('POST '))
            .map((call) => call.split(' ')[1])
            .toList(),
        <String>[
          '/v1/league/games',
          '/v1/league/games/77/ready',
          answersPath,
          answersPath,
          answersPath,
          finishPath,
        ],
      );
      // Laisse partir la célébration éventuelle (rang 4 → 2).
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets(
        'chrono local à 0 : saisie arrêtée ; le serveur rend du temps, la '
        'partie reprend ; temps écoulé côté serveur, fin', (tester) async {
      int answered = 0;
      server = FakeLeagueServer(<String, Object? Function(RequestOptions)>{
        '/v1/league/games': (_) => sharedGame(3),
        '/v1/league/games/77/ready': (_) =>
            <String, dynamic>{'game_id': 77, 'remaining_ms': 10000},
        answersPath: (_) => switch (answered++) {
              // Bonne réponse donnée à 0,5 s de la fin : +5 s.
              0 => verdict(correct: true, remainingMs: 5500),
              _ => verdict(correct: false, remainingMs: 0, timeOver: true),
            },
        finishPath: (_) => finished,
      });
      await pumpGame(tester);
      for (int i = 0; i < 3; i++) {
        await wait(tester, 1000);
      }
      await tester.pump();
      expect(find.text('Question 1 ?'), findsOneWidget);

      server.hold(answersPath);
      await wait(tester, 9500);
      await tester.tap(find.byKey(const Key('league-option-11')));
      await tester.pump();
      // Le verdict tarde : le chrono local atteint 0.
      await wait(tester, 700);
      expect(find.byKey(const Key('league-locked')), findsOneWidget);
      await tester.tap(find.byKey(const Key('league-option-21')));
      await tester.pump();
      expect(server.callsTo(answersPath), hasLength(1));
      expect(server.callsTo(finishPath), isEmpty);

      // +5 s confirmés : 5,5 s à l'envoi, 0,7 s plus tard → la partie reprend.
      server.release(answersPath);
      await settle(tester);
      expect(find.byKey(const Key('league-locked')), findsNothing);
      expect(find.text('5s'), findsOneWidget);
      expect(server.callsTo(finishPath), isEmpty);

      // Le serveur annonce la fin du temps : /finish.
      await wait(tester, 1000);
      await tester.tap(find.byKey(const Key('league-option-21')));
      for (int i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(server.callsTo(answersPath), hasLength(2));
      expect(server.callsTo(finishPath), hasLength(1));
      expect(find.text('+32 points de Ligue'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets(
        'ready réessayé après une coupure ; la 1re réponse part après lui',
        (tester) async {
      const String readyPath = '/v1/league/games/77/ready';
      int readyCalls = 0;
      server = FakeLeagueServer(<String, Object? Function(RequestOptions)>{
        '/v1/league/games': (_) => sharedGame(2),
        readyPath: (_) => readyCalls++ == 0
            ? networkDown
            : <String, dynamic>{'game_id': 77, 'remaining_ms': 9600},
        answersPath: (_) => verdict(correct: true, remainingMs: 14000),
        finishPath: (_) => finished,
      });
      await pumpGame(tester);
      for (int i = 0; i < 3; i++) {
        await wait(tester, 1000);
      }
      await tester.pump();
      expect(find.text('Question 1 ?'), findsOneWidget);

      // 1er essai de ready perdu : la réponse donnée aussitôt attend.
      await settle(tester);
      expect(server.callsTo(readyPath), hasLength(1));
      await tester.tap(find.byKey(const Key('league-option-11')));
      await tester.pump();
      expect(find.text('Question 2 ?'), findsOneWidget);
      expect(server.callsTo(answersPath), isEmpty);

      // Nouvel essai 400 ms plus tard, puis la réponse part.
      await wait(tester, 400);
      await settle(tester);
      expect(server.callsTo(readyPath), hasLength(2));
      expect(server.callsTo(answersPath), hasLength(1));
      expect(
        server.calls
            .where((call) => call.startsWith('POST '))
            .map((call) => call.split(' ')[1])
            .toList(),
        <String>['/v1/league/games', readyPath, readyPath, answersPath],
      );

      await tester.tap(find.byKey(const Key('league-option-21')));
      await settle(tester);
      expect(server.callsTo(finishPath), hasLength(1));
      await tester.pump(const Duration(seconds: 2));
    });

    Future<void> startShared(WidgetTester tester) async {
      await pumpGame(tester);
      for (int i = 0; i < 3; i++) {
        await wait(tester, 1000);
      }
      await tester.pump();
      await settle(tester);
    }

    Map<String, dynamic> readyAt10s(RequestOptions _) =>
        <String, dynamic>{'game_id': 77, 'remaining_ms': 10000};

    testWidgets(
        'Passer : la question revient à la fin, son temps est cumulé, aucun '
        'appel serveur', (tester) async {
      server = FakeLeagueServer(<String, Object? Function(RequestOptions)>{
        '/v1/league/games': (_) => helpedGame(3, hint: false),
        '/v1/league/games/77/ready': readyAt10s,
        answersPath: (_) => verdict(correct: true, remainingMs: 15000),
        finishPath: (_) => finished,
      });
      await startShared(tester);
      expect(find.text('Question 1 ?'), findsOneWidget);
      expect(find.byKey(const Key('league-hint')), findsNothing);

      await wait(tester, 1000);
      await tester.tap(find.byKey(const Key('league-skip')));
      await tester.pump();
      expect(find.text('Question 2 ?'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('league-verdict-0')),
          matching: find.byIcon(Icons.redo_rounded),
        ),
        findsOneWidget,
      );

      await wait(tester, 500);
      await tester.tap(find.byKey(const Key('league-option-21')));
      await settle(tester);
      await wait(tester, 700);
      await tester.tap(find.byKey(const Key('league-option-31')));
      await settle(tester);

      // Retour à la question passée ; dernière restante : plus de « Passer ».
      expect(find.text('Question 1 ?'), findsOneWidget);
      expect(
        tester
            .widget<OutlinedButton>(find.byKey(const Key('league-skip')))
            .onPressed,
        isNull,
      );
      await wait(tester, 300);
      await tester.tap(find.byKey(const Key('league-option-11')));
      for (int i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }

      final List<String> answers = server.callsTo(answersPath).toList();
      expect(
          answers.map((call) => bodyOf(call)['question_id']), <int>[2, 3, 1]);
      expect(answers.map(timeMsOf), <int>[500, 700, 1300]);
      expect(server.callsTo(finishPath), hasLength(1));
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets(
        'Indice : texte, solde, chrono en pause jusqu’à la réponse ; '
        'pas d’indice → bouton retiré ; badge dans le récap', (tester) async {
      server = FakeLeagueServer(<String, Object? Function(RequestOptions)>{
        '/v1/league/games': (_) => helpedGame(2, withHint: <int>{1, 2}),
        '/v1/league/games/77/ready': readyAt10s,
        hintPath(1): (_) => <String, dynamic>{
              'hint': 'Pense au sud',
              'cost': 30,
              'coins_balance': 70,
              'pause_seconds': 5,
            },
        hintPath(2): (_) => const ServerError(409, 'no_hint'),
        answersPath: (_) => verdict(correct: true, remainingMs: 14000),
        finishPath: (_) => <String, dynamic>{
              ...finished,
              'recap': <Object?>[
                <String, dynamic>{
                  ...(finished['recap'] as List<Object?>)[0]!
                      as Map<String, dynamic>,
                  'hint_used': true,
                },
              ],
            },
      });
      await startShared(tester);

      await wait(tester, 1000);
      await tester.tap(find.byKey(const Key('league-hint')));
      await settle(tester);
      expect(server.callsTo(hintPath(1)), hasLength(1));
      expect(find.text('Indice : Pense au sud'), findsOneWidget);
      expect(find.byKey(const Key('league-hint')), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(const Key('league-coins')),
          matching: find.text('70'),
        ),
        findsOneWidget,
      );
      expect(find.byKey(const Key('league-paused')), findsOneWidget);

      // 3 s de lecture : le chrono n'a pas bougé.
      await wait(tester, 3000);
      expect(find.text('9s'), findsOneWidget);
      server.hold(answersPath);
      await tester.tap(find.byKey(const Key('league-option-11')));
      await settle(tester);
      expect(find.byKey(const Key('league-paused')), findsNothing);
      expect(timeMsOf(server.callsTo(answersPath).single), 1000);

      // Question 2 : le serveur n'a pas d'indice, le bouton disparaît.
      await tester.tap(find.byKey(const Key('league-hint')));
      await settle(tester);
      expect(find.text('Pas d’indice pour cette question.'), findsOneWidget);
      expect(find.byKey(const Key('league-hint')), findsNothing);

      server.release(answersPath);
      await settle(tester);
      await tester.tap(find.byKey(const Key('league-option-21')));
      for (int i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(server.callsTo(finishPath), hasLength(1));
      expect(find.byKey(const Key('league-recap-hint-0'), skipOffstage: false),
          findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets(
        'solde envoyé au départ : affiché, achat refusé sans appel s’il ne '
        'suffit pas', (tester) async {
      server = FakeLeagueServer(<String, Object? Function(RequestOptions)>{
        '/v1/league/games': (_) => <String, dynamic>{
              ...helpedGame(1, withHint: <int>{1}),
              'coins_balance': 20,
            },
        '/v1/league/games/77/ready': readyAt10s,
        answersPath: (_) => verdict(correct: true, remainingMs: 14000),
        finishPath: (_) => finished,
      });
      await startShared(tester);
      expect(
        find.descendant(
          of: find.byKey(const Key('league-coins')),
          matching: find.text('20'),
        ),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('league-hint')));
      await settle(tester);
      expect(server.callsTo(hintPath(1)), isEmpty);
      expect(find.text(leagueNoCoinsMessage(30)), findsOneWidget);
      expect(find.byKey(const Key('league-paused')), findsNothing);

      await tester.tap(find.byKey(const Key('league-option-11')));
      await settle(tester);
      expect(server.callsTo(finishPath), hasLength(1));
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets(
        'carte gagnée : « Nouvelle carte ! » une seule fois, puis dans le '
        'résultat', (tester) async {
      final Map<String, dynamic> card = <String, dynamic>{
        'id': 4,
        'slug': 'felix-houphouet-boigny',
        'type': 'personality',
        'name': 'Félix Houphouët-Boigny',
        'rarity': 'epic',
        'image_url': null,
        'unlocked': true,
        'unlocked_at': '2026-12-09T10:00:00Z',
        'how_to_unlock': 'Termine ta 1re partie de Ligue.',
        'progress': null,
        'description': 'Premier président de la Côte d’Ivoire.',
        'fun_fact': 'Il est né à Yamoussoukro.',
      };
      server = FakeLeagueServer(<String, Object? Function(RequestOptions)>{
        '/v1/league/games': (_) => sharedGame(1),
        '/v1/league/games/77/ready': readyAt10s,
        answersPath: (_) => verdict(correct: true, remainingMs: 14000),
        finishPath: (_) => <String, dynamic>{
              ...finished,
              'unlocked_cards': <Object>[card],
            },
      });
      await startShared(tester);
      await tester.tap(find.byKey(const Key('league-option-11')));
      for (int i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }

      expect(find.byKey(const Key('new-card-dialog')), findsOneWidget);
      expect(find.text('Félix Houphouët-Boigny'), findsWidgets);
      expect(find.text('Il est né à Yamoussoukro.'), findsOneWidget);
      await tester.tap(find.byKey(const Key('new-card-continue')));
      for (int i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(find.byKey(const Key('new-card-dialog')), findsNothing);
      expect(find.byKey(const Key('league-new-card-4')), findsOneWidget);

      // Même carte renvoyée par un second /finish : déjà annoncée.
      expect(
        await takeUnannouncedCards(<CollectionCard>[
          CollectionCard.fromJson(card),
        ]),
        isEmpty,
      );
    });

    testWidgets(
        'collection v2 : objectif au 3-2-1, progression puis « Carte gagnée ! », '
        'récap et album complet', (tester) async {
      Map<String, dynamic> step(int current, {bool completed = false}) =>
          <String, dynamic>{
            'id': 2,
            'name': 'Cheick Cissé',
            'rarity': 'epic',
            'image_url': null,
            'current': current,
            'target': 10,
            'completed': completed,
          };
      int answers = 0;
      server = FakeLeagueServer(<String, Object? Function(RequestOptions)>{
        '/v1/league/games': (_) => <String, dynamic>{
              ...sharedGame(3),
              'next_card': <String, dynamic>{
                'id': 2,
                'slug': 'cheick-cisse',
                'type': 'personality',
                'name': 'Cheick Cissé',
                'rarity': 'epic',
                'image_url': null,
                'unlocked': false,
                'unlocked_at': null,
                'how_to_unlock': 'Réponds juste à 10 questions Sport.',
                'progress': <String, dynamic>{'current': 6, 'target': 10},
              },
            },
        '/v1/league/games/77/ready': readyAt10s,
        answersPath: (_) {
          answers++;
          return <String, dynamic>{
            ...verdict(correct: true, remainingMs: 14000),
            if (answers == 1) 'card': step(7),
            if (answers == 2) 'card': step(10, completed: true),
          };
        },
        finishPath: (_) => <String, dynamic>{
              ...finished,
              'rank_after': 4,
              'recap': <Object?>[
                <String, dynamic>{
                  ...(finished['recap'] as List<Object?>)[0]!
                      as Map<String, dynamic>,
                  'card': step(7),
                },
                <String, dynamic>{
                  ...(finished['recap'] as List<Object?>)[1]!
                      as Map<String, dynamic>,
                  'card': step(10, completed: true),
                },
                (finished['recap'] as List<Object?>)[2],
              ],
              'completed_albums': <Object>[
                <String, dynamic>{
                  'type': 'personality',
                  'name': 'Grandes figures',
                  'reward_coins': 200,
                },
              ],
            },
      });
      await pumpGame(tester);
      expect(find.byKey(const Key('league-objective')), findsOneWidget);
      expect(find.text('Objectif : Cheick Cissé 6/10'), findsOneWidget);
      for (int i = 0; i < 3; i++) {
        await wait(tester, 1000);
      }
      await tester.pump();
      await settle(tester);
      expect(find.byKey(const Key('league-objective')), findsNothing);

      await tester.tap(find.byKey(const Key('league-option-11')));
      await settle(tester);
      expect(find.byKey(const Key('league-card-progress')), findsOneWidget);
      expect(find.text('Cheick Cissé 7/10'), findsOneWidget);
      // La puce s'efface d'elle-même.
      await wait(tester, 2100);
      expect(find.byKey(const Key('league-card-progress')), findsNothing);

      await tester.tap(find.byKey(const Key('league-option-21')));
      await settle(tester);
      expect(find.byKey(const Key('league-card-won')), findsOneWidget);
      expect(find.text('Carte gagnée ! Cheick Cissé'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.byKey(const Key('league-option-31')));
      for (int i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(server.callsTo(finishPath), hasLength(1));
      expect(find.text('Album complet !'), findsOneWidget);
      expect(find.text('Grandes figures\n+200 pièces'), findsOneWidget);
      await tester.tap(find.byKey(const Key('celebration-continue')));
      for (int i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(find.text('Album complet !'), findsNothing);
      expect(find.byKey(const Key('league-recap-card-0'), skipOffstage: false),
          findsOneWidget);
      expect(
          find.text('Cheick Cissé 7/10', skipOffstage: false), findsOneWidget);
      expect(find.text('Carte gagnée : Cheick Cissé', skipOffstage: false),
          findsOneWidget);
      expect(find.byKey(const Key('league-recap-card-2'), skipOffstage: false),
          findsNothing);
      // La partie a changé le solde : accueil et profil se rechargent.
      expect(leagueVersion.value, greaterThan(0));
    });

    testWidgets(
        'réponse donnée pendant l’achat d’indice : elle part après lui, sans '
        'pause', (tester) async {
      server = FakeLeagueServer(<String, Object? Function(RequestOptions)>{
        '/v1/league/games': (_) => helpedGame(2, withHint: <int>{1}),
        '/v1/league/games/77/ready': readyAt10s,
        hintPath(1): (_) => <String, dynamic>{
              'hint': 'Pense au sud',
              'cost': 30,
              'coins_balance': 70,
              'pause_seconds': 5,
            },
        answersPath: (_) => verdict(correct: true, remainingMs: 14000),
        finishPath: (_) => finished,
      });
      await startShared(tester);

      server.hold(hintPath(1));
      await tester.tap(find.byKey(const Key('league-hint')));
      await settle(tester);
      await wait(tester, 400);
      await tester.tap(find.byKey(const Key('league-option-11')));
      await settle(tester);
      expect(find.text('Question 2 ?'), findsOneWidget);
      expect(server.callsTo(answersPath), isEmpty);

      server.release(hintPath(1));
      await settle(tester);
      expect(server.callsTo(answersPath), hasLength(1));
      expect(find.byKey(const Key('league-paused')), findsNothing);
      expect(
        server.calls
            .where((call) => call.startsWith('POST '))
            .map((call) => call.split(' ')[1])
            .toList(),
        <String>[
          '/v1/league/games',
          '/v1/league/games/77/ready',
          hintPath(1),
          answersPath,
        ],
      );

      await tester.tap(find.byKey(const Key('league-option-21')));
      await settle(tester);
      expect(server.callsTo(finishPath), hasLength(1));
      await tester.pump(const Duration(seconds: 2));
    });
  });
}
