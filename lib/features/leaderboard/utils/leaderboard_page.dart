class LeaderboardPage {
  const LeaderboardPage({
    required this.data,
    required this.rows,
    required this.currentPage,
    required this.lastPage,
  });

  final Map<String, dynamic> data;
  final List<Map<String, dynamic>> rows;
  final int currentPage;
  final int lastPage;
}

LeaderboardPage parseLeaderboardPage(
  dynamic response, {
  required int requestedPage,
}) {
  if (response is! Map) {
    throw const FormatException('Réponse de classement invalide.');
  }
  final envelope = _map(response);
  final rawData = envelope['data'] ?? envelope;
  final data = rawData is Map ? _map(rawData) : <String, dynamic>{};

  final candidates = <dynamic>[
    data['leaderboard'],
    data['ranking'],
    data['rankings'],
    data['users'],
    data['players'],
    data['members'],
    data['items'],
    data['results'],
    data['data'],
    rawData,
  ];

  List<dynamic>? rawRows;
  Map<String, dynamic> pagination = data;
  for (final candidate in candidates) {
    if (candidate is List) {
      rawRows = candidate;
      break;
    }
    if (candidate is Map) {
      final map = _map(candidate);
      final nested = map['data'] ??
          map['ranking'] ??
          map['rankings'] ??
          map['users'] ??
          map['players'] ??
          map['members'] ??
          map['items'] ??
          map['results'];
      if (nested is List) {
        rawRows = nested;
        pagination = map['meta'] is Map ? _map(map['meta']) : map;
        break;
      }
    }
  }

  if (rawRows == null) {
    throw const FormatException('Liste de classement absente.');
  }
  final rows = rawRows
      .whereType<Map>()
      .map((item) => _map(item))
      .toList(growable: false);

  return LeaderboardPage(
    data: data,
    rows: rows,
    currentPage: _int(pagination['current_page']) ?? requestedPage,
    lastPage: _int(pagination['last_page']) ?? requestedPage,
  );
}

Map<String, dynamic> _map(Map<dynamic, dynamic> value) => value.map(
      (key, dynamic item) => MapEntry(key.toString(), item),
    );

int? _int(dynamic value) =>
    value is num ? value.toInt() : int.tryParse(value?.toString() ?? '');
