import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../core/notifications/push_notifications.dart';
import '../data/guest_auth_service.dart';

const Color _orange = Color(0xFFF77F00);
const Color _textGray = Color(0xFF6B7280);

/// `409 request_in_progress` : le premier envoi n'est pas encore terminé.
const String guestInProgressMessage = 'Réessaie dans un instant';

/// Premier lancement sans jeton : « Jouer maintenant » ou « J'ai déjà un
/// compte ».
class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key, this.service});

  final GuestAuthService? service;

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.white,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    ClipRRect(
                      borderRadius: BorderRadius.circular(20),
                      child: Image.asset(
                        'assets/avecfodn.jpeg',
                        width: 96,
                        height: 96,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'IvoireQuiz',
                      style: GoogleFonts.nunito(
                        fontSize: 30,
                        fontWeight: FontWeight.w800,
                        color: _orange,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Connais-tu vraiment la Côte d’Ivoire ?',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.nunito(fontSize: 15, color: _textGray),
                    ),
                    const SizedBox(height: 40),
                    GuestStartActions(service: service),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
}

/// Les deux choix du premier lancement, partagés avec la fin de l'accueil
/// (onboarding).
class GuestStartActions extends StatefulWidget {
  const GuestStartActions({super.key, this.service});

  final GuestAuthService? service;

  @override
  State<GuestStartActions> createState() => _GuestStartActionsState();
}

class _GuestStartActionsState extends State<GuestStartActions> {
  bool _loading = false;
  String? _error;

  Future<void> _playNow() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final GuestStartStatus status =
        await (widget.service ?? GuestAuthService()).createGuest();
    if (!mounted) return;
    switch (status) {
      case GuestStartStatus.created:
        unawaited(PushNotifications.registerDevice());
        context.go('/home');
        return;
      case GuestStartStatus.rateLimited:
        _error = 'Réessaie dans un moment';
      case GuestStartStatus.inProgress:
        _error = guestInProgressMessage;
      case GuestStartStatus.offline:
        _error = 'Connexion requise pour ta première partie';
      case GuestStartStatus.failed:
        _error = 'Impossible de lancer la partie. Réessaie.';
    }
    setState(() => _loading = false);
  }

  Future<void> _openLogin() async {
    await const FlutterSecureStorage()
        .write(key: 'onboarding_done', value: 'true');
    if (mounted) context.go('/auth?mode=login');
  }

  @override
  Widget build(BuildContext context) => Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (_error != null) ...<Widget>[
            Text(
              _error!,
              key: const Key('guest-start-error'),
              textAlign: TextAlign.center,
              style: GoogleFonts.nunito(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: const Color(0xFFEF4444),
              ),
            ),
            const SizedBox(height: 12),
          ],
          SizedBox(
            width: double.infinity,
            height: 56,
            child: ElevatedButton(
              key: const Key('play-now'),
              onPressed: _loading ? null : _playNow,
              style: ElevatedButton.styleFrom(
                backgroundColor: _orange,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              child: _loading
                  ? const SizedBox.square(
                      dimension: 22,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2,
                      ),
                    )
                  : Text(
                      'Jouer maintenant',
                      style: GoogleFonts.nunito(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: TextButton(
              key: const Key('have-account'),
              onPressed: _loading ? null : _openLogin,
              style: TextButton.styleFrom(foregroundColor: _orange),
              child: Text(
                'J’ai déjà un compte',
                style: GoogleFonts.nunito(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      );
}
