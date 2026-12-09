import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/celebrations/celebrations.dart';
import '../../../core/theme/app_theme.dart';
import '../../account/guest_account.dart';
import '../../collection/data/collection_api.dart';
import '../../collection/widgets/collection_card_art.dart';
import '../../collection/widgets/new_card_announcement.dart'
    show takeUnannouncedCards;
import '../data/league_api.dart';

/// Couleur de la médaille d'une division (1 = Bronze … 4 = Diamant).
Color leagueDivisionColor(int level) => switch (level) {
      2 => const Color(0xFF9CA3AF),
      3 => const Color(0xFFF5B301),
      >= 4 => const Color(0xFF38BDF8),
      _ => const Color(0xFFCD7F32),
    };

class LeagueMedal extends StatelessWidget {
  const LeagueMedal({super.key, required this.level, this.size = 44});

  final int level;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: Colors.white,
          shape: BoxShape.circle,
          border: Border.all(color: leagueDivisionColor(level), width: 3),
        ),
        child: Icon(
          Icons.shield_rounded,
          color: leagueDivisionColor(level),
          size: size * 0.55,
        ),
      );
}

/// Cartes gagnées à la fin de la saison : une fenêtre (la 1re carte en
/// détail, les autres nommées).
Celebration? leagueCardsCelebration(List<CollectionCard> cards) {
  if (cards.isEmpty) return null;
  final CollectionCard first = cards.first;
  if (cards.length > 1) {
    return Celebration(
      title: '${cards.length} nouvelles cartes !',
      message: '${cards.map((c) => c.name).join(' · ')}\n\n'
          'Retrouve-les dans ta collection.',
      color: rarityColor(first.rarity),
      size: CelebrationSize.big,
      priority: 95,
      button: 'Super !',
      badge: CollectionCardArt(card: first, width: 96),
    );
  }
  final String story = <String?>[
    first.description,
    if (first.funFact != null) 'Le savais-tu ? ${first.funFact}',
  ].whereType<String>().join('\n\n');
  return Celebration(
    title: 'Nouvelle carte : ${first.name}',
    message: story.isEmpty ? 'Retrouve-la dans ta collection.' : story,
    color: rarityColor(first.rarity),
    size: CelebrationSize.big,
    priority: 95,
    button: 'Super !',
    badge: CollectionCardArt(card: first, width: 96),
  );
}

const String _seenSeasonKey = 'league_season_result_seen';

/// Résultat de la saison passée, affiché une seule fois.
Future<void> showSeasonResultOnce(
  BuildContext context,
  LeagueSeasonResult? result,
) async {
  if (result == null) return;
  final SharedPreferences prefs = await SharedPreferences.getInstance();
  if (prefs.getInt(_seenSeasonKey) == result.seasonId || !context.mounted) {
    return;
  }
  await prefs.setInt(_seenSeasonKey, result.seasonId);
  if (!context.mounted) return;
  final String division = result.toDivision.name;
  final (String title, String message) = switch (result.outcome) {
    LeagueOutcome.promoted => (
        'Promu en $division !',
        'Tu as fini ${leagueRank(result.rank)} de ton groupe. Bravo !'
      ),
    LeagueOutcome.relegated => (
        'Retour en $division',
        'Tu as fini ${leagueRank(result.rank)}. Cette semaine, remonte !'
      ),
    LeagueOutcome.stayed => (
        'Maintenu en $division',
        'Tu as fini ${leagueRank(result.rank)} de ton groupe.'
      ),
  };
  final String albums =
      result.completedAlbums.map((album) => album.announcement).join('\n');
  final bool promoted = result.outcome == LeagueOutcome.promoted;
  // Une carte déjà annoncée en fin de partie ne revient pas.
  final List<CollectionCard> newCards =
      await takeUnannouncedCards(result.unlockedCards);
  if (!context.mounted) return;
  await Celebrations.show(context, <Celebration>[
    Celebration(
      title: title,
      message: albums.isEmpty ? message : '$message\n\n$albums',
      color: leagueDivisionColor(result.toDivision.level),
      size: promoted ? CelebrationSize.big : CelebrationSize.small,
      priority: 100,
      button: 'C’est parti !',
      badge: LeagueMedal(
        level: result.toDivision.level,
        size: promoted ? 96 : 64,
      ),
    ),
    if (leagueCardsCelebration(newCards) case final Celebration c) c,
  ]);
}

/// Carte « Ligue » en haut de l'accueil.
class LeagueHomeCard extends StatefulWidget {
  const LeagueHomeCard({super.key, this.api});

  final LeagueApi? api;

  @override
  State<LeagueHomeCard> createState() => _LeagueHomeCardState();
}

class _LeagueHomeCardState extends State<LeagueHomeCard> {
  late final LeagueApi _api = widget.api ?? LeagueApi();
  LeagueState? _state;

  @override
  void initState() {
    super.initState();
    leagueVersion.addListener(_load);
    GuestAccount.isGuest.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    leagueVersion.removeListener(_load);
    GuestAccount.isGuest.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    if (GuestAccount.isGuest.value) return;
    try {
      final LeagueState state = await _api.fetchState();
      if (!mounted) return;
      setState(() => _state = state);
      await showSeasonResultOnce(context, state.lastSeasonResult);
    } catch (_) {
      // La carte reste affichable : la Ligue s'ouvre et dira pourquoi.
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool guest = GuestAccount.isGuest.value;
    final LeagueState? state = _state;
    final String title =
        state == null ? 'Ligue' : 'Ligue ${state.division.name}';
    final String subtitle;
    if (guest) {
      subtitle = 'Sauvegarde ton compte pour jouer en Ligue';
    } else if (state == null) {
      subtitle = '10 questions, 10 secondes chacune';
    } else if (state.myRank == null) {
      subtitle = 'Joue pour entrer dans un groupe · '
          '${leagueEndsIn(state.endsAt, DateTime.now())}';
    } else {
      subtitle = '${leagueRank(state.myRank!)} / '
          '${state.group?.players.length ?? 30} · '
          '${leagueEndsIn(state.endsAt, DateTime.now())}';
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Material(
        color: AppColors.textDark,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          key: const Key('league-card'),
          borderRadius: BorderRadius.circular(18),
          onTap: () => guest
              ? context.push('/save-account?reason=league')
              : context.go('/home/league'),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: <Widget>[
                LeagueMedal(level: state?.division.level ?? 1),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        title,
                        style: GoogleFonts.nunito(
                          color: Colors.white,
                          fontWeight: FontWeight.w900,
                          fontSize: 16,
                        ),
                      ),
                      Text(
                        subtitle,
                        style: GoogleFonts.nunito(
                          color: Colors.white70,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                if (!guest)
                  FilledButton(
                    key: const Key('league-card-play'),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.orange,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                    ),
                    onPressed: () => context.push('/league/play'),
                    child: const Text('Jouer'),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
