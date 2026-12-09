import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../../core/config/api_config.dart';
import '../../auth/data/guest_auth_service.dart' show DioFactory;

Dio _defaultDio({String? authToken}) =>
    ApiConfig.createDio(authToken: authToken);

int _int(Object? value) => value is num ? value.toInt() : 0;
Map<String, dynamic> _map(Object? value) =>
    value is Map ? Map<String, dynamic>.from(value) : <String, dynamic>{};
String? _text(Object? value) {
  final String text = value?.toString().trim() ?? '';
  return text.isEmpty ? null : text;
}

/// Types d'album connus ; le serveur peut en ajouter : rien ne suppose
/// qu'il n'y en a que trois.
const String personalityType = 'personality';
const String monumentType = 'monument';
const String traditionType = 'tradition';

enum CardRarity { common, rare, epic, legendary }

CardRarity _rarity(Object? value) => switch (value) {
      'rare' => CardRarity.rare,
      'epic' => CardRarity.epic,
      'legendary' => CardRarity.legendary,
      _ => CardRarity.common,
    };

/// Progression vers le déblocage d'une carte (`progress`).
class CardProgress {
  const CardProgress({required this.current, required this.target});

  final int current;
  final int target;

  /// Entre 0 et 1.
  double get ratio => target <= 0 ? 0 : (current / target).clamp(0.0, 1.0);
}

/// Carte de la collection, gagnée en Ligue. Même format partout : album,
/// `next_card`, `unlocked_cards` de fin de partie.
class CollectionCard {
  const CollectionCard({
    required this.id,
    required this.slug,
    required this.type,
    required this.name,
    required this.rarity,
    required this.unlocked,
    required this.howToUnlock,
    this.imageUrl,
    this.unlockedAt,
    this.progress,
    this.description,
    this.funFact,
  });

  factory CollectionCard.fromJson(Object? json) {
    final Map<String, dynamic> map = _map(json);
    final Object? progress = map['progress'];
    return CollectionCard(
      id: _int(map['id']),
      slug: map['slug']?.toString() ?? '',
      type: _text(map['type']) ?? personalityType,
      name: map['name']?.toString() ?? '',
      rarity: _rarity(map['rarity']),
      imageUrl: _text(map['image_url']),
      unlocked: map['unlocked'] == true,
      unlockedAt: DateTime.tryParse(map['unlocked_at']?.toString() ?? ''),
      howToUnlock: map['how_to_unlock']?.toString() ?? '',
      progress: progress is Map
          ? CardProgress(
              current: _int(progress['current']),
              target: _int(progress['target']),
            )
          : null,
      description: _text(map['description']),
      funFact: _text(map['fun_fact']),
    );
  }

  static List<CollectionCard> listFrom(Object? json) => json is List
      ? json.map(CollectionCard.fromJson).toList()
      : const <CollectionCard>[];

  final int id;
  final String slug;

  /// [personalityType], [monumentType], [traditionType]… ; aussi le `type`
  /// de son album.
  final String type;
  final String name;
  final CardRarity rarity;

  /// `null` tant que les images ne sont pas prêtes : visuel par type et
  /// rareté.
  final String? imageUrl;
  final bool unlocked;
  final DateTime? unlockedAt;

  /// Règle visible avant le déblocage.
  final String howToUnlock;
  final CardProgress? progress;

  /// Envoyées seulement une fois la carte gagnée.
  final String? description;
  final String? funFact;
}

/// Un album (`albums[]`) : « Grandes figures », « Lieux et monuments »…
class CollectionAlbumInfo {
  const CollectionAlbumInfo({
    required this.type,
    required this.name,
    required this.unlockedCount,
    required this.total,
    required this.completed,
    required this.rewardCoins,
  });

  factory CollectionAlbumInfo.fromJson(Object? json) {
    final Map<String, dynamic> map = _map(json);
    return CollectionAlbumInfo(
      type: map['type']?.toString() ?? '',
      name: map['name']?.toString() ?? '',
      unlockedCount: _int(map['unlocked_count']),
      total: _int(map['total']),
      completed: map['completed'] == true,
      rewardCoins: _int(map['reward_coins']),
    );
  }

  final String type;
  final String name;
  final int unlockedCount;
  final int total;
  final bool completed;

  /// Pièces données quand l'album est complet ; peut valoir 0.
  final int rewardCoins;
}

/// Album complété pendant une partie (`completed_albums[]` de /finish). Les
/// pièces sont déjà créditées.
class CompletedAlbum {
  const CompletedAlbum({
    required this.type,
    required this.name,
    this.rewardCoins = 0,
  });

  factory CompletedAlbum.fromJson(Object? json) {
    final Map<String, dynamic> map = _map(json);
    return CompletedAlbum(
      type: map['type']?.toString() ?? '',
      name: map['name']?.toString() ?? '',
      rewardCoins: _int(map['reward_coins']),
    );
  }

  /// Les albums sans nom sont ignorés.
  static List<CompletedAlbum> listFrom(Object? json) => json is List
      ? json
          .whereType<Map>()
          .map(CompletedAlbum.fromJson)
          .where((CompletedAlbum album) => album.name.isNotEmpty)
          .toList()
      : const <CompletedAlbum>[];

  final String type;
  final String name;
  final int rewardCoins;

  /// « Album complet : Grandes figures ! +200 pièces » (sans pièces si 0).
  String get announcement => rewardCoins > 0
      ? 'Album complet : $name ! +$rewardCoins pièces'
      : 'Album complet : $name !';
}

/// Carte visée pendant la partie (`card` de /answers et du récap) : compte
/// au moment de la réponse. La carte n'est donnée qu'au /finish.
class CardProgressUpdate {
  const CardProgressUpdate({
    required this.id,
    required this.name,
    required this.rarity,
    required this.current,
    required this.target,
    required this.completed,
    this.imageUrl,
  });

  /// `null` si le serveur n'envoie pas de carte.
  static CardProgressUpdate? maybe(Object? json) {
    if (json is! Map) return null;
    final Map<String, dynamic> map = _map(json);
    return CardProgressUpdate(
      id: _int(map['id']),
      name: map['name']?.toString() ?? '',
      rarity: _rarity(map['rarity']),
      imageUrl: _text(map['image_url']),
      current: _int(map['current']),
      target: _int(map['target']),
      completed: map['completed'] == true,
    );
  }

  final int id;
  final String name;
  final CardRarity rarity;
  final String? imageUrl;
  final int current;
  final int target;

  /// Objectif atteint : la carte sera donnée au /finish.
  final bool completed;

  /// « Cheick Cissé 7/10 ».
  String get label => '$name $current/$target';
}

/// Réponse de `GET /v1/collection` (et de `/collection/{type}`).
class CollectionAlbum {
  const CollectionAlbum({
    required this.intro,
    required this.unlockedCount,
    required this.total,
    required this.cards,
    this.nextCard,
    this.albums = const <CollectionAlbumInfo>[],
  });

  factory CollectionAlbum.fromJson(Object? json) {
    final Map<String, dynamic> data = _map(json);
    final List<CollectionCard> cards = CollectionCard.listFrom(data['cards']);
    return CollectionAlbum(
      intro: data['intro']?.toString() ?? '',
      unlockedCount: data['unlocked_count'] is num
          ? _int(data['unlocked_count'])
          : cards.where((CollectionCard card) => card.unlocked).length,
      total: data['total'] is num ? _int(data['total']) : cards.length,
      nextCard: data['next_card'] is Map
          ? CollectionCard.fromJson(data['next_card'])
          : null,
      cards: cards,
      albums: data['albums'] is List
          ? (data['albums'] as List).map(CollectionAlbumInfo.fromJson).toList()
          : const <CollectionAlbumInfo>[],
    );
  }

  final String intro;
  final int unlockedCount;
  final int total;
  final CollectionCard? nextCard;
  final List<CollectionCard> cards;

  /// Tous les albums, même vides.
  final List<CollectionAlbumInfo> albums;
}

class CollectionApi {
  CollectionApi({
    DioFactory? dio,
    FlutterSecureStorage storage = const FlutterSecureStorage(),
  })  : _dio = dio ?? _defaultDio,
        _storage = storage;

  final DioFactory _dio;
  final FlutterSecureStorage _storage;

  Future<CollectionAlbum> fetchAlbum() async {
    final Dio dio = _dio(authToken: await _storage.read(key: 'auth_token'));
    final Response<dynamic> response = await dio.get<dynamic>('/v1/collection');
    return CollectionAlbum.fromJson(_map(response.data)['data']);
  }
}
