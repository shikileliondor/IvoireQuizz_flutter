import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../../core/config/api_config.dart';
import '../../auth/data/guest_auth_service.dart' show DioFactory;
import '../../collection/data/collection_api.dart'
    show CardProgressUpdate, CollectionCard, CompletedAlbum;
import '../../quiz/models/quiz_runtime.dart' show QuizHelperConfig;

Dio _defaultDio({String? authToken}) =>
    ApiConfig.createDio(authToken: authToken);

/// Change après chaque partie de Ligue : la carte de l'accueil se recharge.
final ValueNotifier<int> leagueVersion = ValueNotifier<int>(0);

int _int(Object? value) => value is num ? value.toInt() : 0;
int? _intOrNull(Object? value) => value is num ? value.toInt() : null;
Map<String, dynamic> _map(Object? value) =>
    value is Map ? Map<String, dynamic>.from(value) : <String, dynamic>{};

class LeagueDivision {
  const LeagueDivision({
    required this.key,
    required this.name,
    required this.level,
  });

  factory LeagueDivision.fromJson(Object? json) {
    final Map<String, dynamic> map = _map(json);
    return LeagueDivision(
      key: map['key']?.toString() ?? 'bronze',
      name: map['name']?.toString() ?? 'Bronze',
      level: _intOrNull(map['level']) ?? 1,
    );
  }

  final String key;
  final String name;

  /// 1 = Bronze … 4 = Diamant.
  final int level;
}

class LeaguePlayer {
  const LeaguePlayer({
    required this.userId,
    required this.pseudo,
    required this.points,
    required this.rank,
    required this.isMe,
  });

  factory LeaguePlayer.fromJson(Object? json) {
    final Map<String, dynamic> map = _map(json);
    return LeaguePlayer(
      userId: _int(map['user_id']),
      pseudo: map['pseudo']?.toString() ?? 'Joueur',
      points: _int(map['points']),
      rank: _int(map['rank']),
      isMe: map['is_me'] == true,
    );
  }

  final int userId;
  final String pseudo;
  final int points;
  final int rank;
  final bool isMe;
}

enum LeagueZone { promotion, safe, relegation }

class LeagueGroup {
  const LeagueGroup({
    required this.size,
    required this.promotionCount,
    required this.relegationCount,
    required this.players,
  });

  factory LeagueGroup.fromJson(Object? json) {
    final Map<String, dynamic> map = _map(json);
    final Object? players = map['players'];
    return LeagueGroup(
      size: _int(map['size']),
      promotionCount: _int(map['promotion_count']),
      relegationCount: _int(map['relegation_count']),
      players: players is List
          ? players.map(LeaguePlayer.fromJson).toList()
          : const <LeaguePlayer>[],
    );
  }

  final int size;
  final int promotionCount;
  final int relegationCount;
  final List<LeaguePlayer> players;

  /// Zone d'un rang : les premiers montent, les derniers descendent.
  LeagueZone zoneOf(int rank) {
    if (rank <= promotionCount) return LeagueZone.promotion;
    if (rank > players.length - relegationCount) return LeagueZone.relegation;
    return LeagueZone.safe;
  }
}

enum LeagueOutcome { promoted, stayed, relegated }

/// `data.collection` de `GET /v1/league`.
class LeagueCollection {
  const LeagueCollection({
    required this.unlockedCount,
    required this.total,
    this.nextCard,
  });

  factory LeagueCollection.fromJson(Object? json) {
    final Map<String, dynamic> map = _map(json);
    return LeagueCollection(
      unlockedCount: _int(map['unlocked_count']),
      total: _int(map['total']),
      nextCard: map['next_card'] is Map
          ? CollectionCard.fromJson(map['next_card'])
          : null,
    );
  }

  final int unlockedCount;
  final int total;

  /// `null` quand toutes les cartes sont gagnées.
  final CollectionCard? nextCard;
}

class LeagueSeasonResult {
  const LeagueSeasonResult({
    required this.seasonId,
    required this.outcome,
    required this.toDivision,
    required this.rank,
    this.unlockedCards = const <CollectionCard>[],
    this.completedAlbums = const <CompletedAlbum>[],
  });

  factory LeagueSeasonResult.fromJson(Object? json) {
    final Map<String, dynamic> map = _map(json);
    return LeagueSeasonResult(
      seasonId: _int(map['season_id']),
      outcome: switch (map['outcome']) {
        'promoted' => LeagueOutcome.promoted,
        'relegated' => LeagueOutcome.relegated,
        _ => LeagueOutcome.stayed,
      },
      toDivision: LeagueDivision.fromJson(map['to_division']),
      rank: _int(map['rank']),
      unlockedCards: CollectionCard.listFrom(map['unlocked_cards']),
      completedAlbums: CompletedAlbum.listFrom(map['completed_albums']),
    );
  }

  final int seasonId;
  final LeagueOutcome outcome;
  final LeagueDivision toDivision;
  final int rank;

  /// Cartes gagnées à cette fin de saison (montée, 1re place).
  final List<CollectionCard> unlockedCards;

  /// Albums complétés par ces cartes (avec leur prime en pièces).
  final List<CompletedAlbum> completedAlbums;
}

/// Réponse de `GET /v1/league`.
class LeagueState {
  const LeagueState({
    required this.division,
    required this.endsAt,
    this.group,
    this.myPoints,
    this.myRank,
    this.lastSeasonResult,
    this.collection,
  });

  factory LeagueState.fromJson(Object? json) {
    final Map<String, dynamic> data = _map(json);
    final Map<String, dynamic> season = _map(data['season']);
    final Map<String, dynamic>? me =
        data['me'] is Map ? _map(data['me']) : null;
    return LeagueState(
      division: LeagueDivision.fromJson(data['division']),
      endsAt: DateTime.tryParse(season['ends_at']?.toString() ?? ''),
      group: data['group'] is Map ? LeagueGroup.fromJson(data['group']) : null,
      myPoints: me == null ? null : _int(me['points']),
      myRank: me == null ? null : _int(me['rank']),
      lastSeasonResult: data['last_season_result'] is Map
          ? LeagueSeasonResult.fromJson(data['last_season_result'])
          : null,
      collection: data['collection'] is Map
          ? LeagueCollection.fromJson(data['collection'])
          : null,
    );
  }

  final LeagueDivision division;
  final DateTime? endsAt;

  /// `null` tant que le joueur n'a pas joué cette semaine.
  final LeagueGroup? group;
  final int? myPoints;
  final int? myRank;
  final LeagueSeasonResult? lastSeasonResult;

  /// Cartes gagnées en Ligue ; `null` si le serveur ne l'envoie pas.
  final LeagueCollection? collection;
}

class LeagueOption {
  const LeagueOption(this.id, this.text);
  final int id;
  final String text;
}

class LeagueQuestion {
  const LeagueQuestion({
    required this.id,
    required this.text,
    required this.options,
    this.imageUrl,
    this.hasHint = false,
  });

  factory LeagueQuestion.fromJson(Object? json) {
    final Map<String, dynamic> map = _map(json);
    final Object? options = map['options'];
    final String image = map['image_url']?.toString() ?? '';
    return LeagueQuestion(
      id: _int(map['id']),
      text: map['text']?.toString() ?? '',
      imageUrl: image.isEmpty ? null : image,
      hasHint: map['has_hint'] == true,
      options: options is List
          ? options.map((Object? option) {
              final Map<String, dynamic> o = _map(option);
              return LeagueOption(_int(o['id']), o['text']?.toString() ?? '');
            }).toList()
          : const <LeagueOption>[],
    );
  }

  final int id;
  final String text;
  final String? imageUrl;
  final List<LeagueOption> options;

  /// Chrono partagé : un indice existe pour cette question.
  final bool hasHint;
}

/// Aides d'une partie de Ligue (chrono partagé seulement), même format que
/// les autres modes : `{hint, skip, pause_on_hint, pause_seconds}`.
class LeagueHelpers {
  const LeagueHelpers({
    this.hint = const QuizHelperConfig(),
    this.skip = const QuizHelperConfig(),
    this.pauseOnHint = false,
    this.pauseSeconds = 0,
  });

  factory LeagueHelpers.fromJson(Object? json) {
    final Map<String, dynamic> map = _map(json);
    return LeagueHelpers(
      hint: QuizHelperConfig.fromJson(map['hint']),
      skip: QuizHelperConfig.fromJson(map['skip']),
      pauseOnHint: map['pause_on_hint'] == true,
      pauseSeconds: _int(map['pause_seconds']),
    );
  }

  /// Indice payant ; le chrono s'arrête [pauseSeconds] s pendant la lecture.
  final QuizHelperConfig hint;

  /// « Passer et revenir » : gratuit, sans appel serveur.
  final QuizHelperConfig skip;
  final bool pauseOnHint;
  final int pauseSeconds;
}

/// Réponse de `POST …/questions/{question}/hint`.
class LeagueHintResult {
  const LeagueHintResult({
    required this.hint,
    required this.cost,
    required this.pauseSeconds,
    this.coinsBalance,
  });

  factory LeagueHintResult.fromJson(Object? json) {
    final Map<String, dynamic> data = _map(json);
    return LeagueHintResult(
      hint: data['hint']?.toString() ?? '',
      cost: _int(data['cost']),
      coinsBalance: _intOrNull(data['coins_balance']),
      pauseSeconds: _int(data['pause_seconds']),
    );
  }

  final String hint;
  final int cost;
  final int? coinsBalance;
  final int pauseSeconds;
}

/// Chrono d'une saison de Ligue.
/// - [perQuestion] : 10 s par question, bonus de rapidité (ancien mode).
/// - [shared] : un seul chrono pour la partie ; départ [LeagueGame.startSeconds],
///   +[LeagueGame.bonusSeconds] par bonne réponse, bonus de temps à la fin.
enum LeagueTimer { perQuestion, shared }

LeagueTimer _timer(Object? value) =>
    value == 'shared' ? LeagueTimer.shared : LeagueTimer.perQuestion;

class LeagueGame {
  const LeagueGame({
    required this.gameId,
    required this.secondsPerQuestion,
    required this.questions,
    this.timer = LeagueTimer.perQuestion,
    this.startSeconds = 10,
    this.bonusSeconds = 5,
    this.pointsPerCorrect = 10,
    this.pointsPerSecond = 1,
    this.helpers = const LeagueHelpers(),
    this.coinsBalance,
    this.nextCard,
  });

  factory LeagueGame.fromJson(Object? json) {
    final Map<String, dynamic> data = _map(json);
    final Object? questions = data['questions'];
    final int secondsPerQuestion =
        _intOrNull(data['seconds_per_question']) ?? 10;
    return LeagueGame(
      gameId: _int(data['game_id']),
      secondsPerQuestion: secondsPerQuestion,
      questions: questions is List
          ? questions.map(LeagueQuestion.fromJson).toList()
          : const <LeagueQuestion>[],
      // Sans `timer` (API pas encore à jour) : ancien mode.
      timer: _timer(data['timer']),
      startSeconds: _intOrNull(data['start_seconds']) ?? secondsPerQuestion,
      bonusSeconds: _intOrNull(data['bonus_seconds']) ?? 5,
      pointsPerCorrect: _intOrNull(data['points_per_correct']) ?? 10,
      pointsPerSecond: _intOrNull(data['points_per_second']) ?? 1,
      helpers: LeagueHelpers.fromJson(data['helpers']),
      coinsBalance: _intOrNull(data['coins_balance']),
      nextCard: data['next_card'] is Map
          ? CollectionCard.fromJson(data['next_card'])
          : null,
    );
  }

  final int gameId;

  /// Temps par question ; en mode partagé, temps de départ.
  final int secondsPerQuestion;
  final List<LeagueQuestion> questions;
  final LeagueTimer timer;
  final int startSeconds;
  final int bonusSeconds;
  final int pointsPerCorrect;
  final int pointsPerSecond;

  /// Ancien chrono : aucune aide.
  final LeagueHelpers helpers;

  /// Solde de pièces, s'il est envoyé.
  final int? coinsBalance;

  /// Carte visée, montrée pendant le 3-2-1 ; `null` si aucune.
  final CollectionCard? nextCard;
}

class LeagueAnswerResult {
  const LeagueAnswerResult({
    required this.isCorrect,
    required this.correctOptionId,
    required this.pointsEarned,
    this.secondsAdded = 0,
    this.remainingMs,
    this.timeOver = false,
    this.card,
  });

  factory LeagueAnswerResult.fromJson(Object? json) {
    final Map<String, dynamic> data = _map(json);
    return LeagueAnswerResult(
      isCorrect: data['is_correct'] == true,
      correctOptionId: _intOrNull(data['correct_option_id']),
      pointsEarned: _int(data['points_earned']),
      secondsAdded: _int(data['seconds_added']),
      remainingMs: _intOrNull(data['remaining_ms']),
      timeOver: data['time_over'] == true,
      card: CardProgressUpdate.maybe(data['card']),
    );
  }

  final bool isCorrect;
  final int? correctOptionId;
  final int pointsEarned;

  /// Mode partagé : secondes ajoutées au chrono (bonne réponse).
  final int secondsAdded;

  /// Mode partagé : temps restant selon le serveur, après cette réponse.
  final int? remainingMs;

  /// Mode partagé : chrono à 0, plus rien ne rapporte.
  final bool timeOver;

  /// Carte visée après une bonne réponse ; `null` sinon.
  final CardProgressUpdate? card;
}

/// Une question du récapitulatif de fin de partie.
class LeagueRecapItem {
  const LeagueRecapItem({
    required this.questionId,
    required this.text,
    required this.answered,
    required this.isCorrect,
    required this.points,
    this.imageUrl,
    this.yourOption,
    this.correctOption,
    this.hintUsed = false,
    this.card,
  });

  factory LeagueRecapItem.fromJson(Object? json) {
    final Map<String, dynamic> map = _map(json);
    final String image = map['image_url']?.toString() ?? '';
    return LeagueRecapItem(
      questionId: _int(map['question_id']),
      text: map['text']?.toString() ?? '',
      imageUrl: image.isEmpty ? null : image,
      answered: map['answered'] == true,
      isCorrect: map['is_correct'] == true,
      points: _int(map['points']),
      yourOption: _option(map['your_option']),
      correctOption: _option(map['correct_option']),
      hintUsed: map['hint_used'] == true,
      card: CardProgressUpdate.maybe(map['card']),
    );
  }

  static LeagueOption? _option(Object? json) {
    if (json is! Map) return null;
    final Map<String, dynamic> option = _map(json);
    return LeagueOption(_int(option['id']), option['text']?.toString() ?? '');
  }

  final int questionId;
  final String text;
  final String? imageUrl;
  final bool answered;
  final bool isCorrect;
  final int points;

  /// `null` si le joueur n'a pas répondu.
  final LeagueOption? yourOption;
  final LeagueOption? correctOption;
  final bool hintUsed;

  /// Carte visée, comptée au moment de la réponse ; `null` sinon.
  final CardProgressUpdate? card;
}

class LeagueGameResult {
  const LeagueGameResult({
    required this.correctAnswers,
    required this.totalQuestions,
    required this.leaguePoints,
    required this.totalPoints,
    this.rankBefore,
    this.rankAfter,
    this.groupSize,
    this.timer = LeagueTimer.perQuestion,
    this.timeBonusPoints = 0,
    this.remainingSeconds,
    this.recap = const <LeagueRecapItem>[],
    this.unlockedCards = const <CollectionCard>[],
    this.completedAlbums = const <CompletedAlbum>[],
  });

  factory LeagueGameResult.fromJson(Object? json) {
    final Map<String, dynamic> data = _map(json);
    final Object? recap = data['recap'];
    return LeagueGameResult(
      correctAnswers: _int(data['correct_answers']),
      totalQuestions: _int(data['total_questions']),
      leaguePoints: _int(data['league_points']),
      totalPoints: _int(data['total_points']),
      rankBefore: _intOrNull(data['rank_before']),
      rankAfter: _intOrNull(data['rank_after']),
      groupSize: _intOrNull(data['group_size']),
      timer: _timer(data['timer']),
      timeBonusPoints: _int(data['time_bonus_points']),
      remainingSeconds: _intOrNull(data['remaining_seconds']),
      recap: recap is List
          ? recap.map(LeagueRecapItem.fromJson).toList()
          : const <LeagueRecapItem>[],
      unlockedCards: CollectionCard.listFrom(data['unlocked_cards']),
      completedAlbums: CompletedAlbum.listFrom(data['completed_albums']),
    );
  }

  final int correctAnswers;
  final int totalQuestions;

  /// Bonus de temps compris.
  final int leaguePoints;
  final int totalPoints;
  final int? rankBefore;
  final int? rankAfter;
  final int? groupSize;
  final LeagueTimer timer;

  /// Mode partagé : points du temps restant, déjà dans [leaguePoints].
  final int timeBonusPoints;

  /// Mode partagé : secondes restantes à la fin ; `null` en ancien mode.
  final int? remainingSeconds;

  /// Une entrée par question, dans l'ordre.
  final List<LeagueRecapItem> recap;

  /// Cartes de la Collection gagnées par cette partie.
  final List<CollectionCard> unlockedCards;

  /// Albums complétés par ces cartes ; pièces déjà créditées.
  final List<CompletedAlbum> completedAlbums;
}

/// Appels du mode Ligue. Le serveur vérifie les réponses et les temps.
class LeagueApi {
  LeagueApi({
    DioFactory? dio,
    FlutterSecureStorage storage = const FlutterSecureStorage(),
  })  : _dio = dio ?? _defaultDio,
        _storage = storage;

  final DioFactory _dio;
  final FlutterSecureStorage _storage;

  Future<Dio> _client() async =>
      _dio(authToken: await _storage.read(key: 'auth_token'));

  Future<LeagueState> fetchState() async {
    final Response<dynamic> response =
        await (await _client()).get<dynamic>('/v1/league');
    return LeagueState.fromJson(_map(response.data)['data']);
  }

  Future<LeagueGame> startGame() async {
    final Response<dynamic> response =
        await (await _client()).post<dynamic>('/v1/league/games');
    return LeagueGame.fromJson(_map(response.data)['data']);
  }

  /// Mode partagé : la 1re question s'affiche, le chrono serveur part.
  /// Rend le temps restant selon le serveur (`remaining_ms`).
  Future<int?> ready(int gameId) async {
    final Response<dynamic> response =
        await (await _client()).post<dynamic>('/v1/league/games/$gameId/ready');
    return _intOrNull(_map(_map(response.data)['data'])['remaining_ms']);
  }

  Future<LeagueAnswerResult> answer({
    required int gameId,
    required int questionId,
    required int? optionId,
    required int timeMs,
  }) async {
    final Response<dynamic> response = await (await _client()).post<dynamic>(
      '/v1/league/games/$gameId/answers',
      data: <String, dynamic>{
        'question_id': questionId,
        'option_id': optionId,
        'time_ms': timeMs,
      },
    );
    return LeagueAnswerResult.fromJson(_map(response.data)['data']);
  }

  /// Achète l'indice d'une question (chrono partagé).
  Future<LeagueHintResult> buyHint({
    required int gameId,
    required int questionId,
  }) async {
    final Response<dynamic> response = await (await _client()).post<dynamic>(
      '/v1/league/games/$gameId/questions/$questionId/hint',
    );
    return LeagueHintResult.fromJson(_map(response.data)['data']);
  }

  Future<LeagueGameResult> finish(int gameId) async {
    final Response<dynamic> response = await (await _client())
        .post<dynamic>('/v1/league/games/$gameId/finish');
    return LeagueGameResult.fromJson(_map(response.data)['data']);
  }
}

/// Message à afficher pour une erreur d'un appel de Ligue.
String leagueErrorMessage(Object error) {
  if (error is DioException) {
    if (leagueErrorReason(error) == 'league_disabled') {
      return 'La Ligue n’est pas disponible pour le moment.';
    }
    if (error.response == null) return 'Connexion requise pour jouer en Ligue.';
  }
  return 'Impossible de charger la Ligue. Réessaie.';
}

/// `errors.reason` d'une erreur d'appel, s'il y en a un.
String? leagueErrorReason(Object error) {
  if (error is! DioException) return null;
  final Object? body = error.response?.data;
  final Object? errors = body is Map ? body['errors'] : null;
  final Object? reason = errors is Map ? errors['reason'] : null;
  return reason?.toString();
}

/// Pas assez de pièces pour un indice.
String leagueNoCoinsMessage(int price) => 'Pas assez de pièces : un indice '
    'coûte $price pièces. Gagne-en en terminant des parties.';

/// Message à afficher quand l'achat d'un indice échoue.
String leagueHintErrorMessage(Object error, {required int price}) =>
    switch (leagueErrorReason(error)) {
      'insufficient_coins' => leagueNoCoinsMessage(price),
      'no_hint' => 'Pas d’indice pour cette question.',
      'hint_already_used' => 'Indice déjà utilisé pour cette question.',
      'hint_unavailable' => 'Les indices ne sont pas disponibles.',
      'already_answered' => 'Tu as déjà répondu à cette question.',
      'time_over' || 'game_finished' => 'Temps écoulé.',
      _ => 'Indice indisponible pour le moment. Réessaie.',
    };

/// « fin dans 3 j 4 h », « fin dans 5 h », « fin dans 12 min ».
String leagueEndsIn(DateTime? endsAt, DateTime now) {
  if (endsAt == null) return '';
  final Duration left = endsAt.difference(now);
  if (left.isNegative) return 'saison terminée';
  if (left.inDays >= 1) {
    return 'fin dans ${left.inDays} j ${left.inHours.remainder(24)} h';
  }
  if (left.inHours >= 1) return 'fin dans ${left.inHours} h';
  return 'fin dans ${left.inMinutes.clamp(1, 59)} min';
}

/// « 1er », « 2e »…
String leagueRank(int rank) => rank == 1 ? '1er' : '${rank}e';
