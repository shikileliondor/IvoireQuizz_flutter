import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../core/theme/app_theme.dart';
import '../data/collection_api.dart';

Color rarityColor(CardRarity rarity) => switch (rarity) {
      CardRarity.common => const Color(0xFF64748B),
      CardRarity.rare => const Color(0xFF2563EB),
      CardRarity.epic => const Color(0xFF9333EA),
      CardRarity.legendary => const Color(0xFFD97706),
    };

String rarityLabel(CardRarity rarity) => switch (rarity) {
      CardRarity.common => 'Commune',
      CardRarity.rare => 'Rare',
      CardRarity.epic => 'Épique',
      CardRarity.legendary => 'Légendaire',
    };

/// Libellé d'un type de carte ; un type inconnu reste une « Carte ».
String cardTypeLabel(String type) => switch (type) {
      personalityType => 'Grande figure',
      monumentType => 'Lieu ou monument',
      traditionType => 'Tradition',
      _ => 'Carte',
    };

IconData cardTypeIcon(String type) => switch (type) {
      personalityType => Icons.person_rounded,
      monumentType => Icons.account_balance_rounded,
      traditionType => Icons.celebration_rounded,
      _ => Icons.style_rounded,
    };

/// Visuel d'une carte, au format 3:4. Gagnée : image, ou dégradé de la
/// couleur de rareté avec l'icône du type tant que `image_url` est vide.
/// Verrouillée : silhouette sombre et cadenas.
class CollectionCardArt extends StatelessWidget {
  const CollectionCardArt({super.key, required this.card, this.width = 120});

  final CollectionCard card;
  final double width;

  @override
  Widget build(BuildContext context) {
    final double height = width * 4 / 3;
    final Color color = rarityColor(card.rarity);
    final BorderRadius radius = BorderRadius.circular(width * 0.1);
    final Widget placeholder = card.unlocked
        ? _Placeholder(card: card, color: color, width: width)
        : _Silhouette(card: card, width: width);
    final String? image = card.unlocked ? card.imageUrl : null;
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        borderRadius: radius,
        border: Border.all(
          color: card.unlocked ? color : const Color(0xFF475569),
          width: width < 80 ? 2 : 3,
        ),
        boxShadow: card.unlocked && card.rarity != CardRarity.common
            ? <BoxShadow>[
                BoxShadow(
                  color: color.withValues(alpha: 0.35),
                  blurRadius: width * 0.12,
                ),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: image == null
            ? placeholder
            : Image.network(
                image,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => placeholder,
              ),
      ),
    );
  }
}

class _Placeholder extends StatelessWidget {
  const _Placeholder({
    required this.card,
    required this.color,
    required this.width,
  });

  final CollectionCard card;
  final Color color;
  final double width;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        key: Key('card-art-${card.type}-${card.rarity.name}'),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: <Color>[
              Color.lerp(color, Colors.white, 0.45)!,
              color,
              Color.lerp(color, AppColors.textDark, 0.35)!,
            ],
          ),
        ),
        child: Stack(
          children: <Widget>[
            // Reflet en diagonale : plus marqué pour les cartes rares.
            Positioned(
              left: -width * 0.3,
              top: width * 0.15,
              child: Transform.rotate(
                angle: -0.6,
                child: Container(
                  width: width * 1.6,
                  height: width * 0.18,
                  color: Colors.white.withValues(
                    alpha: card.rarity == CardRarity.common ? 0.08 : 0.18,
                  ),
                ),
              ),
            ),
            Center(
              child: Icon(
                cardTypeIcon(card.type),
                size: width * 0.5,
                color: Colors.white.withValues(alpha: 0.92),
              ),
            ),
            if (card.rarity == CardRarity.legendary ||
                card.rarity == CardRarity.epic)
              Positioned(
                top: width * 0.06,
                right: width * 0.06,
                child: Icon(
                  Icons.auto_awesome_rounded,
                  size: width * 0.16,
                  color: Colors.white,
                ),
              ),
          ],
        ),
      );
}

class _Silhouette extends StatelessWidget {
  const _Silhouette({required this.card, required this.width});

  final CollectionCard card;
  final double width;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        key: Key('card-art-locked-${card.id}'),
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: <Color>[Color(0xFF334155), Color(0xFF0F172A)],
          ),
        ),
        child: Stack(
          children: <Widget>[
            Center(
              child: Icon(
                cardTypeIcon(card.type),
                size: width * 0.5,
                color: Colors.black.withValues(alpha: 0.55),
              ),
            ),
            Positioned(
              bottom: width * 0.06,
              right: width * 0.06,
              child: Icon(
                Icons.lock_rounded,
                size: width * 0.16,
                color: Colors.white70,
              ),
            ),
          ],
        ),
      );
}

/// Pastille de rareté (couleur et libellé).
class RarityChip extends StatelessWidget {
  const RarityChip({super.key, required this.rarity, this.small = false});

  final CardRarity rarity;
  final bool small;

  @override
  Widget build(BuildContext context) {
    final Color color = rarityColor(rarity);
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: small ? 6 : 9,
        vertical: small ? 1 : 3,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        rarityLabel(rarity),
        style: GoogleFonts.nunito(
          fontSize: small ? 10.5 : 12,
          fontWeight: FontWeight.w900,
          color: color,
        ),
      ),
    );
  }
}
