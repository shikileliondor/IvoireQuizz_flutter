import 'package:flutter_test/flutter_test.dart';
import 'package:ivoire_quiz/features/leaderboard/utils/leaderboard_page.dart';

void main() {
  test('lit le format historique data.leaderboard.data', () {
    final page = parseLeaderboardPage(<String, dynamic>{
      'data': <String, dynamic>{
        'leaderboard': <String, dynamic>{
          'data': <Map<String, dynamic>>[
            <String, dynamic>{
              'user': <String, dynamic>{'id': 1}
            },
          ],
          'current_page': 1,
          'last_page': 2,
        },
      },
    }, requestedPage: 1);

    expect(page.rows, hasLength(1));
    expect(page.currentPage, 1);
    expect(page.lastPage, 2);
  });

  test('liste vide (personne n’a de points) : rang du joueur gardé', () {
    final page = parseLeaderboardPage(<String, dynamic>{
      'success': true,
      'data': <String, dynamic>{
        'leaderboard': <String, dynamic>{
          'data': <Map<String, dynamic>>[],
          'current_page': 1,
          'last_page': 1,
        },
        'current_user_rank': 1,
        'weekly_points': 0,
      },
    }, requestedPage: 1);

    expect(page.rows, isEmpty);
    expect(page.lastPage, 1);
    expect(page.data['current_user_rank'], 1);
  });

  test('lit une pagination Laravel directement dans data', () {
    final page = parseLeaderboardPage(<String, dynamic>{
      'success': true,
      'data': <String, dynamic>{
        'data': <Map<String, dynamic>>[
          <String, dynamic>{'id': 2, 'name': 'Awa', 'total_score': 50},
        ],
        'current_page': 3,
        'last_page': 4,
      },
    }, requestedPage: 3);

    expect(page.rows.single['name'], 'Awa');
    expect(page.currentPage, 3);
    expect(page.lastPage, 4);
  });

  test('lit une liste users non paginée', () {
    final page = parseLeaderboardPage(<String, dynamic>{
      'data': <String, dynamic>{
        'users': <Map<String, dynamic>>[
          <String, dynamic>{'id': 3, 'name': 'Koffi'},
        ],
      },
    }, requestedPage: 1);

    expect(page.rows.single['id'], 3);
    expect(page.lastPage, 1);
  });

  test('lit le classement officiel V1 dans data.ranking', () {
    final page = parseLeaderboardPage(<String, dynamic>{
      'success': true,
      'data': <String, dynamic>{
        'league': <String, dynamic>{'name': 'Or'},
        'ranking': <Map<String, dynamic>>[
          <String, dynamic>{
            'rank': 1,
            'xp': 120,
            'user': <String, dynamic>{'id': 7, 'pseudo': 'Awa'},
          },
        ],
      },
    }, requestedPage: 1);

    expect(page.rows.single['rank'], 1);
    expect(page.rows.single['xp'], 120);
  });

  test('lit une pagination imbriquée dans data.items', () {
    final page = parseLeaderboardPage(<String, dynamic>{
      'data': <String, dynamic>{
        'items': <String, dynamic>{
          'data': <Map<String, dynamic>>[
            <String, dynamic>{'id': 8, 'points': 75},
          ],
          'current_page': 2,
          'last_page': 3,
        },
      },
    }, requestedPage: 2);

    expect(page.rows.single['points'], 75);
    expect(page.currentPage, 2);
    expect(page.lastPage, 3);
  });
}
