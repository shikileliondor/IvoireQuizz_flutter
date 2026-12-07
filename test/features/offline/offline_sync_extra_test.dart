import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ivoire_quiz/features/offline/data/offline_pack_service.dart';
import 'package:ivoire_quiz/features/offline/data/offline_queue_service.dart';
import 'package:ivoire_quiz/features/offline/data/offline_store.dart';
import 'package:ivoire_quiz/features/offline/models/offline_game.dart';
import 'package:ivoire_quiz/features/offline/offline_coordinator.dart';

void main() {
  test('played_at est envoyé en ISO 8601 avec le fuseau', () {
    final game = OfflineGame(
      clientId: 'id',
      kind: OfflineGameKind.quiz,
      playedAt: DateTime.utc(2026, 12, 7, 18, 42, 10),
      payload: const {'mode': 'category'},
      label: 'Lancement rapide',
    );
    final body = game.toUploadBody();
    expect(body['played_at'], '2026-12-07T18:42:10+00:00');
    expect(body['client_id'], 'id');
    expect(body.containsKey('label'), isFalse);
    final local = isoWithOffset(DateTime(2026, 12, 7, 18, 42, 10));
    expect(local, matches(RegExp(r'^2026-12-07T18:42:10[+-]\d\d:\d\d$')));
  });

  test('une partie ajoutée pendant un envoi n’est pas perdue', () async {
    final store = _MemoryStore();
    final gate = Completer<void>();
    final uploader = _GatedUploader(gate);
    final queue = OfflineQueueService(store, uploader);
    await queue.enqueue(
      kind: OfflineGameKind.quiz,
      payload: const {'order': 0},
      playedAt: DateTime.utc(2026, 12, 7, 10),
    );
    final running = queue.sync();
    await Future<void>.delayed(Duration.zero);
    await queue.enqueue(
      kind: OfflineGameKind.quiz,
      payload: const {'order': 1},
      playedAt: DateTime.utc(2026, 12, 7, 11),
    );
    uploader.nextStatus = 500;
    gate.complete();
    await running;
    final left = await store.readQueue();
    expect(left.map((g) => g.payload['order']), [1]);
  });

  test('200 retire la partie sans compter de récompense', () async {
    final store = _MemoryStore();
    final queue = OfflineQueueService(
      store,
      _FixedUploader(const OfflineUploadResult(200, body: {
        'data': {
          'rewards': {'coins': 50, 'xp': 20},
        },
      })),
    );
    await queue.enqueue(kind: OfflineGameKind.campaign, payload: const {});
    final report = await queue.sync();
    expect(await queue.count(), 0);
    expect(report.alreadySynced, 1);
    expect(report.coins, 0);
    expect(offlineSyncMessages(report), ['1 partie envoyée.']);
  });

  test('refus 422 : un message par partie avec la raison', () async {
    final store = _MemoryStore();
    final queue = OfflineQueueService(
      store,
      _FixedUploader(const OfflineUploadResult(422, body: {
        'errors': {'reason': 'level_locked'},
      })),
    );
    await queue.enqueue(
      kind: OfflineGameKind.campaign,
      payload: const {},
      label: 'Yopougon · Étape 2',
    );
    final report = await queue.sync();
    expect(report.rejected.single.message,
        '« Yopougon · Étape 2 » n’a pas pu être enregistrée (étape verrouillée).');
    expect(
      offlineRejectionReason(const {
        'errors': {
          'played_at': ['trop ancien'],
        },
      }),
      'too_old',
    );
  });

  test('message d’envoi et attente croissante', () {
    expect(
      offlineSentMessage(count: 3, coins: 120, xp: 80),
      '3 parties envoyées : +120 pièces, +80 XP',
    );
    expect(offlineRetryDelay(1), const Duration(seconds: 5));
    expect(offlineRetryDelay(2), const Duration(seconds: 30));
    expect(offlineRetryDelay(5), const Duration(minutes: 2));
  });

  group('paquets', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('offline_test'));
    tearDown(() => dir.deleteSync(recursive: true));

    test('chrono : temps du paquet ; quiz du jour : seulement à sa date',
        () async {
      final store = _MemoryStore();
      store.values[OfflinePackService.quizPackKey] = jsonEncode({
        'chrono_seconds': 7,
        'questions': [
          for (var i = 0; i < 12; i++) {'id': i, 'category_id': 1},
        ],
        'daily': {
          'date': '2026-12-07',
          'questions': [
            {'id': 99},
          ],
        },
      });
      final packs = OfflinePackService(store);
      final chrono = await packs.quickGame(mode: 'chrono');
      expect(chrono.questions, hasLength(10));
      expect(chrono.secondsPerQuestion, 7);
      final daily = await packs.quickGame(
        mode: 'daily',
        now: DateTime(2026, 12, 8),
      );
      expect(daily.questions, isEmpty);
      expect(daily.unavailableMessage, contains('quiz du jour'));
    });

    test('étape : images locales, sans vie ou verrouillée', () async {
      final image = File('${dir.path}/a.img')..writeAsStringSync('x');
      final store = _MemoryStore();
      Map<String, dynamic> pack(int lives) => {
            'city': {'name': 'Yopougon'},
            'lives': {'lives': lives, 'max_lives': 5},
            'cached_images': {'https://site/a.png': image.path},
            'levels': [
              {
                'id': 1,
                'title': 'Étape 1',
                'order': 1,
                'is_unlocked': true,
                'questions': [
                  {
                    'id': 10,
                    'image_url': 'https://site/a.png',
                    'answers': [
                      {'id': 1, 'text': 'A', 'is_correct': true},
                    ],
                  },
                ],
              },
              {'id': 2, 'order': 2, 'is_unlocked': false, 'questions': []},
            ],
          };
      store.values[OfflinePackService.campaignPackKey] = jsonEncode(pack(2));
      final packs = OfflinePackService(store);
      final ready =
          await packs.startOfflineLevel(levelId: 1, now: DateTime.now());
      final question = (ready.session!['questions'] as List).single as Map;
      expect(question['local_image_path'], image.path);
      expect((ready.session!['level'] as Map)['name'], 'Étape 1');
      final locked =
          await packs.startOfflineLevel(levelId: 2, now: DateTime.now());
      expect(locked.block, OfflineLevelBlock.locked);
      store.values[OfflinePackService.campaignPackKey] = jsonEncode(pack(0));
      final noLives =
          await packs.startOfflineLevel(levelId: 1, now: DateTime.now());
      expect(noLives.block, OfflineLevelBlock.noLives);
      image.deleteSync();
      store.values[OfflinePackService.campaignPackKey] = jsonEncode(pack(2));
      final missing =
          await packs.startOfflineLevel(levelId: 1, now: DateTime.now());
      expect(missing.block, OfflineLevelBlock.imagesMissing);
    });
  });
}

class _MemoryStore implements OfflineStore {
  List<OfflineGame> games = [];
  final values = <String, String>{};
  @override
  Future<List<OfflineGame>> readQueue() async => List.of(games);
  @override
  Future<void> writeQueue(List<OfflineGame> value) async =>
      games = List.of(value);
  @override
  Future<String?> readString(String key) async => values[key];
  @override
  Future<void> remove(String key) async => values.remove(key);
  @override
  Future<void> writeString(String key, String value) async =>
      values[key] = value;
}

class _GatedUploader implements OfflineGameUploader {
  _GatedUploader(this.gate);
  final Completer<void> gate;
  int nextStatus = 201;
  var first = true;
  @override
  Future<OfflineUploadResult> upload(OfflineGame game) async {
    if (first) {
      first = false;
      await gate.future;
      return const OfflineUploadResult(201);
    }
    return OfflineUploadResult(nextStatus);
  }
}

class _FixedUploader implements OfflineGameUploader {
  _FixedUploader(this.result);
  final OfflineUploadResult result;
  @override
  Future<OfflineUploadResult> upload(OfflineGame game) async => result;
}
