import 'package:flutter/material.dart';

import '../../quiz/utils/logo_mode.dart';

typedef CategoryStyle = ({Color bgColor, Color iconColor, IconData icon});

const Color _orangeBg = Color(0xFFFFF3E8);
const Color _orange = Color(0xFFF77F00);
const Color _greenBg = Color(0xFFE8F5E9);
const Color _green = Color(0xFF22C55E);
const Color _yellowBg = Color(0xFFFFFDE8);
const Color _yellow = Color(0xFFFFB300);

/// Icône d'une catégorie selon son nom (ou son slug). L'ordre compte : le
/// premier thème reconnu l'emporte, les plus précis passent donc en premier.
/// Un mot-clé reconnaît tout mot qui commence par lui (« sport » → « sports »).
const List<({List<String> keywords, IconData icon})> _themes = [
  (keywords: ['culture generale', 'general'], icon: Icons.lightbulb_rounded),
  (keywords: ['logo', 'marque'], icon: Icons.storefront_rounded),
  (
    keywords: ['agricult', 'cacao', 'recolte', 'plantation'],
    icon: Icons.agriculture_rounded
  ),
  (
    keywords: [
      'cuisin',
      'gastronom',
      'recette',
      'mets',
      'plats',
      'aliment',
      'nourriture',
      'boisson'
    ],
    icon: Icons.restaurant_rounded
  ),
  (
    keywords: [
      'foot',
      'sport',
      'coupe d afrique',
      'elephants',
      'athlet',
      'basket',
      'olymp'
    ],
    icon: Icons.sports_soccer_rounded
  ),
  (
    keywords: [
      'musi',
      'chanson',
      'chanteur',
      'zouglou',
      'coupe decale',
      'danse'
    ],
    icon: Icons.music_note_rounded
  ),
  (
    keywords: ['cinema', 'film', 'serie', 'acteur', 'television'],
    icon: Icons.movie_rounded
  ),
  (
    keywords: ['proverbe', 'dicton', 'expression', 'citation'],
    icon: Icons.format_quote_rounded
  ),
  (
    keywords: [
      'langue',
      'nouchi',
      'dialecte',
      'vocabulaire',
      'mots',
      'grammaire',
      'francais'
    ],
    icon: Icons.translate_rounded
  ),
  (
    keywords: ['histo', 'independance', 'colon'],
    icon: Icons.history_edu_rounded
  ),
  (keywords: ['patrimoine', 'monument'], icon: Icons.account_balance_rounded),
  (keywords: ['tourism', 'voyage'], icon: Icons.travel_explore_rounded),
  (
    keywords: ['ville', 'commune', 'quartier', 'region'],
    icon: Icons.location_city_rounded
  ),
  (keywords: ['drapeau', 'pays', 'capitale'], icon: Icons.flag_rounded),
  (
    keywords: ['geo', 'carte', 'monde', 'continent', 'afrique'],
    icon: Icons.public_rounded
  ),
  (
    keywords: [
      'politi',
      'president',
      'gouvern',
      'institution',
      'election',
      'citoyen'
    ],
    icon: Icons.how_to_vote_rounded
  ),
  (
    keywords: [
      'econom',
      'financ',
      'argent',
      'monnaie',
      'entreprise',
      'business',
      'commerce'
    ],
    icon: Icons.trending_up_rounded
  ),
  (keywords: ['animaux', 'animal', 'faune'], icon: Icons.pets_rounded),
  (
    keywords: ['nature', 'flore', 'environnement', 'ecolog', 'plante', 'foret'],
    icon: Icons.eco_rounded
  ),
  (keywords: ['math', 'calcul', 'logique'], icon: Icons.calculate_rounded),
  (
    keywords: ['scien', 'physique', 'chimie', 'biolog', 'astronom', 'espace'],
    icon: Icons.science_rounded
  ),
  (
    keywords: ['techno', 'informatique', 'numerique', 'internet', 'digital'],
    icon: Icons.computer_rounded
  ),
  (
    keywords: ['sante', 'medec', 'corps humain', 'hygiene'],
    icon: Icons.medical_services_rounded
  ),
  (
    keywords: ['relig', 'spiritu', 'croyance', 'foi'],
    icon: Icons.self_improvement_rounded
  ),
  (
    keywords: [
      'litter',
      'livre',
      'ecrivain',
      'auteur',
      'poesie',
      'contes',
      'conteur'
    ],
    icon: Icons.auto_stories_rounded
  ),
  (keywords: ['art', 'peint', 'sculpt', 'dessin'], icon: Icons.palette_rounded),
  (
    keywords: ['mode', 'vetement', 'pagne', 'tenue', 'beaute', 'coiffure'],
    icon: Icons.checkroom_rounded
  ),
  (keywords: ['ethni', 'peuple', 'tribus'], icon: Icons.groups_rounded),
  (
    keywords: [
      'tradition',
      'coutume',
      'culture',
      'masque',
      'rite',
      'fete',
      'festival'
    ],
    icon: Icons.theater_comedy_rounded
  ),
  (
    keywords: ['personnalit', 'celebrit', 'star', 'people', 'icone'],
    icon: Icons.stars_rounded
  ),
  (
    keywords: ['actualit', 'info', 'media', 'presse', 'journal'],
    icon: Icons.newspaper_rounded
  ),
  (
    keywords: ['educa', 'ecole', 'enseign', 'universit'],
    icon: Icons.school_rounded
  ),
  (
    keywords: ['transport', 'route', 'vehicule', 'voiture'],
    icon: Icons.directions_bus_rounded
  ),
  (keywords: ['jeu', 'divertis', 'loisir'], icon: Icons.sports_esports_rounded),
];

/// Style d'une catégorie : l'icône suit son nom, la couleur alterne selon la
/// position dans la liste.
CategoryStyle categoryStyleFor(Map<String, dynamic> category, int index) {
  if (isLogoCategory(category)) return logoCategoryStyle;
  final icon = categoryIconFor(category);
  switch (index % 3) {
    case 0:
      return (bgColor: _orangeBg, iconColor: _orange, icon: icon);
    case 1:
      return (bgColor: _greenBg, iconColor: _green, icon: icon);
    default:
      return (bgColor: _yellowBg, iconColor: _yellow, icon: icon);
  }
}

/// Icône qui correspond au nom de la catégorie, ou une icône de quiz neutre
/// si aucun thème n'est reconnu.
IconData categoryIconFor(Map<String, dynamic> category) {
  final words = _words('${category['name'] ?? ''} ${category['slug'] ?? ''}');
  final text = words.join(' ');
  for (final theme in _themes) {
    for (final keyword in theme.keywords) {
      final matches = keyword.contains(' ')
          ? text.contains(keyword)
          : words.any((word) => word.startsWith(keyword));
      if (matches) return theme.icon;
    }
  }
  return Icons.quiz_rounded;
}

const Map<String, String> _accents = {
  'à': 'a',
  'â': 'a',
  'ä': 'a',
  'á': 'a',
  'ç': 'c',
  'é': 'e',
  'è': 'e',
  'ê': 'e',
  'ë': 'e',
  'î': 'i',
  'ï': 'i',
  'í': 'i',
  'ô': 'o',
  'ö': 'o',
  'ó': 'o',
  'ù': 'u',
  'û': 'u',
  'ü': 'u',
  'ú': 'u',
  'ÿ': 'y',
  'œ': 'oe',
  'æ': 'ae',
};

/// Mots en minuscules, sans accents ; tirets, apostrophes et ponctuation
/// séparent les mots.
List<String> _words(String raw) {
  final buffer = StringBuffer();
  for (final char in raw.toLowerCase().split('')) {
    buffer.write(_accents[char] ?? char);
  }
  return buffer
      .toString()
      .split(_separator)
      .where((word) => word.isNotEmpty)
      .toList();
}

final RegExp _separator = RegExp('[^a-z0-9]+');
