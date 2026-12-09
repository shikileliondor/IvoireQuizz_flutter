import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show SliverConstraints;
import 'package:google_fonts/google_fonts.dart';

import '../../../core/theme/app_theme.dart';
import '../data/collection_api.dart';
import '../widgets/collection_card_art.dart';

/// Album des cartes gagnées en Ligue (`GET /v1/collection`).
class CollectionScreen extends StatefulWidget {
  const CollectionScreen({super.key, this.api});

  final CollectionApi? api;

  @override
  State<CollectionScreen> createState() => _CollectionScreenState();
}

class _CollectionScreenState extends State<CollectionScreen> {
  late final CollectionApi _api = widget.api ?? CollectionApi();
  CollectionAlbum? _album;
  String? _error;

  /// Type d'album affiché ; `null` : toutes les cartes.
  String? _filter;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final CollectionAlbum album = await _api.fetchAlbum();
      if (mounted) setState(() => _album = album);
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error is DioException && error.response == null
          ? 'Connexion requise pour voir ta collection.'
          : 'Impossible de charger ta collection. Réessaie.');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBar(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          centerTitle: false,
          title: Text(
            'Ma collection',
            style: GoogleFonts.nunito(
              fontSize: 18,
              fontWeight: FontWeight.w900,
              color: AppColors.textDark,
            ),
          ),
        ),
        body: SafeArea(child: _body()),
      );

  Widget _body() {
    final CollectionAlbum? album = _album;
    if (album == null && _error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton(
                style:
                    FilledButton.styleFrom(backgroundColor: AppColors.orange),
                onPressed: _load,
                child: const Text('Réessayer'),
              ),
            ],
          ),
        ),
      );
    }
    if (album == null) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.orange),
      );
    }
    final List<CollectionCard> cards = _filter == null
        ? album.cards
        : album.cards
            .where((CollectionCard card) => card.type == _filter)
            .toList();
    return RefreshIndicator(
      color: AppColors.orange,
      onRefresh: _load,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: <Widget>[
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
            sliver: SliverToBoxAdapter(child: _header(album)),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
            sliver: SliverLayoutBuilder(
              builder: (BuildContext context, SliverConstraints constraints) {
                const double spacing = 14;
                final int columns = constraints.crossAxisExtent > 560 ? 3 : 2;
                final double width =
                    (constraints.crossAxisExtent - spacing * (columns - 1)) /
                        columns;
                // Visuel 3:4, puis nom, rareté, règle et progression.
                final double extent =
                    width * 4 / 3 + MediaQuery.textScalerOf(context).scale(128);
                return SliverGrid(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: columns,
                    mainAxisSpacing: spacing,
                    crossAxisSpacing: spacing,
                    mainAxisExtent: extent,
                  ),
                  delegate: SliverChildBuilderDelegate(
                    (BuildContext context, int index) => _CardTile(
                      card: cards[index],
                      onTap: () =>
                          showCollectionCardSheet(context, cards[index]),
                    ),
                    childCount: cards.length,
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _header(CollectionAlbum album) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (album.intro.isNotEmpty) ...<Widget>[
            Text(
              album.intro,
              style: GoogleFonts.nunito(
                fontSize: 14,
                height: 1.35,
                fontWeight: FontWeight.w700,
                color: AppColors.textGray,
              ),
            ),
            const SizedBox(height: 12),
          ],
          Row(
            children: <Widget>[
              const Icon(Icons.style_rounded, color: AppColors.orange),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  '${album.unlockedCount}/${album.total} cartes',
                  key: const Key('collection-count'),
                  style: GoogleFonts.nunito(
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                    color: AppColors.textDark,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: album.total == 0 ? 0 : album.unlockedCount / album.total,
              minHeight: 6,
              backgroundColor: AppColors.neutral,
              color: AppColors.orange,
            ),
          ),
          for (final CollectionAlbumInfo info in album.albums) ...<Widget>[
            const SizedBox(height: 10),
            _AlbumProgress(info: info),
          ],
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: <Widget>[
              _filterChip('Toutes', null),
              for (final (String type, String name) in _albumTypes(album))
                _filterChip(name, type),
            ],
          ),
        ],
      );

  /// Albums annoncés par le serveur ; à défaut, types des cartes reçues.
  List<(String, String)> _albumTypes(CollectionAlbum album) {
    if (album.albums.isNotEmpty) {
      return <(String, String)>[
        for (final CollectionAlbumInfo info in album.albums)
          (info.type, info.name.isEmpty ? cardTypeLabel(info.type) : info.name),
      ];
    }
    return <(String, String)>[
      for (final String type
          in album.cards.map((CollectionCard card) => card.type).toSet())
        (type, cardTypeLabel(type)),
    ];
  }

  Widget _filterChip(String label, String? type) => ChoiceChip(
        key: Key('collection-filter-${type ?? 'all'}'),
        label: Text(label),
        selected: _filter == type,
        selectedColor: AppColors.orange.withValues(alpha: 0.15),
        onSelected: (_) => setState(() => _filter = type),
      );
}

/// Un album : nom, progression x/10, récompense une fois complet.
class _AlbumProgress extends StatelessWidget {
  const _AlbumProgress({required this.info});

  final CollectionAlbumInfo info;

  @override
  Widget build(BuildContext context) {
    final String reward = info.rewardCoins > 0
        ? 'Complet · +${info.rewardCoins} pièces'
        : 'Complet';
    return Row(
      key: Key('collection-album-${info.type}'),
      children: <Widget>[
        Icon(
          cardTypeIcon(info.type),
          size: 18,
          color: info.completed ? AppColors.correct : AppColors.textGray,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      info.name,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.nunito(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textDark,
                      ),
                    ),
                  ),
                  Text(
                    info.completed
                        ? reward
                        : '${info.unlockedCount}/${info.total}',
                    style: GoogleFonts.nunito(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w900,
                      color: info.completed
                          ? AppColors.correct
                          : AppColors.textGray,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: LinearProgressIndicator(
                  value: info.total == 0
                      ? 0
                      : (info.unlockedCount / info.total).clamp(0.0, 1.0),
                  minHeight: 4,
                  backgroundColor: AppColors.neutral,
                  color: info.completed ? AppColors.correct : AppColors.orange,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _CardTile extends StatelessWidget {
  const _CardTile({required this.card, required this.onTap});

  final CollectionCard card;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final CardProgress? progress = card.progress;
    return InkWell(
      key: Key('collection-card-${card.id}'),
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          LayoutBuilder(
            builder: (BuildContext context, BoxConstraints constraints) =>
                CollectionCardArt(card: card, width: constraints.maxWidth),
          ),
          const SizedBox(height: 8),
          Text(
            card.name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.nunito(
              fontSize: 14,
              height: 1.2,
              fontWeight: FontWeight.w900,
              color: card.unlocked ? AppColors.textDark : AppColors.textGray,
            ),
          ),
          const SizedBox(height: 4),
          RarityChip(rarity: card.rarity, small: true),
          if (!card.unlocked) ...<Widget>[
            const SizedBox(height: 6),
            Expanded(
              child: Text(
                card.howToUnlock,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.nunito(
                  fontSize: 11.5,
                  height: 1.25,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textGray,
                ),
              ),
            ),
            if (progress != null) _ProgressBar(progress: progress),
          ],
        ],
      ),
    );
  }
}

class _ProgressBar extends StatelessWidget {
  const _ProgressBar({required this.progress});

  final CardProgress progress;

  @override
  Widget build(BuildContext context) => Row(
        children: <Widget>[
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: progress.ratio,
                minHeight: 5,
                backgroundColor: AppColors.neutral,
                color: AppColors.orange,
              ),
            ),
          ),
          const SizedBox(width: 6),
          Text(
            '${progress.current}/${progress.target}',
            style: GoogleFonts.nunito(
              fontSize: 11,
              fontWeight: FontWeight.w900,
              color: AppColors.textGray,
            ),
          ),
        ],
      );
}

/// Fiche d'une carte. Gagnée : description et « Le savais-tu ? ».
/// Verrouillée : comment la gagner et la progression.
Future<void> showCollectionCardSheet(
  BuildContext context,
  CollectionCard card,
) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (BuildContext context) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.75,
        maxChildSize: 0.92,
        builder: (BuildContext context, ScrollController controller) =>
            ListView(
          key: const Key('collection-card-sheet'),
          controller: controller,
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 32),
          children: <Widget>[
            Center(child: CollectionCardArt(card: card, width: 150)),
            const SizedBox(height: 16),
            CollectionCardDetails(card: card),
          ],
        ),
      ),
    );

/// Nom, rareté, type, puis l'histoire (ou la règle si la carte est
/// verrouillée). [onDark] : texte clair, pour l'annonce de fin de partie.
class CollectionCardDetails extends StatelessWidget {
  const CollectionCardDetails({
    super.key,
    required this.card,
    this.onDark = false,
  });

  final CollectionCard card;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final Color text = onDark ? Colors.white : AppColors.textDark;
    final Color soft = onDark ? Colors.white70 : AppColors.textGray;
    final CardProgress? progress = card.progress;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(
          card.name,
          textAlign: TextAlign.center,
          style: GoogleFonts.nunito(
            fontSize: 22,
            fontWeight: FontWeight.w900,
            color: text,
          ),
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            onDark
                ? Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      rarityLabel(card.rarity),
                      style: GoogleFonts.nunito(
                        fontSize: 12,
                        fontWeight: FontWeight.w900,
                        color: rarityColor(card.rarity),
                      ),
                    ),
                  )
                : RarityChip(rarity: card.rarity),
            const SizedBox(width: 8),
            Icon(cardTypeIcon(card.type), size: 16, color: soft),
            const SizedBox(width: 3),
            Flexible(
              child: Text(
                cardTypeLabel(card.type),
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.nunito(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: soft,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        if (card.unlocked) ...<Widget>[
          if (card.description != null)
            Text(
              card.description!,
              style: GoogleFonts.nunito(
                fontSize: 15,
                height: 1.4,
                fontWeight: FontWeight.w600,
                color: text,
              ),
            ),
          if (card.funFact != null) ...<Widget>[
            const SizedBox(height: 14),
            Container(
              key: const Key('collection-fun-fact'),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: onDark
                    ? Colors.white.withValues(alpha: 0.12)
                    : const Color(0xFFFFF3E8),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Icon(
                        Icons.lightbulb_rounded,
                        size: 18,
                        color: onDark ? AppColors.gold : AppColors.orange,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Le savais-tu ?',
                        style: GoogleFonts.nunito(
                          fontSize: 14,
                          fontWeight: FontWeight.w900,
                          color: onDark ? AppColors.gold : AppColors.orange,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    card.funFact!,
                    style: GoogleFonts.nunito(
                      fontSize: 14,
                      height: 1.35,
                      fontWeight: FontWeight.w600,
                      color: text,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ] else ...<Widget>[
          Text(
            'Comment la gagner',
            style: GoogleFonts.nunito(
              fontSize: 14,
              fontWeight: FontWeight.w900,
              color: text,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            card.howToUnlock,
            style: GoogleFonts.nunito(
              fontSize: 15,
              height: 1.35,
              fontWeight: FontWeight.w600,
              color: soft,
            ),
          ),
          if (progress != null) ...<Widget>[
            const SizedBox(height: 12),
            _ProgressBar(progress: progress),
          ],
        ],
      ],
    );
  }
}
