import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:path_provider/path_provider.dart';

import '../../../core/config/api_config.dart';
import '../domain/offline_rules.dart';
import 'offline_store.dart';

/// Télécharge l'image [url] dans le fichier [path].
typedef OfflineImageDownloader = Future<void> Function(String url, String path);

/// Questions d'une partie de lancement rapide ou du quiz du jour hors ligne.
class OfflineQuickGame {
  const OfflineQuickGame({
    this.questions = const <Map<String, dynamic>>[],
    this.secondsPerQuestion,
    this.unavailableMessage,
  });

  final List<Map<String, dynamic>> questions;

  /// Temps par question du mode chrono (`chrono_seconds` du paquet).
  final int? secondsPerQuestion;

  /// Pourquoi la partie n'est pas jouable hors ligne, sinon `null`.
  final String? unavailableMessage;
}

enum OfflineLevelBlock {
  noPack,
  notInPack,
  locked,
  noLives,
  imagesMissing,
  noQuestions,
}

/// Étape de campagne prête à jouer hors ligne, ou la raison du refus.
class OfflineLevelStart {
  const OfflineLevelStart.ready(Map<String, dynamic> this.session)
      : block = null,
        nextLifeAt = null;
  const OfflineLevelStart.blocked(OfflineLevelBlock this.block,
      {this.nextLifeAt})
      : session = null;

  /// Données de la route `/campaign/quiz`.
  final Map<String, dynamic>? session;
  final OfflineLevelBlock? block;
  final DateTime? nextLifeAt;

  String get message => switch (block) {
        null => '',
        OfflineLevelBlock.noPack =>
          'La campagne n’est pas téléchargée. Connecte-toi une fois pour la préparer hors ligne.',
        OfflineLevelBlock.notInPack =>
          'Hors ligne, seules les étapes de ta ville en cours sont jouables.',
        OfflineLevelBlock.locked =>
          'Cette étape est encore verrouillée. Termine la précédente d’abord.',
        OfflineLevelBlock.noLives => nextLifeAt == null
            ? 'Plus de vie pour le moment.'
            : 'Plus de vie. La prochaine revient à ${_clock(nextLifeAt!)}.',
        OfflineLevelBlock.imagesMissing =>
          'Les images de cette étape ne sont pas téléchargées. Reconnecte-toi pour la jouer.',
        OfflineLevelBlock.noQuestions =>
          'Cette étape n’a pas de questions disponibles hors ligne.',
      };
}

/// Fin d'une étape jouée hors ligne, calculée sur le téléphone.
class OfflineLevelResult {
  const OfflineLevelResult({
    required this.outcome,
    required this.passingScore,
    required this.lives,
  });
  final CampaignOutcome outcome;
  final num passingScore;
  final LocalLives lives;
}

/// Ville en cours telle que la carte Campagne l'affiche hors ligne.
class OfflineCampaignMap {
  const OfflineCampaignMap({required this.city, required this.lives});
  final Map<String, dynamic> city;
  final LocalLives lives;
}

class OfflinePackService {
  OfflinePackService(
    this.store, {
    Future<Directory> Function()? imageDirectory,
    OfflineImageDownloader? downloadImage,
  })  : _imageDirectory = imageDirectory ?? _defaultImageDirectory,
        _downloadImage = downloadImage ?? _defaultDownload;

  final OfflineStore store;
  final Future<Directory> Function() _imageDirectory;
  final OfflineImageDownloader _downloadImage;

  static const quizPackKey = 'offline_quiz_pack_v1';
  static const campaignPackKey = 'offline_campaign_pack_v1';

  Future<void> downloadQuizPack(Dio dio) async {
    final response = await dio.get<dynamic>('/quiz/offline-pack');
    final data = _dataMap(response.data);
    if (data == null || data['questions'] is! List) {
      throw const FormatException('Paquet quiz hors ligne invalide.');
    }
    await store.writeString(quizPackKey, jsonEncode(data));
  }

  Future<void> downloadCurrentCampaignPack(Dio dio) async {
    final mapResponse = await dio.get<dynamic>('/v1/game/map');
    final map = _dataMap(mapResponse.data);
    final city = map == null ? null : currentCityFromMap(map);
    final id = city == null ? null : _int(city['id']);
    if (id == null) return;
    try {
      final response = await dio.get<dynamic>('/v1/offline/cities/$id/pack');
      final pack = _dataMap(response.data);
      if (pack == null || pack['levels'] is! List) {
        throw const FormatException('Paquet campagne hors ligne invalide.');
      }
      pack['cached_images'] = await _cacheImages(pack, await campaignPack());
      await store.writeString(campaignPackKey, jsonEncode(pack));
    } on DioException catch (error) {
      if (error.response?.statusCode == 422 &&
          _errorReason(error.response?.data) == 'city_locked') {
        await store.remove(campaignPackKey);
        await _deleteImagesExcept(const <String>{});
        return;
      }
      rethrow;
    }
  }

  Future<Map<String, dynamic>?> quizPack() => _readPack(quizPackKey);
  Future<Map<String, dynamic>?> campaignPack() => _readPack(campaignPackKey);

  /// Lancement rapide : 10 questions au hasard (de la catégorie choisie).
  /// Quiz du jour : les questions du paquet, seulement à sa date.
  Future<OfflineQuickGame> quickGame({
    required String mode,
    int? categoryId,
    DateTime? now,
    Random? random,
  }) async {
    final pack = await quizPack();
    if (pack == null) {
      return const OfflineQuickGame(
        unavailableMessage:
            'Aucune question n’est téléchargée pour jouer hors ligne. Connecte-toi une fois pour les préparer.',
      );
    }
    final bool daily = mode == 'daily';
    final dynamic raw;
    if (daily) {
      final dynamic dailyPack = pack['daily'];
      if (dailyPack is! Map ||
          dailyPack['date']?.toString() != _date(now ?? DateTime.now())) {
        return const OfflineQuickGame(
          unavailableMessage:
              'Le quiz du jour n’est pas disponible hors ligne aujourd’hui. Connecte-toi pour le jouer.',
        );
      }
      raw = dailyPack['questions'];
    } else {
      raw = pack['questions'];
    }
    final questions = _maps(raw)
        // Le paquet est en texte seul : une image ne s'afficherait pas.
        .where((question) => !_hasImage(question))
        .where((question) =>
            daily ||
            categoryId == null ||
            _int(question['category_id']) == categoryId)
        .toList();
    if (questions.isEmpty) {
      return OfflineQuickGame(
        unavailableMessage: daily || categoryId == null
            ? 'Aucune question n’est disponible hors ligne.'
            : 'Aucune question de cette catégorie n’est disponible hors ligne.',
      );
    }
    if (!daily) questions.shuffle(random ?? Random.secure());
    final int? seconds = mode == 'chrono' ? _int(pack['chrono_seconds']) : null;
    return OfflineQuickGame(
      questions: daily ? questions : questions.take(10).toList(),
      secondsPerQuestion: seconds != null && seconds > 0 ? seconds : null,
    );
  }

  /// Carte de la ville en cours, avec les vies régénérées à [now].
  Future<OfflineCampaignMap?> offlineMap(DateTime now) async {
    final pack = await campaignPack();
    if (pack == null || pack['levels'] is! List) return null;
    final lives = await _regeneratedLives(pack, now);
    final levels = _maps(pack['levels'])
      ..sort(
          (a, b) => (_int(a['order']) ?? 0).compareTo(_int(b['order']) ?? 0));
    final completed = levels.where((level) => _bool(level['is_completed']));
    final city = pack['city'] is Map
        ? Map<String, dynamic>.from(pack['city'] as Map)
        : <String, dynamic>{};
    return OfflineCampaignMap(
      lives: lives,
      city: <String, dynamic>{
        ...city,
        'name': city['name']?.toString() ?? 'Ville en cours',
        'is_unlocked': true,
        'is_completed': levels.isNotEmpty && completed.length == levels.length,
        'progress_percent':
            levels.isEmpty ? 0 : completed.length * 100 ~/ levels.length,
        'levels': levels.map(_mapLevel).toList(),
      },
    );
  }

  /// Prépare une étape de la ville en cours. Les questions à image pointent
  /// vers le fichier gardé sur le téléphone (`local_image_path`).
  Future<OfflineLevelStart> startOfflineLevel({
    required int levelId,
    required DateTime now,
  }) async {
    final pack = await campaignPack();
    if (pack == null || pack['levels'] is! List) {
      return const OfflineLevelStart.blocked(OfflineLevelBlock.noPack);
    }
    Map<String, dynamic>? level;
    for (final candidate in _maps(pack['levels'])) {
      if (_int(candidate['id']) == levelId) level = candidate;
    }
    if (level == null) {
      return const OfflineLevelStart.blocked(OfflineLevelBlock.notInPack);
    }
    if (!_bool(level['is_unlocked'])) {
      return const OfflineLevelStart.blocked(OfflineLevelBlock.locked);
    }
    final lives = await _regeneratedLives(pack, now);
    if (lives.lives <= 0) {
      return OfflineLevelStart.blocked(
        OfflineLevelBlock.noLives,
        nextLifeAt: lives.nextLifeAt,
      );
    }
    final cache = _stringMap(pack['cached_images']);
    final questions = <Map<String, dynamic>>[];
    for (final question in _maps(level['questions'])) {
      final url = question['image_url']?.toString().trim() ?? '';
      if (url.isNotEmpty) {
        final path = cache[url];
        if (path == null || !File(path).existsSync()) {
          return const OfflineLevelStart.blocked(
            OfflineLevelBlock.imagesMissing,
          );
        }
        question['local_image_path'] = path;
      }
      questions.add(question);
    }
    if (questions.isEmpty) {
      return const OfflineLevelStart.blocked(OfflineLevelBlock.noQuestions);
    }
    final dynamic city = pack['city'];
    final String? cityName = city is Map ? city['name']?.toString() : null;
    return OfflineLevelStart.ready(<String, dynamic>{
      'offline': true,
      'level': <String, dynamic>{
        ..._mapLevel(level),
        'offline_mode': 'level',
        if (cityName != null) 'city_name': cityName,
      },
      'questions': questions,
    });
  }

  /// Applique le résultat d'une étape : une victoire débloque la suivante,
  /// une défaite retire une vie.
  Future<OfflineLevelResult> completeCampaignLevel({
    required int levelId,
    required int correct,
    required int total,
    required DateTime now,
  }) async {
    final pack = await campaignPack();
    if (pack == null) throw StateError('Paquet campagne absent.');
    final levels = _maps(pack['levels']);
    Map<String, dynamic>? level;
    for (final item in levels) {
      if (_int(item['id']) == levelId) level = item;
    }
    if (level == null) throw StateError('Niveau hors ligne absent.');
    final num passingScore = _num(level['passing_score']) ?? 50;
    final outcome = campaignOutcome(
      correct: correct,
      total: total,
      passingScore: passingScore,
    );
    var lives = _livesOf(pack).regeneratedAt(now);
    if (outcome.won) {
      pack['levels'] = unlockNextLevel(levels, levelId);
    } else {
      lives = lives.lose(now);
    }
    pack['lives'] = _livesJson(lives);
    await store.writeString(campaignPackKey, jsonEncode(pack));
    return OfflineLevelResult(
      outcome: outcome,
      passingScore: passingScore,
      lives: lives,
    );
  }

  /// Retire les paquets et les images (déconnexion).
  Future<void> clear() async {
    await store.remove(quizPackKey);
    await store.remove(campaignPackKey);
    await _deleteImagesExcept(const <String>{});
  }

  Future<LocalLives> _regeneratedLives(
    Map<String, dynamic> pack,
    DateTime now,
  ) async {
    final before = _livesOf(pack);
    final lives = before.regeneratedAt(now);
    if (lives.lives != before.lives) {
      pack['lives'] = _livesJson(lives);
      await store.writeString(campaignPackKey, jsonEncode(pack));
    }
    return lives;
  }

  Future<Map<String, dynamic>?> _readPack(String key) async {
    final raw = await store.readString(key);
    if (raw == null) return null;
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map ? Map<String, dynamic>.from(decoded) : null;
    } on FormatException {
      return null;
    }
  }

  /// Garde chaque image du paquet sur le téléphone. Une image déjà gardée
  /// pour la même adresse n'est pas retéléchargée ; les fichiers qui ne
  /// servent plus sont supprimés.
  Future<Map<String, String>> _cacheImages(
    Map<String, dynamic> pack,
    Map<String, dynamic>? previous,
  ) async {
    final directory = await _imageDirectory();
    await directory.create(recursive: true);
    final old = _stringMap(previous?['cached_images']);
    final result = <String, String>{};
    for (final level in _maps(pack['levels'])) {
      for (final question in _maps(level['questions'])) {
        final url = question['image_url']?.toString().trim() ?? '';
        if (url.isEmpty || result.containsKey(url)) continue;
        final kept = old[url];
        if (kept != null && File(kept).existsSync()) {
          result[url] = kept;
          continue;
        }
        final absolute = resolveOfflineImageUrl(url);
        if (absolute == null) continue;
        final path =
            '${directory.path}${Platform.pathSeparator}${_fileName(url)}.img';
        final part = File('$path.part');
        try {
          await _downloadImage(absolute, part.path);
          await part.rename(path);
          result[url] = path;
        } catch (_) {
          // L'étape qui contient cette image restera fermée hors ligne.
          if (part.existsSync()) await part.delete();
        }
      }
    }
    await _deleteImagesExcept(result.values.toSet());
    return result;
  }

  Future<void> _deleteImagesExcept(Set<String> keep) async {
    try {
      final directory = await _imageDirectory();
      if (!directory.existsSync()) return;
      await for (final entity in directory.list()) {
        if (entity is File && !keep.contains(entity.path)) {
          await entity.delete();
        }
      }
    } on FileSystemException {
      // Un fichier en trop ne bloque pas le jeu.
    }
  }
}

/// Adresse complète d'une image du paquet ; un chemin relatif part de la
/// racine du site, pas de `/api`.
String? resolveOfflineImageUrl(String raw) {
  final value = raw.trim();
  final uri = Uri.tryParse(value);
  if (value.isEmpty || uri == null) return null;
  if (uri.hasScheme) {
    return uri.isScheme('http') || uri.isScheme('https') ? value : null;
  }
  return Uri.parse('${ApiConfig.baseUrl}/').resolve(value).toString();
}

Map<String, dynamic>? currentCityFromMap(Map<String, dynamic> map) {
  final cities = <Map<String, dynamic>>[];
  final regions = map['regions'];
  if (regions is List) {
    for (final region in regions.whereType<Map>()) {
      final rawCities = region['cities'];
      if (rawCities is List) {
        cities
            .addAll(rawCities.whereType<Map>().map(Map<String, dynamic>.from));
      }
    }
  }
  final direct = map['cities'];
  if (direct is List) {
    cities.addAll(direct.whereType<Map>().map(Map<String, dynamic>.from));
  }
  if (cities.isEmpty) return null;
  cities
      .sort((a, b) => (_int(a['order']) ?? 0).compareTo(_int(b['order']) ?? 0));
  for (final city in cities) {
    if (_bool(city['is_unlocked']) && !_bool(city['is_completed'])) return city;
  }
  for (final city in cities.reversed) {
    if (_bool(city['is_unlocked'])) return city;
  }
  return null;
}

/// Étape du paquet sous la forme de la carte en ligne (`name`,
/// `questions_count`, `xp_reward`), sans ses questions.
Map<String, dynamic> _mapLevel(Map<String, dynamic> level) {
  final questions = level['questions'];
  final rewards = level['rewards'];
  final title = (level['title'] ?? level['name'])?.toString().trim() ?? '';
  return <String, dynamic>{
    ...level,
    'name': title.isNotEmpty ? title : 'Étape ${_int(level['order']) ?? 1}',
    'questions_count': questions is List ? questions.length : 0,
    'xp_reward': rewards is Map ? _int(rewards['xp']) ?? 0 : 0,
    'progress_percent': _bool(level['is_completed']) ? 100 : 0,
  }..remove('questions');
}

LocalLives _livesOf(Map<String, dynamic> pack) {
  final raw = pack['lives'] is Map
      ? Map<String, dynamic>.from(pack['lives'] as Map)
      : <String, dynamic>{};
  return LocalLives(
    lives: _int(raw['lives']) ?? 0,
    maxLives: _int(raw['max_lives']) ?? 5,
    regenerationMinutes: _int(raw['regeneration_minutes']) ?? 30,
    nextLifeAt: DateTime.tryParse(raw['next_life_at']?.toString() ?? ''),
  );
}

Map<String, dynamic> _livesJson(LocalLives lives) => <String, dynamic>{
      'lives': lives.lives,
      'max_lives': lives.maxLives,
      'regeneration_minutes': lives.regenerationMinutes,
      'next_life_at': lives.nextLifeAt?.toIso8601String(),
    };

bool _hasImage(Map<String, dynamic> question) =>
    (question['image_url'] ?? question['image'])
            ?.toString()
            .trim()
            .isNotEmpty ==
        true ||
    question['type']?.toString().trim().toLowerCase() == 'image';

String? _errorReason(dynamic envelope) {
  if (envelope is! Map) return null;
  final errors = envelope['errors'];
  final reason = errors is Map ? errors['reason'] : null;
  if (reason is List && reason.isNotEmpty) return reason.first.toString();
  return reason?.toString();
}

Future<Directory> _defaultImageDirectory() async => Directory(
      '${(await getApplicationSupportDirectory()).path}'
      '${Platform.pathSeparator}offline_images',
    );

/// Images publiques du site : téléchargées sans le jeton de connexion.
final Dio _imageDio = Dio(BaseOptions(
  connectTimeout: const Duration(seconds: 10),
  receiveTimeout: const Duration(seconds: 30),
));

Future<void> _defaultDownload(String url, String path) =>
    _imageDio.download(url, path);

/// Nom de fichier stable pour une adresse d'image (deux empreintes FNV-1a).
String _fileName(String url) {
  int fnv(int seed) {
    var hash = seed;
    for (final unit in utf8.encode(url)) {
      hash = ((hash ^ unit) * 0x01000193) & 0xffffffff;
    }
    return hash;
  }

  String hex(int value) => value.toRadixString(16).padLeft(8, '0');
  return '${hex(fnv(0x811c9dc5))}${hex(fnv(0x050c5d1f))}';
}

List<Map<String, dynamic>> _maps(dynamic value) => value is List
    ? value.whereType<Map>().map(Map<String, dynamic>.from).toList()
    : <Map<String, dynamic>>[];

Map<String, String> _stringMap(dynamic value) => value is Map
    ? value.map((key, item) => MapEntry(key.toString(), item.toString()))
    : <String, String>{};

Map<String, dynamic>? _dataMap(dynamic envelope) {
  if (envelope is! Map) return null;
  final raw = envelope['data'] ?? envelope;
  return raw is Map ? Map<String, dynamic>.from(raw) : null;
}

int? _int(dynamic value) =>
    value is num ? value.toInt() : int.tryParse(value?.toString() ?? '');
num? _num(dynamic value) =>
    value is num ? value : num.tryParse(value?.toString() ?? '');
bool _bool(dynamic value) => value == true || value == 1 || value == '1';
String _date(DateTime date) => '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';
String _clock(DateTime time) {
  final local = time.toLocal();
  return '${local.hour.toString().padLeft(2, '0')}:'
      '${local.minute.toString().padLeft(2, '0')}';
}
