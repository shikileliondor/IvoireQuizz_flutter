/// Affiche un compteur (pièces, points) en format court pour les pastilles :
/// 9 999 → « 9999 », 12 590 → « 12,5k », 1 250 000 → « 1,2M ».
///
/// On tronque au lieu d'arrondir pour ne jamais afficher plus que le solde.
String compactCount(int value) {
  if (value < 10000) return '$value';
  if (value < 1000000) return _short(value, 1000, 'k');
  return _short(value, 1000000, 'M');
}

String _short(int value, int unit, String suffix) {
  final int whole = value ~/ unit;
  if (whole >= 100) return '$whole$suffix';
  final int tenth = (value % unit) * 10 ~/ unit;
  return tenth == 0 ? '$whole$suffix' : '$whole,$tenth$suffix';
}
