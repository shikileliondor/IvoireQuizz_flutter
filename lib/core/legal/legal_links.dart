import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/api_config.dart';

/// Pages du site public, servi par le backend Laravel sur le même domaine que
/// l'API. Toutes les URLs sont dérivées de [ApiConfig.apiBaseUrl] : aucune
/// adresse du site n'est écrite en dur ailleurs dans l'app.
class LegalLinks {
  LegalLinks._();

  static final String siteBase = siteBaseFor(ApiConfig.apiBaseUrl);

  static final String privacyPolicy = '$siteBase/confidentialite';
  static final String termsOfUse = '$siteBase/conditions-utilisation';
  static final String legalNotice = '$siteBase/mentions-legales';
  static final String brands = '$siteBase/mentions-legales#marques';

  /// Procédure de suppression de compte sans l'application.
  static final String accountDeletion = '$siteBase/suppression-compte';

  /// Adresse de contact facultative, fournie à la compilation avec
  /// `--dart-define=SUPPORT_EMAIL=contact@example.com`. Si elle est absente,
  /// l'app renvoie vers la procédure officielle du site.
  static const String supportEmail = String.fromEnvironment('SUPPORT_EMAIL');

  /// `mailto:` vers le support, avec un objet prérempli.
  static String supportMail(String subject) =>
      'mailto:$supportEmail?subject=${Uri.encodeComponent(subject)}';

  /// URL du site à partir de celle de l'API : `https://x.ci/api` donne
  /// `https://x.ci`.
  @visibleForTesting
  static String siteBaseFor(String apiBase) => apiBase
      .replaceFirst(RegExp(r'/+$'), '')
      .replaceFirst(RegExp(r'/api$'), '');
}

/// Ouvre [url] hors de l'app : navigateur pour une page, messagerie pour un
/// `mailto:`. Affiche un message si aucune app ne peut l'ouvrir.
Future<void> openExternalLink(BuildContext context, String url) async {
  final ScaffoldMessengerState? messenger = ScaffoldMessenger.maybeOf(context);
  bool opened = false;
  try {
    opened = await launchUrl(
      Uri.parse(url),
      mode: LaunchMode.externalApplication,
    );
  } catch (error) {
    debugPrint('[Liens] ouverture impossible : $error');
  }
  if (!opened) {
    messenger?.showSnackBar(
      const SnackBar(
        content: Text("Impossible d'ouvrir le lien. Réessayez plus tard."),
      ),
    );
  }
}
