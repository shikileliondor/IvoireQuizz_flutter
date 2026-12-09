import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ivoire_quiz/core/celebrations/celebrations.dart';
import 'package:ivoire_quiz/core/notifications/push_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  test('niveau : rien au premier relevé, félicite seulement quand il monte',
      () async {
    expect(await levelUpCelebration(userId: 7, level: 3), isNull);
    expect(await levelUpCelebration(userId: 7, level: 3), isNull);
    final Celebration? up = await levelUpCelebration(userId: 7, level: 4);
    expect(up?.title, 'Niveau 4 !');
    expect(up?.size, CelebrationSize.big);
    // Un autre compte sur le même téléphone repart de zéro.
    expect(await levelUpCelebration(userId: 8, level: 9), isNull);
    expect(await levelUpCelebration(userId: null, level: 5), isNull);
  });

  test('fin de partie : badge, ville et série lus dans la réponse', () {
    final List<Celebration> items = celebrationsFromResult(<String, dynamic>{
      'unlocked_badges': <Object>[
        <String, dynamic>{'name': 'Curieux', 'description': '10 parties'},
      ],
      'city_completed': <String, dynamic>{
        'name': 'Bouaké',
        'next_city_name': 'Yamoussoukro',
      },
      'streak': <String, dynamic>{'current': 5, 'extended_today': true},
    });
    expect(items, hasLength(3));
    expect(
      celebrationsFromResult(<String, dynamic>{
        'unlocked_badges': <Object>[
          <String, dynamic>{'id': 'collector', 'name': 'Collectionneur'},
        ],
      }).single.icon,
      Icons.collections_bookmark_rounded,
    );
    expect(celebrationsFromResult(<String, dynamic>{}), isEmpty);
    expect(
      celebrationsFromResult(<String, dynamic>{
        'streak': <String, dynamic>{'current': 1, 'extended_today': true},
      }),
      isEmpty,
    );
  });

  testWidgets('deux fenêtres au plus, la plus importante d’abord',
      (tester) async {
    late BuildContext ctx;
    await tester.pumpWidget(MaterialApp(
      home: Builder(builder: (context) {
        ctx = context;
        return const SizedBox();
      }),
    ));
    final Future<void> shown = Celebrations.show(ctx, const <Celebration>[
      Celebration(title: 'Petit', priority: 1),
      Celebration(title: 'Grand', priority: 9, size: CelebrationSize.big),
      Celebration(title: 'Moyen', priority: 5),
    ]);
    await tester.pump(const Duration(seconds: 1));
    expect(Celebrations.busy.value, isTrue);
    expect(find.text('Grand'), findsOneWidget);
    await tester.tap(find.byKey(const Key('celebration-continue')));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Moyen'), findsOneWidget);
    await tester.tap(find.byKey(const Key('celebration-continue')));
    await tester.pump(const Duration(seconds: 1));
    await shown;
    expect(find.text('Petit'), findsNothing);
    expect(Celebrations.busy.value, isFalse);
  });

  test('notifications Ligue et série', () {
    expect(
      PushNotifications.targetForData(
          <String, dynamic>{'type': 'league_season_ending'}),
      '/home/league',
    );
    expect(
      PushNotifications.targetForData(
          <String, dynamic>{'type': 'league_season_result'}),
      '/home/league',
    );
    expect(
      PushNotifications.targetForData(
          <String, dynamic>{'type': 'streak_at_risk'}),
      '/home',
    );
    expect(PushNotifications.isPlayingLocation('/league/play'), isTrue);
    expect(PushNotifications.isPlayingLocation('/league'), isFalse);
  });
}
