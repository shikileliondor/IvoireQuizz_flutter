enum OfflineGameKind { quiz, campaign }

class OfflineGame {
  const OfflineGame({
    required this.clientId,
    required this.kind,
    required this.playedAt,
    required this.payload,
    this.label,
  });

  final String clientId;
  final OfflineGameKind kind;
  final DateTime playedAt;
  final Map<String, dynamic> payload;

  /// Nom affiché au joueur si la partie est refusée (« Yopougon · Étape 2 »).
  /// Reste sur l'appareil : il n'est pas envoyé au serveur.
  final String? label;

  /// Corps envoyé au serveur : la partie, plus `client_id` et `played_at`.
  Map<String, dynamic> toUploadBody() => <String, dynamic>{
        ...payload,
        'client_id': clientId,
        'played_at': isoWithOffset(playedAt),
      };

  Map<String, dynamic> toJson() => <String, dynamic>{
        'client_id': clientId,
        'kind': kind.name,
        'played_at': isoWithOffset(playedAt),
        'payload': payload,
        if (label != null) 'label': label,
      };

  factory OfflineGame.fromJson(Map<String, dynamic> json) => OfflineGame(
        clientId: json['client_id'].toString(),
        kind: json['kind'] == 'campaign'
            ? OfflineGameKind.campaign
            : OfflineGameKind.quiz,
        // Reprend le fuseau du téléphone pour l'envoi ; une ancienne entrée
        // sans fuseau est déjà lue comme une heure locale.
        playedAt: DateTime.parse(json['played_at'].toString()).toLocal(),
        payload: Map<String, dynamic>.from(json['payload'] as Map),
        label: json['label']?.toString(),
      );
}

/// Date ISO 8601 avec le fuseau horaire, à la seconde :
/// `2026-12-07T18:42:10+00:00`. Une date UTC garde `+00:00`, une date locale
/// prend le décalage du téléphone.
String isoWithOffset(DateTime time) {
  final Duration offset = time.isUtc ? Duration.zero : time.timeZoneOffset;
  final int minutes = offset.inMinutes.abs();
  String two(int value) => value.toString().padLeft(2, '0');
  return '${time.year.toString().padLeft(4, '0')}-${two(time.month)}-'
      '${two(time.day)}T${two(time.hour)}:${two(time.minute)}:'
      '${two(time.second)}${offset.isNegative ? '-' : '+'}'
      '${two(minutes ~/ 60)}:${two(minutes % 60)}';
}
