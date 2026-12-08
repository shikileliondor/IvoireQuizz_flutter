import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Compte invité : créé d'un geste (« Jouer maintenant »), sans e-mail ni mot
/// de passe. Son jeton est la seule clé du compte.
///
/// [isGuest] vient du serveur (`user.is_guest`) et reste connu hors ligne.
class GuestAccount {
  GuestAccount._();

  static const String _prefsKey = 'account_is_guest';

  static final ValueNotifier<bool> isGuest = ValueNotifier<bool>(false);

  /// Au démarrage, avant le premier écran.
  static Future<void> load() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    isGuest.value = prefs.getBool(_prefsKey) ?? false;
  }

  static Future<void> set(bool value) async {
    isGuest.value = value;
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefsKey, value);
  }

  /// Met à jour depuis un `user` renvoyé par le serveur. Sans clé
  /// `is_guest`, rien ne change.
  static Future<void> updateFromUser(Object? user) async {
    if (user is! Map || !user.containsKey('is_guest')) return;
    await set(user['is_guest'] == true);
  }

  static Future<void> clear() => set(false);
}

/// Rappels « Sauvegarde ta progression » hors Amis/Défis : après la première
/// victoire en Campagne et après la 3e partie terminée, une fois par jour au
/// plus.
class SaveReminder {
  SaveReminder._();

  static const String _gamesKey = 'guest_games_finished';
  static const String _campaignWinKey = 'guest_campaign_win_reminded';
  static const String _thirdGameKey = 'guest_third_game_reminded';
  static const String _lastShownKey = 'guest_save_reminder_day';

  /// À appeler à chaque fin de partie. `true` : afficher le rappel maintenant.
  static Future<bool> onGameFinished({
    required bool campaignWon,
    DateTime? now,
  }) async {
    if (!GuestAccount.isGuest.value) return false;
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final int games = (prefs.getInt(_gamesKey) ?? 0) + 1;
    await prefs.setInt(_gamesKey, games);

    // Un rappel non affiché (limite du jour) reste dû pour une autre partie.
    if (campaignWon && !prefs.containsKey(_campaignWinKey)) {
      await prefs.setBool(_campaignWinKey, false);
    }
    final bool campaignDue = prefs.getBool(_campaignWinKey) == false;
    final bool thirdGameDue =
        games >= 3 && !(prefs.getBool(_thirdGameKey) ?? false);
    if (!campaignDue && !thirdGameDue) return false;

    final DateTime today = now ?? DateTime.now();
    final String day = '${today.year}-${today.month}-${today.day}';
    if (prefs.getString(_lastShownKey) == day) return false;

    await prefs.setString(_lastShownKey, day);
    if (campaignDue) await prefs.setBool(_campaignWinKey, true);
    if (thirdGameDue) await prefs.setBool(_thirdGameKey, true);
    return true;
  }
}
