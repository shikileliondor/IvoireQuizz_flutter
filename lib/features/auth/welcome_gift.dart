import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/theme/app_theme.dart';
import '../result/widgets/result_celebration.dart';

/// Cadeau de bienvenue : le serveur crédite des pièces à la création d'un
/// compte et renvoie le solde déjà crédité dans `data.user.coins`. Un compte
/// neuf part de 0 pièce, ce solde EST donc le montant offert (0 = cadeau
/// désactivé dans l'admin).
///
/// L'écran d'inscription note le cadeau ([offerFromRegister] /
/// [offerFromGoogle]) ; l'accueil le consomme une seule fois ([take]).
class WelcomeGift {
  WelcomeGift._();

  static ({int coins, Map<String, dynamic> user})? _pending;

  /// Inscription par e-mail réussie (réponse `201`).
  static void offerFromRegister(dynamic responseData) =>
      _offer(responseData, requireCreated: false);

  /// Connexion Google : seulement si le compte vient d'être créé
  /// (`data.created = true`). Une reconnexion n'offre rien.
  static void offerFromGoogle(dynamic responseData) =>
      _offer(responseData, requireCreated: true);

  static void _offer(dynamic responseData, {required bool requireCreated}) {
    _pending = null;
    final dynamic data = responseData is Map ? responseData['data'] : null;
    if (data is! Map) return;
    if (requireCreated && data['created'] != true) return;

    final dynamic user = data['user'];
    if (user is! Map) return;
    final int coins = (user['coins'] as num?)?.toInt() ?? 0;
    if (coins <= 0) return;

    _pending = (coins: coins, user: Map<String, dynamic>.from(user));
  }

  /// Rend le cadeau en attente et l'oublie : il ne s'affiche qu'une fois.
  static ({int coins, Map<String, dynamic> user})? take() {
    final pending = _pending;
    _pending = null;
    return pending;
  }

  /// Oublie un cadeau en attente (tests, déconnexion).
  static void clear() => _pending = null;
}

/// « Bienvenue ! Tu reçois N pièces pour commencer ».
Future<void> showWelcomeGiftDialog(
  BuildContext context,
  int coins, {
  String title = 'Bienvenue !',
  String? message,
}) =>
    showDialog<void>(
      context: context,
      builder: (_) =>
          WelcomeGiftDialog(coins: coins, title: title, message: message),
    );

class WelcomeGiftDialog extends StatelessWidget {
  const WelcomeGiftDialog({
    super.key,
    required this.coins,
    this.title = 'Bienvenue !',
    this.message,
  });

  final int coins;
  final String title;

  /// Texte sous le montant ; par défaut « Tu reçois N pièces pour commencer ».
  final String? message;

  @override
  Widget build(BuildContext context) {
    final String unit = coins > 1 ? 'pièces' : 'pièce';
    final TextStyle amountStyle = GoogleFonts.nunito(
      fontSize: 44,
      fontWeight: FontWeight.w800,
      color: AppColors.coin,
      height: 1,
    );

    return Stack(
      children: <Widget>[
        AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          contentPadding: const EdgeInsets.fromLTRB(24, 28, 24, 8),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Container(
                width: 72,
                height: 72,
                decoration: const BoxDecoration(
                  color: AppColors.coinBackground,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.monetization_on_rounded,
                  color: AppColors.coin,
                  size: 44,
                ),
              )
                  .animate()
                  .scale(duration: 500.ms, curve: Curves.elasticOut)
                  .shake(delay: 500.ms, hz: 3, duration: 400.ms),
              const SizedBox(height: 16),
              Text(
                title,
                style: GoogleFonts.nunito(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 12),
              Text('+$coins', style: amountStyle).animate().custom(
                    delay: 300.ms,
                    duration: 1200.ms,
                    curve: Curves.easeOutCubic,
                    builder: (context, value, child) => Text(
                      '+${(coins * value).round()}',
                      style: amountStyle,
                    ),
                  ),
              const SizedBox(height: 12),
              Text(
                message ?? 'Tu reçois $coins $unit pour commencer',
                textAlign: TextAlign.center,
                style: GoogleFonts.nunito(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          actionsAlignment: MainAxisAlignment.center,
          actions: <Widget>[
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppColors.coin),
              onPressed: () => Navigator.pop(context),
              child: const Text('C’est parti !'),
            ),
          ],
        ),
        const Positioned.fill(child: ConfettiBurst(pieces: 70)),
      ],
    );
  }
}
