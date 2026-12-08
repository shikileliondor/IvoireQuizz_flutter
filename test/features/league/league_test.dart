import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ivoire_quiz/core/config/app_features.dart';
import 'package:ivoire_quiz/core/router/app_router.dart';
import 'package:ivoire_quiz/features/account/guest_account.dart';
import 'package:ivoire_quiz/features/league/data/league_api.dart';
import 'package:ivoire_quiz/features/league/screens/league_game_screen.dart';
import 'package:ivoire_quiz/features/league/widgets/league_widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Faux serveur : chaque chemin rend `data` dans l'enveloppe habituelle.
LeagueApi fakeLeague(Map<String, Object> routes, {List<String>? calls}) =>
    LeagueApi(
      dio: ({String? authToken}) {
        final Dio dio = Dio(BaseOptions(baseUrl: 'https://test/api'));
        dio.interceptors.add(InterceptorsWrapper(onRequest: (o, handler) {
          calls?.add('${o.method} ${o.path} ${jsonEncode(o.data)}');
          final Object? data = routes[o.path];
          if (data == null) {
            handler.reject(DioException(
              requestOptions: o,
              type: DioExceptionType.connectionError,
            ));
            return;
          }
          handler.resolve(Response<dynamic>(
            requestOptions: o,
            statusCode: 200,
            data: <String, dynamic>{'success': true, 'data': data},
          ));
        }));
        return dio;
      },
    );

Map<String, dynamic> question(int id) => <String, dynamic>{
      'id': id,
      'text': 'Question $id ?',
      'image_url': null,
      'options': <Map<String, dynamic>>[
        <String, dynamic>{'id': id * 10 + 1, 'text': 'Réponse A$id'},
        <String, dynamic>{'id': id * 10 + 2, 'text': 'Réponse B$id'},
      ],
    };

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{
      'auth_token': 'jeton',
    });
    await GuestAccount.clear();
  });

  test('lit la situation du joueur et les zones du groupe', () {
    final LeagueState state = LeagueState.fromJson(<String, dynamic>{
      'division': <String, dynamic>{
        'key': 'silver',
        'name': 'Argent',
        'level': 2
      },
      'season': <String, dynamic>{'id': 12, 'ends_at': '2026-12-13T23:59:59Z'},
      'group': <String, dynamic>{
        'id': 3,
        'size': 30,
        'promotion_count': 2,
        'relegation_count': 1,
        'players': <Map<String, dynamic>>[
          for (int rank = 1; rank <= 5; rank++)
            <String, dynamic>{
              'user_id': rank,
              'pseudo': 'J$rank',
              'points': 100 - rank,
              'rank': rank,
              'is_me': rank == 3,
            },
        ],
      },
      'me': <String, dynamic>{'points': 97, 'rank': 3},
      'last_season_result': null,
    });

    expect(state.division.name, 'Argent');
    expect(state.myRank, 3);
    expect(state.group!.players.where((p) => p.isMe).single.pseudo, 'J3');
    expect(state.group!.zoneOf(2), LeagueZone.promotion);
    expect(state.group!.zoneOf(3), LeagueZone.safe);
    expect(state.group!.zoneOf(5), LeagueZone.relegation);
  });

  test('pas encore de groupe cette semaine', () {
    final LeagueState state = LeagueState.fromJson(<String, dynamic>{
      'division': <String, dynamic>{
        'key': 'bronze',
        'name': 'Bronze',
        'level': 1
      },
      'season': <String, dynamic>{'id': 12, 'ends_at': '2026-12-13T23:59:59Z'},
      'group': null,
      'me': null,
    });
    expect(state.group, isNull);
    expect(state.myRank, isNull);
  });

  test('temps restant et rangs en français', () {
    final DateTime now = DateTime.utc(2026, 12, 10, 12);
    expect(
        leagueEndsIn(DateTime.utc(2026, 12, 13, 16), now), 'fin dans 3 j 4 h');
    expect(leagueEndsIn(DateTime.utc(2026, 12, 10, 17), now), 'fin dans 5 h');
    expect(leagueEndsIn(DateTime.utc(2026, 12, 10, 12, 12), now),
        'fin dans 12 min');
    expect(leagueRank(1), '1er');
    expect(leagueRank(7), '7e');
  });

  test('invité ou Ligue masquée : pas d’accès', () async {
    await GuestAccount.set(true);
    expect(guestRedirect('/league'), '/save-account?reason=league');
    expect(guestRedirect('/league/play'), '/save-account?reason=league');
    await GuestAccount.set(false);
    expect(guestRedirect('/league'), isNull);

    await AppFeatures.load();
    expect(AppFeatures.leagueEnabled.value, isFalse);
    expect(campaignRedirect('/league/play'), '/home');
    AppFeatures.leagueEnabled.value = true;
    expect(campaignRedirect('/league/play'), isNull);
    AppFeatures.leagueEnabled.value = false;
  });

  testWidgets('carte d’accueil d’un invité : sauvegarde demandée',
      (tester) async {
    await GuestAccount.set(true);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: LeagueHomeCard(api: fakeLeague(const {}))),
    ));
    await tester.pump();
    expect(
        find.text('Sauvegarde ton compte pour jouer en Ligue'), findsOneWidget);
    expect(find.byKey(const Key('league-card-play')), findsNothing);
  });

  testWidgets('partie : réponses vérifiées par le serveur, score et rang',
      (tester) async {
    final List<String> calls = <String>[];
    final LeagueApi api = fakeLeague(<String, Object>{
      '/v1/league/games': <String, dynamic>{
        'game_id': 881,
        'seconds_per_question': 10,
        'questions': <Map<String, dynamic>>[question(1), question(2)],
      },
      '/v1/league/games/881/answers': <String, dynamic>{
        'is_correct': true,
        'correct_option_id': 11,
        'points_earned': 13,
      },
      '/v1/league/games/881/finish': <String, dynamic>{
        'correct_answers': 8,
        'total_questions': 10,
        'league_points': 95,
        'total_points': 315,
        'rank_before': 12,
        'rank_after': 7,
        'group_size': 30,
      },
    }, calls: calls);
    final GoRouter router = GoRouter(
      initialLocation: '/league/play',
      routes: <RouteBase>[
        GoRoute(
          path: '/league/play',
          builder: (_, __) => LeagueGameScreen(api: api),
        ),
      ],
    );
    // Laisse passer les appels (faux serveur) et le délai entre questions.
    Future<void> settle() async {
      for (int i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await settle();

    expect(find.text('Question 1 ?'), findsOneWidget);
    await tester.tap(find.byKey(const Key('league-option-11')));
    await settle();
    expect(find.text('Question 2 ?'), findsOneWidget);
    expect(find.text('13 pts'), findsOneWidget);

    await tester.tap(find.byKey(const Key('league-option-21')));
    await settle();

    expect(find.text('+95 points de Ligue'), findsOneWidget);
    expect(find.text('12e → 7e'), findsOneWidget);
    expect(find.byKey(const Key('league-replay')), findsOneWidget);
    expect(calls.first, 'POST /v1/league/games null');
    expect(
        calls[1],
        startsWith('POST /v1/league/games/881/answers '
            '{"question_id":1,"option_id":11,"time_ms":'));
    expect(calls, contains('POST /v1/league/games/881/finish null'));
  });
}
