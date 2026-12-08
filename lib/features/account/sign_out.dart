import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../core/config/api_config.dart';
import '../../core/notifications/push_notifications.dart';
import '../offline/offline_coordinator.dart';
import 'guest_account.dart';

/// Déconnexion complète : appareil désinscrit des notifications, session
/// fermée côté serveur, puis tout ce que l'app garde pour le joueur effacé.
/// Pour un invité, le compte est perdu.
Future<void> signOut() async {
  const FlutterSecureStorage storage = FlutterSecureStorage();
  try {
    // Avant /auth/logout : la désinscription a besoin du jeton encore valide.
    await PushNotifications.unregisterDevice();
    final String? token = await storage.read(key: 'auth_token');
    await ApiConfig.createDio(authToken: token).post<dynamic>('/auth/logout');
  } catch (error) {
    debugPrint('LOGOUT ERROR: $error');
  } finally {
    await storage.deleteAll();
    await GuestAccount.clear();
    // La file et les paquets hors ligne appartiennent à ce joueur.
    await OfflineCoordinator.instance.clearUserData();
  }
}
