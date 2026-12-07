import 'package:flutter_test/flutter_test.dart';
import 'package:ivoire_quiz/features/offline/data/offline_queue_service.dart';
import 'package:ivoire_quiz/features/offline/data/offline_store.dart';
import 'package:ivoire_quiz/features/offline/models/offline_game.dart';

void main() {
  test('envoie dans l’ordre et retire 200, 201 et 422', () async {
    final store = _MemoryStore();
    final uploader = _Uploader([200, 201, 422]);
    final queue = OfflineQueueService(store, uploader);
    for (var i = 0; i < 3; i++) {
      await queue.enqueue(
        kind: OfflineGameKind.quiz,
        payload: {'order': i},
        playedAt: DateTime.utc(2026, 12, 7, 10, i),
      );
    }
    final report = await queue.sync();
    expect(uploader.orders, [0, 1, 2]);
    expect(await queue.count(), 0);
    expect(report.sent, 1);
    expect(report.alreadySynced, 1);
    expect(report.rejected, hasLength(1));
  });

  test('conserve sur 5xx puis réessaie avec le même client_id', () async {
    final store = _MemoryStore();
    final uploader = _Uploader([500, 201]);
    final queue = OfflineQueueService(store, uploader);
    final game = await queue.enqueue(
      kind: OfflineGameKind.campaign,
      payload: {'order': 1},
    );
    await queue.sync();
    expect(await queue.count(), 1);
    await queue.sync();
    expect(await queue.count(), 0);
    expect(uploader.clientIds, [game.clientId, game.clientId]);
  });

  test('conserve sur 401', () async {
    final store = _MemoryStore();
    final queue = OfflineQueueService(store, _Uploader([401]));
    await queue.enqueue(kind: OfflineGameKind.quiz, payload: {'order': 0});
    final report = await queue.sync();
    expect(report.unauthorized, isTrue);
    expect(await queue.count(), 1);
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

class _Uploader implements OfflineGameUploader {
  _Uploader(this.statuses);
  final List<int> statuses;
  final orders = <int>[];
  final clientIds = <String>[];
  var index = 0;
  @override
  Future<OfflineUploadResult> upload(OfflineGame game) async {
    orders.add(game.payload['order'] as int);
    clientIds.add(game.clientId);
    return OfflineUploadResult(statuses[index++]);
  }
}
