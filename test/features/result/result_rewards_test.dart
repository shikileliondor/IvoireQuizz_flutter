import 'package:flutter_test/flutter_test.dart';
import 'package:ivoire_quiz/features/result/models/result_rewards.dart';

void main() {
  test('lit les récompenses imbriquées d’une session classique', () {
    final rewards = ResultRewards.fromResultData(<String, dynamic>{
      'rewards': <String, dynamic>{'xp': 30, 'coins': 12, 'gems': 1},
    });

    expect(rewards.xp, 30);
    expect(rewards.coins, 12);
    expect(rewards.gems, 1);
    expect(rewards.isEmpty, isFalse);
  });

  test('lit les champs earned d’une partie de campagne', () {
    final rewards = ResultRewards.fromResultData(<String, dynamic>{
      'xp_earned': '50',
      'coins_earned': 20.0,
      'gems_earned': 2,
    });

    expect(rewards.xp, 50);
    expect(rewards.coins, 20);
    expect(rewards.gems, 2);
  });

  test('préfère les champs earned et reconnaît une absence de récompense', () {
    final rewards = ResultRewards.fromResultData(<String, dynamic>{
      'coins_earned': 8,
      'rewards': <String, dynamic>{'coins': 4},
    });
    final empty = ResultRewards.fromResultData(<String, dynamic>{});

    expect(rewards.coins, 8);
    expect(empty.isEmpty, isTrue);
  });

  test('une récompense uniquement en gemmes reste masquée', () {
    final rewards = ResultRewards.fromResultData(<String, dynamic>{
      'gems_earned': 3,
    });

    expect(rewards.gems, 3);
    expect(rewards.isEmpty, isTrue);
  });
}
