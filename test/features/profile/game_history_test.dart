import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ivoire_quiz/features/profile/screens/history_screen.dart';
import 'package:ivoire_quiz/features/profile/utils/game_history.dart';

/// `data` de `GET /v1/league/games`, tel que décrit par l'API.
const Map<String, dynamic> leagueData = <String, dynamic>{
  'games': <Map<String, dynamic>>[
    <String, dynamic>{
      'game_id': 12,
      'finished_at': '2026-12-09T12:00:01Z',
      'correct_answers': 4,
      'total_questions': 10,
      'league_points': 60,
      'total_points': 60,
      'rank_before': 3,
      'rank_after': 2,
      'group_size': 3,
    },
  ],
  'current_page': 1,
  'last_page': 1,
  'total': 1,
};

final List<Map<String, dynamic>> sessions = <Map<String, dynamic>>[
  <String, dynamic>{
    'id': 40,
    'category': <String, dynamic>{'name': 'Histoire'},
    'completed_at': '2026-12-09T15:30:00Z',
    'correct_answers': 7,
    'total_questions': 10,
    'total_score': 700,
  },
  <String, dynamic>{
    'id': 39,
    'mode': 'mixed',
    'completed_at': '2026-12-08T09:00:00Z',
    'correct_answers': 5,
    'total_questions': 10,
    'total_score': 500,
  },
];

void main() {
  test('les parties de Ligue sont lues et marquées comme telles', () {
    final games = parseLeagueGames(leagueData);
    expect(games, hasLength(1));
    expect(isLeagueHistoryEntry(games.single), isTrue);
    expect(games.single['game_id'], 12);
    expect(historyPoints(games.single), 60);
    expect(isLeagueHistoryEntry(sessions.first), isFalse);
  });

  test('réponse absente ou inattendue : aucune partie de Ligue', () {
    expect(parseLeagueGames(null), isEmpty);
    expect(parseLeagueGames(<String, dynamic>{'games': null}), isEmpty);
  });

  test('fusion triée par date, la plus récente en premier', () {
    final history = mergeGameHistory(sessions, parseLeagueGames(leagueData));
    expect(
      history.map((entry) => entry['id'] ?? 'ligue-${entry['game_id']}'),
      <Object>[40, 'ligue-12', 39],
    );
  });

  test('une entrée sans date passe à la fin, l’ordre reçu est gardé', () {
    final history = mergeGameHistory(
      <Map<String, dynamic>>[
        <String, dynamic>{'id': 1},
        ...sessions,
        <String, dynamic>{'id': 2},
      ],
      const <Map<String, dynamic>>[],
    );
    expect(history.map((entry) => entry['id']), <int>[40, 39, 1, 2]);
  });

  testWidgets('l’historique affiche « Ligue » avec ses points', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: HistoryScreen(
        sessions: mergeGameHistory(sessions, parseLeagueGames(leagueData)),
      ),
    ));

    expect(find.text('Ligue'), findsOneWidget);
    expect(find.text('60 pts'), findsOneWidget);
    expect(find.text('4/10 bonnes réponses · 2026-12-09'), findsOneWidget);
    expect(find.text('Histoire'), findsOneWidget);
  });
}
