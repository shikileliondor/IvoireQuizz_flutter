import 'package:flutter_test/flutter_test.dart';
import 'package:ivoire_quiz/core/legal/legal_links.dart';

void main() {
  test('derives the public site from an API URL', () {
    expect(
      LegalLinks.siteBaseFor('https://example.ci/api'),
      'https://example.ci',
    );
    expect(
      LegalLinks.siteBaseFor('https://example.ci/api/'),
      'https://example.ci',
    );
  });

  test('does not alter a base URL without an API suffix', () {
    expect(
      LegalLinks.siteBaseFor('https://example.ci'),
      'https://example.ci',
    );
  });

  test('encodes the subject of a support email', () {
    expect(
      LegalLinks.supportMail('Suppression de mon compte'),
      contains('subject=Suppression%20de%20mon%20compte'),
    );
  });
}
