import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/audio/app_audio_controller.dart';
import '../../../core/celebrations/celebrations.dart';
import '../../../core/theme/app_theme.dart';
import '../../result/widgets/result_celebration.dart';
import '../data/collection_api.dart';
import '../screens/collection_screen.dart';
import 'collection_card_art.dart';

/// Cartes déjà annoncées sur ce téléphone.
const String announcedCardsKey = 'collection_announced_cards';

/// Un `/finish` rejoué renvoie les mêmes cartes : la date de déblocage
/// distingue aussi deux comptes sur le même téléphone.
String _announceId(CollectionCard card) =>
    '${card.id}:${card.unlockedAt?.toIso8601String() ?? ''}';

/// Cartes de [cards] pas encore annoncées ; elles sont marquées comme
/// annoncées tout de suite, même si l'annonce est interrompue.
Future<List<CollectionCard>> takeUnannouncedCards(
  List<CollectionCard> cards,
) async {
  if (cards.isEmpty) return const <CollectionCard>[];
  final SharedPreferences prefs = await SharedPreferences.getInstance();
  final List<String> seen =
      prefs.getStringList(announcedCardsKey) ?? <String>[];
  final List<CollectionCard> fresh = cards
      .where((CollectionCard card) => !seen.contains(_announceId(card)))
      .toList();
  if (fresh.isNotEmpty) {
    await prefs.setStringList(
      announcedCardsKey,
      <String>[...seen, ...fresh.map(_announceId)],
    );
  }
  return fresh;
}

/// Albums déjà annoncés pour une partie : un second /finish les renvoie.
const String announcedAlbumsKey = 'collection_announced_albums';

/// « Album complet ! » après la révélation des cartes, une fois par partie
/// et par album. Les pièces sont déjà créditées par le serveur.
Future<void> announceCompletedAlbums(
  BuildContext context, {
  required int gameId,
  required List<CompletedAlbum> albums,
}) async {
  if (albums.isEmpty) return;
  final SharedPreferences prefs = await SharedPreferences.getInstance();
  final List<String> seen =
      prefs.getStringList(announcedAlbumsKey) ?? <String>[];
  final List<CompletedAlbum> fresh = albums
      .where((CompletedAlbum album) => !seen.contains('$gameId:${album.type}'))
      .toList();
  if (fresh.isEmpty) return;
  await prefs.setStringList(announcedAlbumsKey, <String>[
    ...seen,
    for (final CompletedAlbum album in fresh) '$gameId:${album.type}',
  ]);
  if (!context.mounted) return;
  await Celebrations.show(context, <Celebration>[
    for (final CompletedAlbum album in fresh)
      Celebration(
        title: 'Album complet !',
        message: album.rewardCoins > 0
            ? '${album.name}\n+${album.rewardCoins} pièces'
            : album.name,
        icon: Icons.collections_bookmark_rounded,
        color: AppColors.coin,
        size: CelebrationSize.big,
        priority: 75,
      ),
  ]);
}

/// « Nouvelle carte ! » en plein écran, une fois par carte. Rend `true` si
/// le joueur a choisi « Voir ma collection ».
Future<bool> announceNewCards(
  BuildContext context,
  List<CollectionCard> cards,
) async {
  final List<CollectionCard> fresh = await takeUnannouncedCards(cards);
  if (fresh.isEmpty || !context.mounted) return false;
  // Une fenêtre à la fois, comme les autres félicitations.
  while (Celebrations.busy.value) {
    await Celebrations.idle();
  }
  Celebrations.busy.value = true;
  try {
    for (final CollectionCard card in fresh) {
      if (!context.mounted) return false;
      unawaited(AppAudioController.instance.playEffect(GameSound.victory));
      final bool? open = await showGeneralDialog<bool>(
        context: context,
        barrierDismissible: false,
        barrierColor: Colors.black87,
        pageBuilder: (_, __, ___) => _NewCardView(card: card),
      );
      if (open == true) return true;
    }
  } finally {
    Celebrations.busy.value = false;
  }
  return false;
}

class _NewCardView extends StatelessWidget {
  const _NewCardView({required this.card});

  final CollectionCard card;

  @override
  Widget build(BuildContext context) {
    final bool animate = !MediaQuery.of(context).disableAnimations;
    final Widget art = CollectionCardArt(card: card, width: 170);
    return Material(
      key: const Key('new-card-dialog'),
      color: Colors.transparent,
      child: Stack(
        children: <Widget>[
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: <Color>[rarityColor(card.rarity), AppColors.textDark],
              ),
            ),
          ),
          if (animate)
            const Positioned.fill(
              child: IgnorePointer(child: ConfettiBurst(pieces: 90)),
            ),
          SafeArea(
            child: Column(
              children: <Widget>[
                // Le texte défile, les boutons restent visibles.
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(28, 28, 28, 12),
                    children: <Widget>[
                      Text(
                        'Nouvelle carte !',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.nunito(
                          fontSize: 30,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 20),
                      Center(
                        child: animate
                            ? art.animate().scale(
                                duration: 600.ms, curve: Curves.elasticOut)
                            : art,
                      ),
                      const SizedBox(height: 20),
                      CollectionCardDetails(card: card, onDark: true),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(28, 8, 28, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      SizedBox(
                        height: 54,
                        child: ElevatedButton(
                          key: const Key('new-card-open-collection'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                          onPressed: () => Navigator.of(context).pop(true),
                          child: Text(
                            'Voir ma collection',
                            style: GoogleFonts.nunito(
                              fontSize: 17,
                              fontWeight: FontWeight.w900,
                              color: AppColors.textDark,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextButton(
                        key: const Key('new-card-continue'),
                        onPressed: () => Navigator.of(context).pop(false),
                        child: Text(
                          'Continuer',
                          style: GoogleFonts.nunito(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
