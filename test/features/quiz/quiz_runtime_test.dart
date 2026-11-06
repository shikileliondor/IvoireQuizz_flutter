import 'package:flutter_test/flutter_test.dart';
import 'package:ivoire_quiz/features/quiz/models/quiz_runtime.dart';

void main() {
  test('affiche les aides dans toute partie en ligne même sans session', () {
    expect(shouldDisplayQuizHelpers(offline: false), isTrue);
    expect(shouldDisplayQuizHelpers(offline: true), isFalse);
  });

  group('QuizRuntimeConfig', () {
    test('lit la session, la durée, le solde et les aides du serveur', () {
      final config = QuizRuntimeConfig.fromPayload(<String, dynamic>{
        'data': <String, dynamic>{
          'game_session': <String, dynamic>{'id': 41},
          'seconds_per_question': 12,
          'coins_balance': 75,
          'helpers': <String, dynamic>{
            'hint': <String, dynamic>{'available': true, 'price': 20},
            'skip': <String, dynamic>{'available': true, 'price': 50},
          },
        },
      });

      expect(config.sessionId, 41);
      expect(config.secondsPerQuestion, 12);
      expect(config.coinsBalance, 75);
      expect(config.hint.price, 20);
      expect(config.skip.price, 50);
    });

    test('la durée de question priorise seconds_per_question', () {
      expect(
        questionDuration(<String, dynamic>{
          'seconds_per_question': 9,
          'time_limit': 20,
        }, fallback: 30),
        9,
      );
    });

    test('lit la configuration imbriquée du panel et le solde utilisateur', () {
      final config = QuizRuntimeConfig.fromPayload(<String, dynamic>{
        'data': <String, dynamic>{
          'session': <String, dynamic>{'id': 18},
          'user': <String, dynamic>{'coins': 240},
          'config': <String, dynamic>{
            'seconds_per_question': 10,
            'helpers': <String, dynamic>{
              'hint': <String, dynamic>{'enabled': true, 'cost': 15},
              'skip': <String, dynamic>{'enabled': true, 'cost': 30},
            },
          },
        },
      });

      expect(config.sessionId, 18);
      expect(config.secondsPerQuestion, 10);
      expect(config.coinsBalance, 240);
      expect(config.hint.price, 15);
      expect(config.skip.price, 30);
    });

    test('lit une liste helpers renvoyée par le panel', () {
      final config = QuizRuntimeConfig.fromPayload(<String, dynamic>{
        'session_id': 7,
        'helpers': <Map<String, dynamic>>[
          <String, dynamic>{'type': 'hint', 'available': true, 'price': 12},
          <String, dynamic>{'type': 'skip', 'available': true, 'price': 25},
        ],
      });

      expect(config.hint.price, 12);
      expect(config.skip.price, 25);
    });

    test('accepte des prix directs pour les aides', () {
      final config = QuizRuntimeConfig.fromPayload(<String, dynamic>{
        'session_id': 9,
        'helpers': <String, dynamic>{'hint': 10, 'skip': 20},
      });

      expect(config.hint.canUse(coins: 10), isTrue);
      expect(config.skip.canUse(coins: 20), isTrue);
    });

    test('lit les pièces quand data contient directement le joueur', () {
      final config = QuizRuntimeConfig.fromPayload(<String, dynamic>{
        'data': <String, dynamic>{
          'id': 3,
          'name': 'Awa',
          'coins': 180,
        },
      });

      expect(config.coinsBalance, 180);
    });

    test('le mode chrono ignore le time_limit historique de la question', () {
      expect(
        questionDurationForMode(
          <String, dynamic>{'time_limit': 20},
          mode: 'chrono',
          serverSecondsPerQuestion: 10,
          fallback: 20,
        ),
        10,
      );
    });
  });

  group('QuizHelperConfig', () {
    test('est désactivée si déjà utilisée ou solde insuffisant', () {
      const helper = QuizHelperConfig(available: true, price: 50);
      expect(helper.canUse(coins: 49), isFalse);
      expect(helper.canUse(coins: 50), isTrue);
      expect(helper.canUse(coins: 100, used: true), isFalse);
      expect(helper.canUse(coins: 100, busy: true), isFalse);
    });
  });

  group('QuizTimerState', () {
    test('reprendre un compteur conserve le temps restant', () {
      expect(timerStartSeconds(current: 6, duration: 20, reset: false), 6);
      expect(timerStartSeconds(current: 6, duration: 20, reset: true), 20);
    });

    test('ne décrémente pas pendant la pause puis reprend', () {
      final now = DateTime.utc(2026, 11, 5, 12);
      final paused = QuizTimerState(
          secondsLeft: 7, pausedUntil: now.add(const Duration(seconds: 2)));
      expect(paused.tick(now), paused);
      expect(paused.tick(now.add(const Duration(seconds: 3))).secondsLeft, 6);
    });

    test('verrouille les réponses à zéro', () {
      const timer = QuizTimerState(secondsLeft: 0);
      expect(timer.canAnswer, isFalse);
      expect(timer.tick(DateTime.utc(2026)).secondsLeft, 0);
    });
  });

  group('QuizHelperResult', () {
    test('lit uniquement le solde et la pause renvoyés par le serveur', () {
      final result = QuizHelperResult.fromJson(<String, dynamic>{
        'coins_balance': 44,
        'hint': 'Pense au centre du pays',
        'timer_paused_until': '2026-11-05T12:00:10Z',
      });

      expect(result.coinsBalance, 44);
      expect(result.hint, 'Pense au centre du pays');
      expect(result.timerPausedUntil, DateTime.utc(2026, 11, 5, 12, 0, 10));
    });

    test('refuse une réponse sans coins_balance', () {
      expect(
        () => QuizHelperResult.fromJson(<String, dynamic>{'hint': 'x'}),
        throwsFormatException,
      );
    });
  });

  test('une question passée produit une réponse à zéro point', () {
    expect(
      skippedAnswer(questionId: 7, responseTimeSeconds: 3),
      <String, dynamic>{
        'question_id': 7,
        'selected_option_id': null,
        'response_time_seconds': 3,
        'is_correct': false,
        'skipped': true,
        'score': 0,
      },
    );
  });
}
