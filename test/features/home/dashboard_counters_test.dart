import 'package:flutter_test/flutter_test.dart';
import 'package:ivoire_quiz/features/home/utils/dashboard_counters.dart';

void main() {
  test('additionne les étoiles des niveaux sans compter les agrégats parents',
      () {
    final stars = totalCampaignStars(<String, dynamic>{
      'data': <String, dynamic>{
        'regions': <Map<String, dynamic>>[
          <String, dynamic>{
            'stars': 8,
            'cities': <Map<String, dynamic>>[
              <String, dynamic>{
                'stars': 5,
                'levels': <Map<String, dynamic>>[
                  <String, dynamic>{'id': 1, 'stars': 3},
                  <String, dynamic>{'id': 2, 'stars': 2},
                ],
              },
            ],
          },
        ],
      },
    });

    expect(stars, 5);
  });

  test('accepte les niveaux dans path_nodes', () {
    expect(
      totalCampaignStars(<String, dynamic>{
        'data': <String, dynamic>{
          'path_nodes': <Map<String, dynamic>>[
            <String, dynamic>{'type': 'level', 'level_id': 1, 'stars': 2},
            <String, dynamic>{'type': 'chest', 'stars': 3},
          ],
        },
      }),
      2,
    );
  });
}
