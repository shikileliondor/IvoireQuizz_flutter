import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ivoire_quiz/features/help/models/help_content.dart';
import 'package:ivoire_quiz/features/help/screens/help_screen.dart';

void main() {
  test('chaque rubrique et chaque question fréquente est remplie', () {
    expect(helpSections, isNotEmpty);
    for (final HelpSection section in helpSections) {
      expect(section.title.trim(), isNotEmpty);
      expect(section.summary.trim(), isNotEmpty);
      expect(section.items, isNotEmpty, reason: section.title);
      for (final HelpItem item in section.items) {
        expect(item.title.trim(), isNotEmpty, reason: section.title);
        expect(item.text.trim(), isNotEmpty, reason: item.title);
      }
    }
    for (final HelpItem item in helpFaq) {
      expect(item.title.trim(), isNotEmpty);
      expect(item.text.trim(), isNotEmpty);
    }
  });

  test('l’aide couvre chaque partie du jeu', () {
    final String all = <String>[
      for (final HelpSection section in helpSections) ...<String>[
        section.title,
        for (final HelpItem item in section.items) '${item.title} ${item.text}',
      ],
    ].join(' ');

    for (final String topic in <String>[
      'Mode Chrono',
      'Questions du jour',
      'Logos',
      'Campagne',
      'Boss',
      'Indice',
      'Passer',
      'pièces',
      'bonus rapidité',
      'Code défi',
      'Cette semaine',
      'Reprendre ma partie',
      'hors ligne',
      'Accessibilité',
    ]) {
      expect(all, contains(topic), reason: topic);
    }
  });

  testWidgets('affiche l’essentiel puis déplie une rubrique', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: HelpScreen()));

    expect(find.text('Aide du jeu'), findsOneWidget);
    expect(find.text(helpQuickStart.first), findsOneWidget);

    final HelpSection helpers =
        helpSections.firstWhere((s) => s.title == 'Pièces et aides');
    final Finder title = find.text(helpers.title);
    await tester.scrollUntilVisible(title, 200);
    expect(find.text(helpers.items.first.text), findsNothing);

    await tester.tap(title);
    await tester.pumpAndSettle();

    expect(find.text(helpers.items.first.text), findsOneWidget);
  });
}
