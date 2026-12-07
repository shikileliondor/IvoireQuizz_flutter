import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/config/api_config.dart';
import 'data/offline_pack_service.dart';
import 'data/offline_queue_service.dart';
import 'data/offline_store.dart';
import 'domain/network_errors.dart';
import 'models/offline_game.dart';

/// Message affiché après un envoi : « 3 parties envoyées : +120 pièces,
/// +80 XP ».
String offlineSentMessage({
  required int count,
  required int coins,
  required int xp,
}) {
  final String parties =
      '$count partie${count > 1 ? 's' : ''} envoyée${count > 1 ? 's' : ''}';
  final gains = <String>[
    if (coins > 0) '+$coins pièce${coins > 1 ? 's' : ''}',
    if (xp > 0) '+$xp XP',
  ];
  return gains.isEmpty ? '$parties.' : '$parties : ${gains.join(', ')}';
}

/// Messages pour le joueur à la fin d'un envoi de la file.
List<String> offlineSyncMessages(OfflineSyncReport report) => <String>[
      if (report.sent + report.alreadySynced > 0)
        offlineSentMessage(
          count: report.sent + report.alreadySynced,
          coins: report.coins,
          xp: report.xp,
        ),
      ...report.rejected.map((rejection) => rejection.message),
    ];

class OfflineCoordinator implements OfflineGameUploader {
  OfflineCoordinator._() : store = const SharedPreferencesOfflineStore() {
    packs = OfflinePackService(store);
    queue = OfflineQueueService(store, this);
  }
  static final instance = OfflineCoordinator._();

  final OfflineStore store;
  late final OfflinePackService packs;
  late final OfflineQueueService queue;

  /// Pas de réseau, ou serveur injoignable.
  final isOffline = ValueNotifier<bool>(false);
  final pendingCount = ValueNotifier<int>(0);

  /// Le serveur a répondu `401` : la file attend la reconnexion du joueur.
  final sessionExpired = ValueNotifier<bool>(false);

  /// Messages à montrer au joueur ; l'écran principal les affiche puis vide
  /// la liste.
  final messages = ValueNotifier<List<String>>(const <String>[]);

  /// Change quand des parties ont été enregistrées par le serveur : l'accueil
  /// et le profil se rechargent pour suivre le solde, l'XP et la carte.
  final serverDataVersion = ValueNotifier<int>(0);

  StreamSubscription<List<ConnectivityResult>>? _subscription;
  bool _started = false;
  bool _hasNetwork = true;
  bool _serverUnreachable = false;
  Future<void>? _refreshing;
  Future<OfflineSyncReport>? _syncing;
  Timer? _retryTimer;
  int _failedAttempts = 0;

  /// Jeton avec lequel les paquets ont été téléchargés pour la dernière fois.
  String? _packsToken;

  /// Le téléphone a une connexion (Wi-Fi, données mobiles…), même si le
  /// serveur ne répond pas encore.
  bool get hasNetwork => _hasNetwork;

  /// Ouverture de l'app : écoute le réseau, envoie la file puis télécharge
  /// les paquets.
  Future<void> start() async {
    if (_started) return;
    _started = true;
    await _removeLegacyCache();
    pendingCount.value = await queue.count();
    _subscription =
        Connectivity().onConnectivityChanged.listen(_onConnectivity);
    _setNetwork(_networkIn(await Connectivity().checkConnectivity()));
    if (_hasNetwork) await _syncThenRefresh();
  }

  /// Après une connexion : reprend l'envoi gardé pendant la session expirée
  /// et télécharge les paquets du joueur connecté.
  Future<void> resume() async {
    if (!_started) return start();
    final token = await _token();
    if (token == null) return;
    if (!sessionExpired.value && token == _packsToken) return;
    if (_hasNetwork) await _syncThenRefresh();
  }

  Future<void> dispose() async {
    _retryTimer?.cancel();
    await _subscription?.cancel();
  }

  /// Avant une partie en ligne : envoie la file, une partie à la fois. Rend
  /// la main quand la file est vide ou après un échec d'envoi.
  Future<void> syncBeforeGame() async {
    if (await queue.count() == 0) return;
    final report = await _sync();
    if (report.removedAny && pendingCount.value == 0) {
      unawaited(refreshPacks());
    }
  }

  /// La partie en ligne a reçu `401` : la file attendra la reconnexion.
  void markSessionExpired() => sessionExpired.value = true;

  /// Déconnexion : la file et les paquets appartiennent au joueur.
  Future<void> clearUserData() async {
    _retryTimer?.cancel();
    _failedAttempts = 0;
    _packsToken = null;
    await queue.clear();
    await packs.clear();
    pendingCount.value = 0;
    sessionExpired.value = false;
    messages.value = const <String>[];
  }

  /// Retire les messages en attente et les rend.
  List<String> takeMessages() {
    final pending = messages.value;
    if (pending.isNotEmpty) messages.value = const <String>[];
    return pending;
  }

  Future<void> refreshPacks() =>
      _refreshing ??= _refreshPacks().whenComplete(() => _refreshing = null);

  Future<void> _refreshPacks() async {
    final token = await _token();
    if (token == null) return;
    final dio = ApiConfig.createDio(authToken: token);
    try {
      await packs.downloadQuizPack(dio);
      _setServerReachable(true);
      _failedAttempts = 0;
      _packsToken = token;
      // Tant que des parties attendent, la campagne gardée sur le téléphone
      // est plus récente que celle du serveur : on ne l'écrase pas.
      if (await queue.count() == 0) {
        await packs.downloadCurrentCampaignPack(dio);
      }
    } on DioException catch (error) {
      if (isNetworkFailure(error)) {
        _setServerReachable(false);
        _scheduleRetry();
      } else {
        _setServerReachable(true);
        if (error.response?.statusCode == 401 && pendingCount.value > 0) {
          sessionExpired.value = true;
        }
      }
    } catch (error) {
      debugPrint('[Hors ligne] paquets non mis à jour : $error');
    }
  }

  Future<OfflineGame> enqueueQuiz(
    Map<String, dynamic> payload, {
    String? label,
  }) =>
      _enqueue(OfflineGameKind.quiz, payload, label);

  Future<OfflineGame> enqueueCampaign(
    Map<String, dynamic> payload, {
    String? label,
  }) =>
      _enqueue(OfflineGameKind.campaign, payload, label);

  Future<OfflineGame> _enqueue(
    OfflineGameKind kind,
    Map<String, dynamic> payload,
    String? label,
  ) async {
    final game = await queue.enqueue(
      kind: kind,
      payload: payload,
      label: label,
    );
    pendingCount.value = await queue.count();
    // Le réseau est peut-être revenu pendant la partie.
    if (_hasNetwork && !_serverUnreachable) unawaited(_syncThenRefresh());
    return game;
  }

  @override
  Future<OfflineUploadResult> upload(OfflineGame game) async {
    final token = await _token();
    if (token == null) return const OfflineUploadResult(401);
    try {
      final response =
          await ApiConfig.createDio(authToken: token).post<dynamic>(
        game.kind == OfflineGameKind.campaign
            ? '/v1/offline/game-sessions'
            : '/sessions',
        data: game.toUploadBody(),
        options: Options(validateStatus: (_) => true),
      );
      _setServerReachable(true);
      final dynamic body = response.data;
      return OfflineUploadResult(
        response.statusCode ?? -1,
        body: body is Map ? Map<String, dynamic>.from(body) : const {},
      );
    } on DioException catch (error) {
      if (isNetworkFailure(error)) _setServerReachable(false);
      return const OfflineUploadResult(-1);
    }
  }

  Future<void> _onConnectivity(List<ConnectivityResult> results) async {
    final bool hadNetwork = _hasNetwork;
    _setNetwork(_networkIn(results));
    if (!_hasNetwork) {
      _retryTimer?.cancel();
      return;
    }
    // Retour du réseau : envoi de la file puis nouveaux paquets.
    if (!hadNetwork || _serverUnreachable) await _syncThenRefresh();
  }

  Future<void> _syncThenRefresh() async {
    final report = await _sync();
    if (report.unauthorized || report.retryLater) return;
    await refreshPacks();
  }

  /// Un seul envoi à la fois, et un seul message par envoi même si plusieurs
  /// écrans le demandent ensemble.
  Future<OfflineSyncReport> _sync() =>
      _syncing ??= _runSync().whenComplete(() => _syncing = null);

  Future<OfflineSyncReport> _runSync() async {
    _retryTimer?.cancel();
    final report = await queue.sync();
    pendingCount.value = await queue.count();
    if (report.unauthorized) {
      if (!sessionExpired.value) {
        _addMessages(<String>[
          'Session expirée : reconnecte-toi pour envoyer tes parties.',
        ]);
      }
      sessionExpired.value = true;
    } else if (report.removedAny || pendingCount.value == 0) {
      sessionExpired.value = false;
    }
    if (report.retryLater) {
      _scheduleRetry();
    } else if (report.removedAny) {
      _failedAttempts = 0;
    }
    if (report.sent + report.alreadySynced > 0) serverDataVersion.value++;
    _addMessages(offlineSyncMessages(report));
    return report;
  }

  /// Nouvel essai après 5 s, 30 s, puis toutes les 2 min tant que le
  /// téléphone a du réseau.
  void _scheduleRetry() {
    _retryTimer?.cancel();
    if (!_hasNetwork) return;
    _failedAttempts++;
    _retryTimer = Timer(offlineRetryDelay(_failedAttempts), () {
      unawaited(_syncThenRefresh());
    });
  }

  void _addMessages(List<String> added) {
    if (added.isEmpty) return;
    messages.value = <String>[...messages.value, ...added];
  }

  void _setNetwork(bool hasNetwork) {
    _hasNetwork = hasNetwork;
    if (!hasNetwork) _serverUnreachable = false;
    isOffline.value = !_hasNetwork || _serverUnreachable;
  }

  void _setServerReachable(bool reachable) {
    _serverUnreachable = !reachable;
    isOffline.value = !_hasNetwork || _serverUnreachable;
  }

  Future<String?> _token() async {
    final token = await const FlutterSecureStorage().read(key: 'auth_token');
    return token == null || token.isEmpty ? null : token;
  }

  /// Anciennes questions hors ligne gardées par écran (`quiz_cache_*`) et
  /// historique local jamais relu : remplacés par les paquets.
  Future<void> _removeLegacyCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      for (final key in prefs.getKeys().toList()) {
        if (key.startsWith('quiz_cache_') || key == 'offline_results') {
          await prefs.remove(key);
        }
      }
    } catch (error) {
      debugPrint('[Hors ligne] nettoyage impossible : $error');
    }
  }
}

bool _networkIn(List<ConnectivityResult> results) =>
    results.any((result) => result != ConnectivityResult.none);
