import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/offline_game.dart';

abstract interface class OfflineStore {
  Future<List<OfflineGame>> readQueue();
  Future<void> writeQueue(List<OfflineGame> games);
  Future<String?> readString(String key);
  Future<void> writeString(String key, String value);
  Future<void> remove(String key);
}

class SharedPreferencesOfflineStore implements OfflineStore {
  const SharedPreferencesOfflineStore();
  static const queueKey = 'offline_game_queue_v1';

  Future<SharedPreferences> get _prefs => SharedPreferences.getInstance();

  @override
  Future<List<OfflineGame>> readQueue() async {
    final raw = (await _prefs).getString(queueKey);
    if (raw == null) return <OfflineGame>[];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return <OfflineGame>[];
      final games = decoded
          .whereType<Map>()
          .map((item) => OfflineGame.fromJson(Map<String, dynamic>.from(item)))
          .toList();
      games.sort((a, b) => a.playedAt.compareTo(b.playedAt));
      return games;
    } on FormatException {
      return <OfflineGame>[];
    }
  }

  @override
  Future<void> writeQueue(List<OfflineGame> games) async {
    final ordered = List<OfflineGame>.of(games)
      ..sort((a, b) => a.playedAt.compareTo(b.playedAt));
    await (await _prefs).setString(
        queueKey, jsonEncode(ordered.map((e) => e.toJson()).toList()));
  }

  @override
  Future<String?> readString(String key) async => (await _prefs).getString(key);

  @override
  Future<void> writeString(String key, String value) async {
    await (await _prefs).setString(key, value);
  }

  @override
  Future<void> remove(String key) async => (await _prefs).remove(key);
}
