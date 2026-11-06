import 'package:flutter/foundation.dart';

/// Nom public des joueurs : le pseudo choisi, sinon le prénom.
///
/// Règles du pseudo (identiques à celles de l'API) : 3 à 15 caractères,
/// lettres (accents compris), chiffres, `_` et `-`, sans espace.
const int pseudoMaxLength = 15;

final RegExp _pseudoPattern = RegExp(r'^[\p{L}\p{N}_-]{3,15}$', unicode: true);

const String pseudoRulesMessage =
    'Le pseudo doit contenir 3 à 15 caractères (lettres, chiffres, _ ou -).';

/// Message d'erreur si [raw] n'est pas un pseudo valide, sinon `null`.
String? validatePseudo(String? raw) {
  final String value = raw?.trim() ?? '';
  if (value.isEmpty) return 'Veuillez choisir un pseudo';
  return _pseudoPattern.hasMatch(value) ? null : pseudoRulesMessage;
}

/// Nom à afficher pour un joueur venant de l'API : `pseudo` en priorité,
/// sinon le premier mot du nom (jamais l'e-mail ni le nom complet).
String playerDisplayName(
  Map<dynamic, dynamic>? user, {
  String fallback = 'Joueur',
}) {
  if (user == null) return fallback;

  final String pseudo = user['pseudo']?.toString().trim() ?? '';
  if (pseudo.isNotEmpty) return pseudo;

  for (final String key in const <String>[
    'name',
    'full_name',
    'display_name',
    'username',
  ]) {
    final String value = user[key]?.toString().trim() ?? '';
    if (value.isNotEmpty) return _firstName(value);
  }

  return fallback;
}

String _firstName(String fullName) {
  final String first = fullName.split(RegExp(r'\s+')).first;
  return first[0].toUpperCase() + first.substring(1);
}

/// Prévient les écrans gardés en mémoire (accueil) qu'un nouveau pseudo
/// a été enregistré depuis le profil.
final ValueNotifier<String?> savedPseudoNotifier = ValueNotifier<String?>(null);
