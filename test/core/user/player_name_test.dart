import 'package:flutter_test/flutter_test.dart';
import 'package:ivoire_quiz/core/user/player_name.dart';

void main() {
  group('validatePseudo', () {
    test('accepte lettres accentuées, chiffres, _ et -', () {
      expect(validatePseudo('Aïcha'), isNull);
      expect(validatePseudo('Koné_225'), isNull);
      expect(validatePseudo('abc'), isNull);
      expect(validatePseudo('a-b_c'), isNull);
      expect(validatePseudo('abcdefghijklmno'), isNull); // 15
    });

    test('ignore les espaces autour', () {
      expect(validatePseudo('  Aya225  '), isNull);
    });

    test('refuse vide, trop court, trop long, espaces et symboles', () {
      expect(validatePseudo(null), isNotNull);
      expect(validatePseudo('   '), isNotNull);
      expect(validatePseudo('ab'), pseudoRulesMessage);
      expect(validatePseudo('abcdefghijklmnop'), pseudoRulesMessage); // 16
      expect(validatePseudo('Aya Koné'), pseudoRulesMessage);
      expect(validatePseudo('aya@225'), pseudoRulesMessage);
      expect(validatePseudo('aya.225'), pseudoRulesMessage);
    });
  });

  group('playerDisplayName', () {
    test('prend le pseudo en priorité', () {
      expect(
        playerDisplayName(<String, dynamic>{
          'pseudo': 'aya_225',
          'name': 'Aya Kouassi',
        }),
        'aya_225',
      );
    });

    test('sinon le prénom, avec majuscule', () {
      expect(
        playerDisplayName(<String, dynamic>{'name': 'Aya Kouassi'}),
        'Aya',
      );
      expect(
        playerDisplayName(
            <String, dynamic>{'pseudo': ' ', 'name': 'moreleffobi'}),
        'Moreleffobi',
      );
    });

    test('ne retombe jamais sur l’e-mail', () {
      expect(
        playerDisplayName(<String, dynamic>{'email': 'aya@example.com'}),
        'Joueur',
      );
      expect(playerDisplayName(null, fallback: 'Ami'), 'Ami');
    });
  });
}
