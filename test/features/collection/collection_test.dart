import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ivoire_quiz/core/celebrations/celebrations.dart';
import 'package:ivoire_quiz/features/collection/data/collection_api.dart';
import 'package:ivoire_quiz/features/collection/screens/collection_screen.dart';
import 'package:ivoire_quiz/features/collection/widgets/new_card_announcement.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> wonCard() => <String, dynamic>{
      'id': 1,
      'slug': 'basilique-yamoussoukro',
      'type': 'monument',
      'name': 'Basilique Notre-Dame de la Paix',
      'rarity': 'legendary',
      'image_url': null,
      'unlocked': true,
      'unlocked_at': '2026-12-09T10:00:00Z',
      'how_to_unlock': 'Termine 5 parties de Ligue.',
      'progress': null,
      'description': 'Construite à Yamoussoukro entre 1985 et 1989.',
      'fun_fact': 'Sa coupole est l’une des plus hautes du monde.',
    };

Map<String, dynamic> lockedCard({
  required int id,
  required String type,
  Map<String, dynamic>? progress,
}) =>
    <String, dynamic>{
      'id': id,
      'slug': 'carte-$id',
      'type': type,
      'name': 'Carte $id',
      'rarity': id.isEven ? 'rare' : 'common',
      'image_url': null,
      'unlocked': false,
      'unlocked_at': null,
      'how_to_unlock': 'Réponds juste à 10 questions Sport en Ligue.',
      'progress': progress,
      'description': null,
      'fun_fact': null,
    };

Map<String, dynamic> album() => <String, dynamic>{
      'intro': 'Gagne des cartes en jouant en Ligue.',
      'unlocked_count': 1,
      'total': 10,
      'next_card': lockedCard(
          id: 2,
          type: 'personality',
          progress: <String, dynamic>{'current': 3, 'target': 10}),
      'cards': <Map<String, dynamic>>[
        wonCard(),
        lockedCard(
            id: 2,
            type: 'personality',
            progress: <String, dynamic>{'current': 3, 'target': 10}),
        lockedCard(id: 3, type: 'monument'),
      ],
    };

/// Album v2 : 3 albums de 10, dont un complet et un type ajouté côté serveur.
Map<String, dynamic> albumV2() => <String, dynamic>{
      ...album(),
      'unlocked_count': 11,
      'total': 30,
      'cards': <Map<String, dynamic>>[
        wonCard(),
        lockedCard(id: 2, type: personalityType),
        lockedCard(id: 5, type: traditionType),
      ],
      'albums': <Map<String, dynamic>>[
        <String, dynamic>{
          'type': personalityType,
          'name': 'Grandes figures',
          'unlocked_count': 10,
          'total': 10,
          'completed': true,
          'reward_coins': 200,
        },
        <String, dynamic>{
          'type': monumentType,
          'name': 'Lieux et monuments',
          'unlocked_count': 1,
          'total': 10,
          'completed': false,
          'reward_coins': 200,
        },
        <String, dynamic>{
          'type': traditionType,
          'name': 'Traditions',
          'unlocked_count': 0,
          'total': 10,
          'completed': false,
          'reward_coins': 0,
        },
      ],
    };

CollectionApi fakeApi(Object? Function() data) => CollectionApi(
      dio: ({String? authToken}) {
        final Dio dio = Dio(BaseOptions(baseUrl: 'https://test/api'));
        dio.interceptors.add(InterceptorsWrapper(onRequest: (request, handler) {
          expect(request.path, '/v1/collection');
          handler.resolve(Response<dynamic>(
            requestOptions: request,
            statusCode: 200,
            data: <String, dynamic>{'success': true, 'data': data()},
          ));
        }));
        return dio;
      },
    );

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{
      'auth_token': 'jeton',
    });
  });

  test('carte gagnée, carte verrouillée et album', () {
    final CollectionCard won = CollectionCard.fromJson(wonCard());
    expect(won.type, monumentType);
    expect(won.rarity, CardRarity.legendary);
    expect(won.unlocked, isTrue);
    expect(won.imageUrl, isNull);
    expect(won.funFact, contains('coupole'));

    final CollectionAlbum parsed = CollectionAlbum.fromJson(album());
    expect(parsed.unlockedCount, 1);
    expect(parsed.total, 10);
    expect(parsed.cards, hasLength(3));
    final CollectionCard locked = parsed.cards[1];
    expect(locked.unlocked, isFalse);
    expect(locked.description, isNull);
    expect(locked.progress!.current, 3);
    expect(locked.progress!.ratio, closeTo(0.3, 0.001));
    expect(parsed.nextCard!.id, 2);
  });

  test('une carte n’est annoncée qu’une fois, même si /finish la renvoie',
      () async {
    final List<CollectionCard> cards = <CollectionCard>[
      CollectionCard.fromJson(wonCard()),
    ];
    expect(await takeUnannouncedCards(cards), hasLength(1));
    expect(await takeUnannouncedCards(cards), isEmpty);
    expect(await takeUnannouncedCards(const <CollectionCard>[]), isEmpty);
  });

  testWidgets(
      'album : compteur, règle et progression des cartes verrouillées, '
      'filtre, histoire d’une carte gagnée', (tester) async {
    tester.view
      ..physicalSize = const Size(1080, 2340)
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: CollectionScreen(api: fakeApi(album)),
    ));
    await tester.pumpAndSettle();

    expect(find.text('1/10 cartes'), findsOneWidget);
    expect(find.text('Gagne des cartes en jouant en Ligue.'), findsOneWidget);
    expect(find.text('Réponds juste à 10 questions Sport en Ligue.'),
        findsNWidgets(2));
    expect(find.text('3/10'), findsOneWidget);
    expect(
        find.byKey(const Key('card-art-monument-legendary')), findsOneWidget);
    expect(find.byKey(const Key('card-art-locked-2')), findsOneWidget);

    // Sans `albums[]`, les filtres viennent des types des cartes.
    expect(find.text('Lieu ou monument'), findsOneWidget);
    await tester.tap(find.byKey(const Key('collection-filter-monument')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('collection-card-2')), findsNothing);
    expect(find.byKey(const Key('collection-card-3')), findsOneWidget);

    await tester.tap(find.byKey(const Key('collection-card-1')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('collection-card-sheet')), findsOneWidget);
    expect(find.text('Construite à Yamoussoukro entre 1985 et 1989.'),
        findsOneWidget);
    expect(find.text('Le savais-tu ?'), findsOneWidget);
    expect(find.text('Légendaire'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  test('v2 : albums, type inconnu, progression en jeu et album complet', () {
    final CollectionAlbum parsed = CollectionAlbum.fromJson(albumV2());
    expect(parsed.albums.map((CollectionAlbumInfo a) => a.type),
        <String>[personalityType, monumentType, traditionType]);
    expect(parsed.albums.first.completed, isTrue);
    expect(parsed.albums.first.rewardCoins, 200);
    expect(parsed.cards.last.type, traditionType);
    // Un type que l'application ne connaît pas reste lisible.
    final CollectionCard future = CollectionCard.fromJson(
        <String, dynamic>{...lockedCard(id: 9, type: 'cuisine')});
    expect(future.type, 'cuisine');

    final CardProgressUpdate? step = CardProgressUpdate.maybe(<String, dynamic>{
      'id': 2,
      'name': 'Cheick Cissé',
      'rarity': 'epic',
      'image_url': null,
      'current': 7,
      'target': 10,
      'completed': false,
    });
    expect(step!.label, 'Cheick Cissé 7/10');
    expect(step.rarity, CardRarity.epic);
    expect(step.completed, isFalse);
    expect(CardProgressUpdate.maybe(null), isNull);

    final List<CompletedAlbum> done = CompletedAlbum.listFrom(<Object?>[
      <String, dynamic>{
        'type': personalityType,
        'name': 'Grandes figures',
        'reward_coins': 200,
      },
      <String, dynamic>{'type': traditionType, 'name': 'Traditions'},
      <String, dynamic>{'type': 'vide', 'name': ''},
      'pas un album',
    ]);
    expect(done, hasLength(2));
    expect(done.first.announcement,
        'Album complet : Grandes figures ! +200 pièces');
    expect(done.last.announcement, 'Album complet : Traditions !');
    expect(CompletedAlbum.listFrom(null), isEmpty);
  });

  testWidgets('v2 : trois albums, récompense, filtre Traditions',
      (tester) async {
    tester.view
      ..physicalSize = const Size(1080, 2340)
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: CollectionScreen(api: fakeApi(albumV2)),
    ));
    await tester.pumpAndSettle();

    expect(find.text('11/30 cartes'), findsOneWidget);
    for (final String type in <String>[
      personalityType,
      monumentType,
      traditionType,
    ]) {
      expect(find.byKey(Key('collection-album-$type')), findsOneWidget);
      expect(find.byKey(Key('collection-filter-$type')), findsOneWidget);
    }
    expect(find.text('Complet · +200 pièces'), findsOneWidget);
    expect(find.text('1/10'), findsOneWidget);
    expect(find.text('Traditions'), findsWidgets);

    await tester.tap(find.byKey(const Key('collection-filter-tradition')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('collection-card-5')), findsOneWidget);
    expect(find.byKey(const Key('collection-card-1')), findsNothing);
    expect(find.byKey(const Key('collection-card-2')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('album complet : félicité une seule fois par partie',
      (tester) async {
    late BuildContext ctx;
    await tester.pumpWidget(MaterialApp(
      home: Builder(builder: (context) {
        ctx = context;
        return const SizedBox();
      }),
    ));
    const List<CompletedAlbum> albums = <CompletedAlbum>[
      CompletedAlbum(
          type: personalityType, name: 'Grandes figures', rewardCoins: 200),
    ];

    final Future<void> first =
        announceCompletedAlbums(ctx, gameId: 42, albums: albums);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Album complet !'), findsOneWidget);
    expect(find.text('Grandes figures\n+200 pièces'), findsOneWidget);
    await tester.tap(find.byKey(const Key('celebration-continue')));
    await tester.pump(const Duration(seconds: 1));
    await first;
    expect(find.text('Album complet !'), findsNothing);

    // /finish rejoué pour la même partie : rien de plus.
    await announceCompletedAlbums(ctx, gameId: 42, albums: albums);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Album complet !'), findsNothing);
    expect(Celebrations.busy.value, isFalse);
  });

  testWidgets('album lisible avec une grande taille de texte', (tester) async {
    tester.view
      ..physicalSize = const Size(1080, 2340)
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: MediaQuery(
        data: const MediaQueryData(
          size: Size(360, 780),
          textScaler: TextScaler.linear(1.3),
        ),
        child: CollectionScreen(api: fakeApi(album)),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('collection-card-2')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
