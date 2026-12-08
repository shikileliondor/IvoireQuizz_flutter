import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api_config.dart';

/// Modes activés ou masqués depuis l'admin Laravel
/// (`GET /v1/app-config`, réponse `data.campaign_enabled` et
/// `data.league_enabled`).
///
/// Sans réponse du serveur (hors ligne, ancienne version de l'API), l'app
/// garde la dernière valeur connue. Par défaut la Campagne est visible et la
/// Ligue masquée (serveur pas encore prêt).
class AppFeatures {
  AppFeatures._();

  static const String _campaignKey = 'feature_campaign_enabled';
  static const String _leagueKey = 'feature_league_enabled';

  static final ValueNotifier<bool> campaignEnabled = ValueNotifier<bool>(true);
  static final ValueNotifier<bool> leagueEnabled = ValueNotifier<bool>(false);

  /// Au démarrage, avant le premier écran.
  static Future<void> load() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    campaignEnabled.value = prefs.getBool(_campaignKey) ?? true;
    leagueEnabled.value = prefs.getBool(_leagueKey) ?? false;
  }

  /// Relit la configuration du serveur. Sans réponse valable, rien ne change.
  static Future<void> refresh({Dio? dio}) async {
    try {
      final Response<dynamic> response =
          await (dio ?? ApiConfig.createDio()).get<dynamic>('/v1/app-config');
      final dynamic body = response.data;
      final dynamic data = body is Map ? body['data'] : null;
      if (data is! Map) return;
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final dynamic campaign = data['campaign_enabled'];
      if (campaign is bool) {
        campaignEnabled.value = campaign;
        await prefs.setBool(_campaignKey, campaign);
      }
      final dynamic league = data['league_enabled'];
      if (league is bool) {
        leagueEnabled.value = league;
        await prefs.setBool(_leagueKey, league);
      }
    } catch (error) {
      debugPrint('[Config] non mise à jour : $error');
    }
  }
}
