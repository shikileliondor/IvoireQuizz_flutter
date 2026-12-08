import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ivoire_quiz/features/home/utils/category_style.dart';
import 'package:ivoire_quiz/features/quiz/utils/logo_mode.dart';

IconData iconOf(String name) =>
    categoryIconFor(<String, dynamic>{'name': name});

void main() {
  test('icon follows the category name, accents and case ignored', () {
    expect(iconOf('Histoire'), Icons.history_edu_rounded);
    expect(iconOf('Géographie'), Icons.public_rounded);
    expect(iconOf('GASTRONOMIE'), Icons.restaurant_rounded);
    expect(iconOf('Cuisine ivoirienne'), Icons.restaurant_rounded);
    expect(iconOf('Sports'), Icons.sports_soccer_rounded);
    expect(iconOf('Football'), Icons.sports_soccer_rounded);
    expect(iconOf('Musique'), Icons.music_note_rounded);
    expect(iconOf('Cinéma & Séries'), Icons.movie_rounded);
    expect(iconOf('Proverbes'), Icons.format_quote_rounded);
    expect(iconOf('Langues locales'), Icons.translate_rounded);
    expect(iconOf('Politique'), Icons.how_to_vote_rounded);
    expect(iconOf('Économie'), Icons.trending_up_rounded);
    expect(iconOf('Agriculture'), Icons.agriculture_rounded);
    expect(iconOf('Faune'), Icons.pets_rounded);
    expect(iconOf('Sciences'), Icons.science_rounded);
    expect(iconOf('Santé'), Icons.medical_services_rounded);
    expect(iconOf('Traditions et coutumes'), Icons.theater_comedy_rounded);
    expect(iconOf('Culture ivoirienne'), Icons.theater_comedy_rounded);
  });

  test('more precise themes win over broader ones', () {
    expect(iconOf('Culture générale'), Icons.lightbulb_rounded);
    expect(iconOf('Histoire de la musique'), Icons.music_note_rounded);
    expect(iconOf('Art contemporain'), Icons.palette_rounded);
  });

  test('a keyword only matches the start of a word', () {
    // « rapide » ne doit pas devenir « rap », ni « moteur » un « mot ».
    expect(iconOf('Questions rapides'), Icons.quiz_rounded);
    expect(iconOf('Moteurs'), Icons.quiz_rounded);
  });

  test('unknown or missing name falls back to the quiz icon', () {
    expect(iconOf('Côte d’Ivoire'), Icons.quiz_rounded);
    expect(categoryIconFor(<String, dynamic>{}), Icons.quiz_rounded);
  });

  test('the slug is used when the name says nothing', () {
    expect(
      categoryIconFor(<String, dynamic>{'name': 'Thème 3', 'slug': 'histoire'}),
      Icons.history_edu_rounded,
    );
  });

  test('Logos keeps its own style', () {
    final style = categoryStyleFor(
        <String, dynamic>{'name': 'Logos', 'slug': logoCategorySlug}, 1);
    expect(style, logoCategoryStyle);
  });

  test('the same category keeps its icon whatever its position', () {
    final category = <String, dynamic>{'name': 'Musique'};
    expect(categoryStyleFor(category, 0).icon, Icons.music_note_rounded);
    expect(categoryStyleFor(category, 2).icon, Icons.music_note_rounded);
  });
}
