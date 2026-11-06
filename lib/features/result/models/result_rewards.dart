import 'result_score.dart';

/// Récompenses accordées à la fin d'une partie. L'API utilise soit des champs
/// `*_earned`, soit un objet `rewards` selon le type de partie.
class ResultRewards {
  const ResultRewards({
    required this.xp,
    required this.coins,
    required this.gems,
  });

  factory ResultRewards.fromResultData(Map<String, dynamic> data) {
    final dynamic rawRewards = data['rewards'];
    final Map<dynamic, dynamic> rewards =
        rawRewards is Map ? rawRewards : const <dynamic, dynamic>{};

    int read(String earnedKey, String rewardKey) =>
        parseScoreValue(data[earnedKey]) ??
        parseScoreValue(rewards[rewardKey]) ??
        0;

    return ResultRewards(
      xp: read('xp_earned', 'xp'),
      coins: read('coins_earned', 'coins'),
      gems: read('gems_earned', 'gems'),
    );
  }

  final int xp;
  final int coins;
  final int gems;

  // Les gemmes sont conservées dans le contrat API mais masquées dans l'app.
  bool get isEmpty => xp == 0 && coins == 0;
}
