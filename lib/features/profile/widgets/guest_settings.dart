import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../account/sign_out.dart';
import 'profile_menu.dart';

const Color _orange = Color(0xFFF77F00);

/// Bas de l'onglet Profil d'un invité : réglages, aide, infos légales et
/// « Quitter quand même ».
class GuestSettingsLink extends StatelessWidget {
  const GuestSettingsLink({super.key});

  @override
  Widget build(BuildContext context) => Center(
        child: TextButton.icon(
          key: const Key('guest-settings-link'),
          onPressed: () => showProfileSheet<void>(
            context,
            title: 'Réglages et aide',
            child: _GuestSettingsPanel(parentContext: context),
          ),
          icon: const Icon(Icons.settings_outlined, color: _orange),
          label: Text(
            'Réglages et aide  ›',
            style: GoogleFonts.nunito(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: _orange,
            ),
          ),
        ),
      );
}

class _GuestSettingsPanel extends StatelessWidget {
  const _GuestSettingsPanel({required this.parentContext});

  /// Contexte de l'onglet : la feuille se ferme avant d'ouvrir autre chose.
  final BuildContext parentContext;

  void _open(BuildContext sheetContext, void Function() action) {
    Navigator.of(sheetContext).pop();
    action();
  }

  Future<void> _confirmQuit() async {
    final bool? quit = await showDialog<bool>(
      context: parentContext,
      builder: (dialogContext) => AlertDialog(
        content: const Text(
          'Tu vas perdre ta progression. Sauvegarde ton compte avant.',
        ),
        actions: <Widget>[
          TextButton(
            key: const Key('guest-quit-confirm'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Quitter quand même'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: _orange),
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Sauvegarder'),
          ),
        ],
      ),
    );
    if (quit != true) return;
    await signOut();
    if (parentContext.mounted) parentContext.go('/welcome');
  }

  @override
  Widget build(BuildContext context) => ProfileMenuGroup(
        title: 'Réglages',
        children: <Widget>[
          ProfileMenuTile(
            icon: Icons.volume_up_rounded,
            title: 'Son',
            subtitle: 'Musique et effets sonores',
            onTap: () => _open(
              context,
              () => showProfileSheet<void>(
                parentContext,
                title: 'Son',
                child: const AudioSettingsPanel(),
              ),
            ),
          ),
          ProfileMenuTile(
            icon: Icons.accessibility_new_rounded,
            title: 'Accessibilité',
            subtitle: 'Taille du texte, contraste, animations',
            onTap: () => _open(
              context,
              () => showProfileSheet<void>(
                parentContext,
                title: 'Accessibilité',
                subtitle: 'Réglages d’affichage',
                child: const AccessibilitySettingsPanel(),
              ),
            ),
          ),
          ProfileMenuTile(
            icon: Icons.menu_book_rounded,
            title: 'Aide du jeu',
            subtitle: 'Règles, modes, pièces, Campagne, questions fréquentes',
            onTap: () => _open(context, () => parentContext.push('/help')),
          ),
          ProfileMenuTile(
            icon: Icons.gavel_rounded,
            title: 'Informations légales',
            subtitle: 'Confidentialité, conditions, mentions légales',
            onTap: () => _open(
              context,
              () => showProfileSheet<void>(
                parentContext,
                title: 'Informations légales',
                child: const LegalLinksPanel(),
              ),
            ),
          ),
          ProfileMenuTile(
            icon: Icons.logout_rounded,
            title: 'Quitter quand même',
            subtitle: 'Sans sauvegarde, ta progression est perdue',
            onTap: () => _open(context, _confirmQuit),
          ),
        ],
      );
}
