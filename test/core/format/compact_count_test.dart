import 'package:flutter_test/flutter_test.dart';
import 'package:ivoire_quiz/core/format/compact_count.dart';

void main() {
  test('garde le nombre exact sous 10 000', () {
    expect(compactCount(0), '0');
    expect(compactCount(710), '710');
    expect(compactCount(9999), '9999');
  });

  test('passe en milliers avec une décimale tronquée', () {
    expect(compactCount(10000), '10k');
    expect(compactCount(12590), '12,5k');
    expect(compactCount(99999), '99,9k');
    expect(compactCount(250400), '250k');
    expect(compactCount(999999), '999k');
  });

  test('passe en millions', () {
    expect(compactCount(1000000), '1M');
    expect(compactCount(1250000), '1,2M');
    expect(compactCount(123000000), '123M');
  });
}
