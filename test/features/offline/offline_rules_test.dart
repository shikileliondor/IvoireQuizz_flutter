import 'package:flutter_test/flutter_test.dart';
import 'package:ivoire_quiz/features/offline/domain/offline_rules.dart';

void main() {
  test('victoire au seuil et déblocage du niveau suivant', () {
    final result = campaignOutcome(correct: 7, total: 10, passingScore: 70);
    expect(result.won, isTrue);
    final levels = unlockNextLevel([
      {'id': 1, 'order': 1, 'is_unlocked': true},
      {'id': 2, 'order': 2, 'is_unlocked': false},
    ], 1);
    expect(levels.first['is_completed'], isTrue);
    expect(levels.last['is_unlocked'], isTrue);
  });

  test('défaite sous le seuil', () {
    expect(
      campaignOutcome(correct: 6, total: 10, passingScore: 70).won,
      isFalse,
    );
  });

  test('une défaite retire une vie et la régénération respecte le temps', () {
    final now = DateTime.utc(2026, 12, 7, 10);
    final lost = const LocalLives(
      lives: 2,
      maxLives: 5,
      regenerationMinutes: 30,
    ).lose(now);
    expect(lost.lives, 1);
    expect(lost.regeneratedAt(now.add(const Duration(minutes: 29))).lives, 1);
    expect(lost.regeneratedAt(now.add(const Duration(minutes: 60))).lives, 3);
  });
}
