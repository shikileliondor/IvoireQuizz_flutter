import 'dart:async';
import 'dart:math';

import '../../result/models/result_rewards.dart';
import '../models/offline_game.dart';
import 'offline_store.dart';

enum OfflineSyncDecision { remove, retry, unauthorized }

class OfflineUploadResult {
  /// [statusCode] vaut -1 quand le serveur n'a pas répondu (réseau, délai).
  const OfflineUploadResult(this.statusCode, {this.body = const {}});
  final int statusCode;

  /// Réponse complète du serveur (`success`, `message`, `data`, `errors`).
  final Map<String, dynamic> body;

  Map<String, dynamic> get data {
    final dynamic raw = body['data'];
    return raw is Map ? Map<String, dynamic>.from(raw) : body;
  }

  OfflineSyncDecision get decision {
    if (statusCode == 200 || statusCode == 201 || statusCode == 422) {
      return OfflineSyncDecision.remove;
    }
    if (statusCode == 401) return OfflineSyncDecision.unauthorized;
    return OfflineSyncDecision.retry;
  }
}

abstract interface class OfflineGameUploader {
  Future<OfflineUploadResult> upload(OfflineGame game);
}

/// Une partie refusée (`422`) et la raison donnée par le serveur.
class OfflineRejection {
  const OfflineRejection(this.game, this.reason, {this.serverMessage});
  final OfflineGame game;

  /// `level_locked`, `no_lives`, `invalid_game`, `too_old` (partie de plus de
  /// 7 jours) ou `unknown`.
  final String reason;
  final String? serverMessage;

  /// Message court pour le joueur, en français.
  String get message {
    final String name = game.label ??
        (game.kind == OfflineGameKind.campaign
            ? 'Étape de campagne'
            : 'Partie hors ligne');
    final String? why = switch (reason) {
      'level_locked' => 'étape verrouillée',
      'no_lives' => 'plus de vie',
      'invalid_game' => 'partie invalide',
      'too_old' => 'partie de plus de 7 jours',
      _ => serverMessage,
    };
    return why == null || why.isEmpty
        ? '« $name » n’a pas pu être enregistrée.'
        : '« $name » n’a pas pu être enregistrée ($why).';
  }
}

/// Raison d'un refus `422`. Le serveur la donne dans `errors.reason` ; une
/// erreur de validation sur `played_at` veut dire que la partie est trop
/// ancienne.
String offlineRejectionReason(Map<String, dynamic> body) {
  final dynamic errors = body['errors'];
  if (errors is Map) {
    final dynamic reason = errors['reason'];
    if (reason is String && reason.isNotEmpty) return reason;
    if (reason is List && reason.isNotEmpty) return reason.first.toString();
    if (errors.containsKey('played_at')) return 'too_old';
  }
  return 'unknown';
}

class OfflineSyncReport {
  const OfflineSyncReport({
    this.sent = 0,
    this.alreadySynced = 0,
    this.rejected = const [],
    this.coins = 0,
    this.xp = 0,
    this.unauthorized = false,
    this.retryLater = false,
  });

  /// Parties enregistrées par cet envoi (`201`).
  final int sent;

  /// Parties que le serveur avait déjà reçues (`200`) : rien n'est repayé.
  final int alreadySynced;
  final List<OfflineRejection> rejected;
  final int coins;
  final int xp;

  /// `401` : la file est gardée jusqu'à la reconnexion.
  final bool unauthorized;

  /// Réseau, délai, `429` ou `5xx` : la file est gardée pour un nouvel essai.
  final bool retryLater;

  bool get removedAny => sent + alreadySynced + rejected.length > 0;
}

/// Attente avant un nouvel essai d'envoi : 5 s, 30 s, puis 2 min.
Duration offlineRetryDelay(int failedAttempts) {
  if (failedAttempts <= 1) return const Duration(seconds: 5);
  if (failedAttempts == 2) return const Duration(seconds: 30);
  return const Duration(minutes: 2);
}

class OfflineQueueService {
  OfflineQueueService(this.store, this.uploader, {Random? random})
      : _random = random ?? Random.secure();
  final OfflineStore store;
  final OfflineGameUploader uploader;
  final Random _random;
  Future<OfflineSyncReport>? _running;

  /// Les lectures-écritures de la file passent l'une après l'autre : une partie
  /// ajoutée pendant un envoi n'est jamais écrasée.
  Future<void> _tail = Future<void>.value();

  Future<T> _serialized<T>(Future<T> Function() action) {
    final Future<T> result = _tail.then((_) => action());
    _tail = result.then<void>((_) {}, onError: (_) {});
    return result;
  }

  Future<int> count() async => (await store.readQueue()).length;

  Future<OfflineGame> enqueue({
    required OfflineGameKind kind,
    required Map<String, dynamic> payload,
    DateTime? playedAt,
    String? label,
  }) {
    final game = OfflineGame(
      clientId: _uuidV4(_random),
      kind: kind,
      playedAt: playedAt ?? DateTime.now(),
      payload: Map<String, dynamic>.from(payload),
      label: label,
    );
    return _serialized(() async {
      final queue = await store.readQueue();
      queue.add(game);
      await store.writeQueue(queue);
      return game;
    });
  }

  Future<void> clear() => _serialized(() => store.writeQueue(<OfflineGame>[]));

  /// Un seul envoi à la fois : un second appel reçoit l'envoi en cours.
  Future<OfflineSyncReport> sync() => _running ??= _sync().whenComplete(() {
        _running = null;
      });

  Future<OfflineSyncReport> _sync() async {
    var sent = 0;
    var alreadySynced = 0;
    var coins = 0;
    var xp = 0;
    var unauthorized = false;
    var retryLater = false;
    final rejected = <OfflineRejection>[];
    while (true) {
      final queue = await _serialized(store.readQueue);
      if (queue.isEmpty) break;
      final game = queue.first;
      OfflineUploadResult response;
      try {
        response = await uploader.upload(game);
      } catch (_) {
        response = const OfflineUploadResult(-1);
      }
      if (response.decision == OfflineSyncDecision.retry) {
        retryLater = true;
        break;
      }
      if (response.decision == OfflineSyncDecision.unauthorized) {
        unauthorized = true;
        break;
      }
      await _serialized(() async {
        final current = await store.readQueue();
        current.removeWhere((item) => item.clientId == game.clientId);
        await store.writeQueue(current);
      });
      if (response.statusCode == 422) {
        final dynamic message = response.body['message'];
        rejected.add(OfflineRejection(
          game,
          offlineRejectionReason(response.body),
          serverMessage: message is String ? message : null,
        ));
      } else if (response.statusCode == 200) {
        alreadySynced++;
      } else {
        sent++;
        final rewards = ResultRewards.fromResultData(response.data);
        coins += rewards.coins;
        xp += rewards.xp;
      }
    }
    return OfflineSyncReport(
      sent: sent,
      alreadySynced: alreadySynced,
      rejected: rejected,
      coins: coins,
      xp: xp,
      unauthorized: unauthorized,
      retryLater: retryLater,
    );
  }
}

String _uuidV4(Random random) {
  final bytes = List<int>.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  final h = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-'
      '${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
}
