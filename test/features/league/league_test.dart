import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ivoire_quiz/core/celebrations/celebrations.dart';
import 'package:ivoire_quiz/core/config/app_features.dart';
import 'package:ivoire_quiz/core/router/app_router.dart';
import 'package:ivoire_quiz/features/account/guest_account.dart';
import 'package:ivoire_quiz/features/collection/data/collection_api.dart';
import 'package:ivoire_quiz/features/league/data/league_api.dart';
import 'package:ivoire_quiz/features/league/screens/league_game_screen.dart';
import 'package:ivoire_quiz/features/league/screens/league_screen.dart';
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
    expect(guestRedirect('/home/league'), '/save-account?reason=league');
    await GuestAccount.set(false);
    expect(guestRedirect('/league'), isNull);

    await AppFeatures.load();
    expect(AppFeatures.leagueEnabled.value, isFalse);
    expect(campaignRedirect('/league/play'), '/home');
    expect(campaignRedirect('/home/league'), '/home');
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
  Map<String, dynamic> stateJson({required int myRank, int players = 30}) =>
      <String, dynamic>{
        'division': <String, dynamic>{'key': 'gold', 'name': 'Or', 'level': 3},
        'season': <String, dynamic>{
          'id': 12,
          'ends_at': DateTime.now()
              .add(const Duration(days: 3, hours: 4))
              .toUtc()
              .toIso8601String(),
        },
        'group': <String, dynamic>{
          'id': 3,
          'size': players,
          'promotion_count': 7,
          'relegation_count': 5,
          'players': <Map<String, dynamic>>[
            for (int rank = 1; rank <= players; rank++)
              <String, dynamic>{
                'user_id': rank,
                'pseudo': 'Joueur avec un pseudo long $rank',
                'points': 400 - rank * 10,
                'rank': rank,
                'is_me': rank == myRank,
              },
          ],
        },
        'me': <String, dynamic>{'points': 400 - myRank * 10, 'rank': myRank},
        'last_season_result': null,
      };

  test('objectif de la semaine selon la zone', () {
    expect(leagueGoalText(LeagueState.fromJson(stateJson(myRank: 2))),
        contains('zone de montée. Garde ta place'));
    // 7e = 330 pts ; le 12e a 280 pts : il lui manque 51 points.
    expect(leagueGoalText(LeagueState.fromJson(stateJson(myRank: 12))),
        'Encore 51 points pour entrer dans la zone de montée.');
    // 25e = 150 pts ; le 28e a 120 pts : 31 points pour en sortir.
    expect(leagueGoalText(LeagueState.fromJson(stateJson(myRank: 28))),
        'Zone de descente : encore 31 points pour te mettre à l’abri.');
  });

  testWidgets('page Ligue : bandeau, échelle, zones et Jouer, sans débordement',
      (tester) async {
    tester.view.physicalSize = const Size(360 * 3, 760 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: LeagueScreen(
        api: fakeLeague(<String, Object>{'/v1/league': stateJson(myRank: 12)}),
      ),
    ));
    for (int i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Ligue Or'), findsOneWidget);
    expect(find.text('12e'), findsOneWidget);
    expect(find.textContaining('Fin dans 3 j'), findsOneWidget);
    expect(find.byKey(const Key('league-goal')), findsOneWidget);
    expect(find.text('Diamant'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Zone de montée'), 300);
    expect(find.byKey(const Key('league-play')), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Toi'), 300);
    expect(find.text('Toi'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Zone de descente'), 300);
    // Laisse finir les apparitions animées des lignes.
    await tester.pump(const Duration(seconds: 1));
    expect(tester.takeException(), isNull);
  });
  Map<String, dynamic> card(String name, {bool unlocked = false}) =>
      <String, dynamic>{
        'id': name.length,
        'slug': name.toLowerCase(),
        'type': 'personality',
        'name': name,
        'rarity': 'rare',
        'image_url': null,
        'unlocked': unlocked,
        'unlocked_at': null,
        'how_to_unlock': '10 bonnes réponses en Musique',
        'progress':
            unlocked ? null : <String, dynamic>{'current': 6, 'target': 10},
        'description': unlocked ? 'Star du reggae ivoirien.' : null,
        'fun_fact': unlocked ? 'Il a chanté à Jérusalem.' : null,
      };

  test('collection : prochaine carte et cartes de fin de saison', () {
    final LeagueState state = LeagueState.fromJson(<String, dynamic>{
      ...stateJson(myRank: 3),
      'collection': <String, dynamic>{
        'unlocked_count': 1,
        'total': 10,
        'next_card': card('Alpha Blondy'),
      },
      'last_season_result': <String, dynamic>{
        'season_id': 11,
        'outcome': 'promoted',
        'to_division': <String, dynamic>{
          'key': 'gold',
          'name': 'Or',
          'level': 3
        },
        'rank': 1,
        'unlocked_cards': <Object>[card('Pont HKB', unlocked: true)],
        'completed_albums': <Object>[
          <String, dynamic>{
            'type': 'monument',
            'name': 'Monuments',
            'reward_coins': 500,
          },
          <String, dynamic>{
            'type': 'tradition',
            'name': 'Traditions et saveurs',
            'reward_coins': 0,
          },
        ],
      },
    });
    expect(state.collection!.unlockedCount, 1);
    expect(state.collection!.nextCard!.progress!.current, 6);
    final List<CollectionCard> won = state.lastSeasonResult!.unlockedCards;
    expect(won.single.name, 'Pont HKB');
    expect(
      state.lastSeasonResult!.completedAlbums.map((a) => a.announcement),
      <String>[
        'Album complet : Monuments ! +500 pièces',
        'Album complet : Traditions et saveurs !',
      ],
    );

    final Celebration one = leagueCardsCelebration(won)!;
    expect(one.title, 'Nouvelle carte : Pont HKB');
    expect(one.message, contains('Le savais-tu ? Il a chanté à Jérusalem.'));
    expect(
      leagueCardsCelebration(CollectionCard.listFrom(<Object>[
        card('A', unlocked: true),
        card('B', unlocked: true),
      ]))!
          .title,
      '2 nouvelles cartes !',
    );
    expect(leagueCardsCelebration(const <CollectionCard>[]), isNull);
    // Ancien serveur : pas de collection, pas de cartes.
    final LeagueState old = LeagueState.fromJson(stateJson(myRank: 3));
    expect(old.collection, isNull);
  });

  testWidgets('page Ligue : ligne « Prochaine carte », masquée sans carte',
      (tester) async {
    tester.view.physicalSize = const Size(360 * 3, 760 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    Future<void> open(Object? nextCard) async {
      await tester.pumpWidget(MaterialApp(
        home: LeagueScreen(
          key: UniqueKey(),
          api: fakeLeague(<String, Object>{
            '/v1/league': <String, dynamic>{
              ...stateJson(myRank: 12),
              'collection': <String, dynamic>{
                'unlocked_count': 1,
                'total': 10,
                'next_card': nextCard,
              },
            },
          }),
        ),
      ));
      for (int i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await open(card('Alpha Blondy'));
    expect(find.text('Prochaine carte'), findsOneWidget);
    expect(find.text('Alpha Blondy'), findsOneWidget);
    expect(find.text('10 bonnes réponses en Musique'), findsOneWidget);
    expect(find.text('1/10 cartes'), findsOneWidget);
    expect(find.text('6/10'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await open(null);
    expect(find.byKey(const Key('league-next-card')), findsNothing);
    await tester.pump(const Duration(seconds: 1));
  });
}
