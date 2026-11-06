import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// Slug de la catégorie Logos renvoyé par l'API. Elle est toujours reconnue
/// par ce slug, jamais par son id ni par son nom.
const String logoCategorySlug = 'logos';

const String logoLegalNotice =
    'Les marques et logos présentés appartiennent à leurs propriétaires '
    'respectifs et sont utilisés uniquement à des fins de quiz et '
    'd’identification.';

const ({Color bgColor, Color iconColor, IconData icon}) logoCategoryStyle = (
  bgColor: Color(0xFFE8F0FE),
  iconColor: Color(0xFF2563EB),
  icon: Icons.storefront_rounded,
);

bool isLogoCategory(Map<String, dynamic> category) =>
    category['slug']?.toString() == logoCategorySlug;

/// Vrai si un défi ou une question indique la catégorie Logos, sous la forme
/// `category: {slug}` ou `category_slug`.
bool hasLogoCategory(dynamic payload) {
  if (payload is! Map) return false;
  final dynamic category = payload['category'];
  final dynamic slug =
      category is Map ? category['slug'] : payload['category_slug'];
  return slug?.toString() == logoCategorySlug;
}

/// Place les Logos en tête, l'accueil n'affichant que les premières
/// catégories. La carte reste cachée tant qu'aucun logo n'est publié.
List<Map<String, dynamic>> withLogosFirst(
    List<Map<String, dynamic>> categories) {
  final logos = categories.where((category) {
    if (!isLogoCategory(category)) return false;
    final dynamic rawCount = category['questions_count'];
    if (rawCount == null) return true;
    final count =
        rawCount is num ? rawCount.toInt() : int.tryParse(rawCount.toString());
    return count == null || count > 0;
  });
  return <Map<String, dynamic>>[
    ...logos,
    ...categories.where((category) => !isLogoCategory(category)),
  ];
}

/// Ouvre une catégorie du lancement rapide. Pour les Logos, l'écran de
/// présentation affiche la mention légale à chaque entrée.
void openQuickLaunchCategory(
  BuildContext context,
  Map<String, dynamic> category,
  String mode,
) {
  if (mode == 'chrono') {
    context.push('/quiz/null/chrono');
    return;
  }
  if (!isLogoCategory(category)) {
    context.push('/quiz/${category['id']}/$mode');
    return;
  }
  context.push('/quiz/${category['id']}/$mode?slug=$logoCategorySlug');
}
