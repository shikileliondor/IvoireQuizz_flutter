import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../../core/config/api_config.dart';
import '../../auth/data/guest_auth_service.dart' show DioFactory;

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

class LeagueSeasonResult {
  const LeagueSeasonResult({
    required this.seasonId,
    required this.outcome,
    required this.toDivision,
    required this.rank,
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
    );
  }

  final int seasonId;
  final LeagueOutcome outcome;
  final LeagueDivision toDivision;
  final int rank;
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
    );
  }

  final LeagueDivision division;
  final DateTime? endsAt;

  /// `null` tant que le joueur n'a pas joué cette semaine.
  final LeagueGroup? group;
  final int? myPoints;
  final int? myRank;
  final LeagueSeasonResult? lastSeasonResult;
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
  });

  factory LeagueQuestion.fromJson(Object? json) {
    final Map<String, dynamic> map = _map(json);
    final Object? options = map['options'];
    final String image = map['image_url']?.toString() ?? '';
    return LeagueQuestion(
      id: _int(map['id']),
      text: map['text']?.toString() ?? '',
      imageUrl: image.isEmpty ? null : image,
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
}

class LeagueGame {
  const LeagueGame({
    required this.gameId,
    required this.secondsPerQuestion,
    required this.questions,
  });

  factory LeagueGame.fromJson(Object? json) {
    final Map<String, dynamic> data = _map(json);
    final Object? questions = data['questions'];
    return LeagueGame(
      gameId: _int(data['game_id']),
      secondsPerQuestion: _intOrNull(data['seconds_per_question']) ?? 10,
      questions: questions is List
          ? questions.map(LeagueQuestion.fromJson).toList()
          : const <LeagueQuestion>[],
    );
  }

  final int gameId;
  final int secondsPerQuestion;
  final List<LeagueQuestion> questions;
}

class LeagueAnswerResult {
  const LeagueAnswerResult({
    required this.isCorrect,
    required this.correctOptionId,
    required this.pointsEarned,
  });

  factory LeagueAnswerResult.fromJson(Object? json) {
    final Map<String, dynamic> data = _map(json);
    return LeagueAnswerResult(
      isCorrect: data['is_correct'] == true,
      correctOptionId: _intOrNull(data['correct_option_id']),
      pointsEarned: _int(data['points_earned']),
    );
  }

  final bool isCorrect;
  final int? correctOptionId;
  final int pointsEarned;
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
  });

  factory LeagueGameResult.fromJson(Object? json) {
    final Map<String, dynamic> data = _map(json);
    return LeagueGameResult(
      correctAnswers: _int(data['correct_answers']),
      totalQuestions: _int(data['total_questions']),
      leaguePoints: _int(data['league_points']),
      totalPoints: _int(data['total_points']),
      rankBefore: _intOrNull(data['rank_before']),
      rankAfter: _intOrNull(data['rank_after']),
      groupSize: _intOrNull(data['group_size']),
    );
  }

  final int correctAnswers;
  final int totalQuestions;
  final int leaguePoints;
  final int totalPoints;
  final int? rankBefore;
  final int? rankAfter;
  final int? groupSize;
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

  Future<LeagueGameResult> finish(int gameId) async {
    final Response<dynamic> response = await (await _client())
        .post<dynamic>('/v1/league/games/$gameId/finish');
    return LeagueGameResult.fromJson(_map(response.data)['data']);
  }
}

/// Message à afficher pour une erreur d'un appel de Ligue.
String leagueErrorMessage(Object error) {
  if (error is DioException) {
    final Object? body = error.response?.data;
    final Object? errors = body is Map ? body['errors'] : null;
    final Object? reason = errors is Map ? errors['reason'] : null;
    if (reason == 'league_disabled') {
      return 'La Ligue n’est pas disponible pour le moment.';
    }
    if (error.response == null) return 'Connexion requise pour jouer en Ligue.';
  }
  return 'Impossible de charger la Ligue. Réessaie.';
}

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
