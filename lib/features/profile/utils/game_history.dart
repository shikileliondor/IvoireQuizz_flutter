// Historique des parties du profil : parties classiques (`GET /sessions`) et
// parties de Ligue (`GET /v1/league/games`), dans une seule liste.

const String leagueGamesPath = '/v1/league/games';
const int leagueGamesPerPage = 15;

const String _sourceKey = 'history_source';
const String _leagueSource = 'league';

/// Les parties de Ligue n'ont pas d'écran de détail : leur `game_id` n'est
/// pas un id de session et ne doit jamais servir à `/sessions/{id}` ni à
/// `/v1/game-sessions/{id}`.
bool isLeagueHistoryEntry(Map<String, dynamic> entry) =>
    entry[_sourceKey] == _leagueSource;

/// Parties de Ligue lues dans `data.games` de `GET /v1/league/games`.
/// `data` est le contenu de l'enveloppe (`envelope['data']`).
List<Map<String, dynamic>> parseLeagueGames(dynamic data) {
  final dynamic games = data is Map ? data['games'] : null;
  if (games is! List) return const <Map<String, dynamic>>[];
  return games
      .whereType<Map>()
      .map((game) => <String, dynamic>{
            ...Map<String, dynamic>.from(game),
            _sourceKey: _leagueSource,
          })
      .toList();
}

/// Date de fin d'une entrée, au format du serveur.
String? historyDate(Map<String, dynamic> entry) =>
    (entry['finished_at'] ?? entry['completed_at'] ?? entry['created_at'])
        ?.toString();

/// Points gagnés pendant la partie.
Object historyPoints(Map<String, dynamic> entry) => isLeagueHistoryEntry(entry)
    ? entry['total_points'] ?? entry['league_points'] ?? 0
    : entry['total_score'] ?? entry['points_earned'] ?? entry['score'] ?? 0;

/// Toutes les parties, de la plus récente à la plus ancienne. À date égale
/// ou inconnue, l'ordre reçu est gardé ; les entrées sans date vont à la fin.
List<Map<String, dynamic>> mergeGameHistory(
  List<Map<String, dynamic>> sessions,
  List<Map<String, dynamic>> leagueGames,
) {
  final List<Map<String, dynamic>> all = <Map<String, dynamic>>[
    ...sessions,
    ...leagueGames,
  ];
  final List<int> order = List<int>.generate(all.length, (i) => i);
  final List<DateTime?> dates =
      all.map((entry) => DateTime.tryParse(historyDate(entry) ?? '')).toList();
  order.sort((a, b) {
    final DateTime? dateA = dates[a];
    final DateTime? dateB = dates[b];
    if (dateA != null && dateB != null && dateA != dateB) {
      return dateB.compareTo(dateA);
    }
    if (dateA == null && dateB != null) return 1;
    if (dateA != null && dateB == null) return -1;
    return a.compareTo(b);
  });
  return <Map<String, dynamic>>[for (final int i in order) all[i]];
}
