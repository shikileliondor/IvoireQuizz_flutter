import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../offline/offline_coordinator.dart';
import '../quiz/screens/quiz_screen.dart' show activeQuizDraftNotifier;
import 'guest_account.dart';

/// Méthode de connexion du joueur sur cet appareil. La suppression de compte
/// demande le mot de passe, que les comptes Google n'ont pas.
enum AuthMethod { password, google }

/// Ce que l'app garde sur l'appareil pour la session du joueur.
class AccountSession {
  AccountSession._();

  static const FlutterSecureStorage _storage = FlutterSecureStorage();
  static const String _tokenKey = 'auth_token';
  static const String _authMethodKey = 'auth_method';

  /// Données du joueur dans les préférences. Les réglages de l'appareil (son,
  /// accessibilité) ne lui sont pas liés et restent en place.
  static const List<String> _userPreferenceKeys = <String>[
    'home_cache',
    'active_quiz_draft',
    'offline_results',
  ];
  static const String _quizCachePrefix = 'quiz_cache_';

  /// À appeler après chaque connexion réussie.
  static Future<void> saveAuthMethod(AuthMethod method) =>
      _storage.write(key: _authMethodKey, value: method.name);

  /// `null` pour une session ouverte avant que l'app ne l'enregistre.
  static Future<AuthMethod?> readAuthMethod() async {
    final String? value = await _storage.read(key: _authMethodKey);
    for (final AuthMethod method in AuthMethod.values) {
      if (method.name == value) return method;
    }
    return null;
  }

  /// Déconnexion locale, sans appel au serveur (session expirée).
  static Future<void> clearCredentials() async {
    await _storage.delete(key: _tokenKey);
    await _storage.delete(key: _authMethodKey);
    await GuestAccount.clear();
  }

  /// Efface la session et tout ce que l'app a mis en cache pour le joueur :
  /// accueil, partie en cours, résultats hors ligne et questions.
  static Future<void> clearLocalData() async {
    await clearCredentials();
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    for (final String key in prefs.getKeys().toList()) {
      if (_userPreferenceKeys.contains(key) ||
          key.startsWith(_quizCachePrefix)) {
        await prefs.remove(key);
      }
    }
    activeQuizDraftNotifier.value = null;
    await OfflineCoordinator.instance.clearUserData();
  }
}
