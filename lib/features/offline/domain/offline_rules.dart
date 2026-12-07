class CampaignOutcome {
  const CampaignOutcome({
    required this.won,
    required this.correct,
    required this.total,
    required this.accuracy,
  });
  final bool won;
  final int correct;
  final int total;
  final double accuracy;
}

CampaignOutcome campaignOutcome({
  required int correct,
  required int total,
  required num passingScore,
}) {
  final safeTotal = total < 0 ? 0 : total;
  final accuracy = safeTotal == 0 ? 0.0 : correct / safeTotal * 100;
  return CampaignOutcome(
    won: safeTotal > 0 && accuracy >= passingScore,
    correct: correct,
    total: safeTotal,
    accuracy: accuracy,
  );
}

List<Map<String, dynamic>> unlockNextLevel(
  List<Map<String, dynamic>> levels,
  int completedLevelId,
) {
  final copy = levels.map(Map<String, dynamic>.from).toList()
    ..sort((a, b) => _int(a['order']).compareTo(_int(b['order'])));
  final index =
      copy.indexWhere((level) => _int(level['id']) == completedLevelId);
  if (index < 0) return copy;
  copy[index]['is_completed'] = true;
  if (index + 1 < copy.length) copy[index + 1]['is_unlocked'] = true;
  return copy;
}

class LocalLives {
  const LocalLives({
    required this.lives,
    required this.maxLives,
    required this.regenerationMinutes,
    this.nextLifeAt,
  });
  final int lives;
  final int maxLives;
  final int regenerationMinutes;
  final DateTime? nextLifeAt;

  LocalLives regeneratedAt(DateTime now) {
    if (lives >= maxLives || nextLifeAt == null || now.isBefore(nextLifeAt!)) {
      return this;
    }
    if (regenerationMinutes <= 0) {
      return LocalLives(
        lives: maxLives,
        maxLives: maxLives,
        regenerationMinutes: regenerationMinutes,
      );
    }
    final step = Duration(minutes: regenerationMinutes);
    final gained = 1 + now.difference(nextLifeAt!).inMinutes ~/ step.inMinutes;
    final updated = (lives + gained).clamp(0, maxLives);
    return LocalLives(
      lives: updated,
      maxLives: maxLives,
      regenerationMinutes: regenerationMinutes,
      nextLifeAt: updated >= maxLives ? null : nextLifeAt!.add(step * gained),
    );
  }

  LocalLives lose(DateTime now) {
    final current = regeneratedAt(now);
    if (current.lives <= 0) return current;
    return LocalLives(
      lives: current.lives - 1,
      maxLives: current.maxLives,
      regenerationMinutes: current.regenerationMinutes,
      nextLifeAt: current.nextLifeAt ??
          now.add(Duration(minutes: current.regenerationMinutes)),
    );
  }
}

int _int(dynamic value) =>
    value is num ? value.toInt() : int.tryParse('$value') ?? 0;
