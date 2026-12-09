import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../core/theme/app_theme.dart';
import '../../collection/data/collection_api.dart';
import '../../collection/widgets/collection_card_art.dart';
import '../data/league_api.dart';
import '../widgets/league_widgets.dart';

/// Les quatre divisions, de la plus basse à la plus haute.
const List<String> leagueDivisionNames = <String>[
  'Bronze',
  'Argent',
  'Or',
  'Diamant',
];

/// Ce qu'il reste à faire cette semaine, en une phrase.
String leagueGoalText(LeagueState state) {
  final LeagueGroup? group = state.group;
  final int? rank = state.myRank;
  if (group == null || rank == null) {
    return 'Joue ta première partie de la semaine pour entrer dans un groupe.';
  }
  final int myPoints = state.myPoints ?? 0;
  int pointsOf(int r) => group.players
      .firstWhere((p) => p.rank == r, orElse: () => group.players.last)
      .points;

  switch (group.zoneOf(rank)) {
    case LeagueZone.promotion:
      return 'Tu es en zone de montée. Garde ta place jusqu’à la fin !';
    case LeagueZone.relegation:
      final int safeRank = group.players.length - group.relegationCount;
      final int gap = pointsOf(safeRank) - myPoints + 1;
      return gap > 0
          ? 'Zone de descente : encore $gap points pour te mettre à l’abri.'
          : 'Zone de descente : joue pour remonter.';
    case LeagueZone.safe:
      if (group.promotionCount == 0) {
        return 'Reste dans le haut du classement jusqu’à la fin.';
      }
      final int gap = pointsOf(group.promotionCount) - myPoints + 1;
      return gap > 0
          ? 'Encore $gap points pour entrer dans la zone de montée.'
          : 'Encore un effort pour entrer dans la zone de montée.';
  }
}

/// Ma division, mon groupe de la semaine et le bouton Jouer.
class LeagueScreen extends StatefulWidget {
  const LeagueScreen({super.key, this.api});

  final LeagueApi? api;

  @override
  State<LeagueScreen> createState() => _LeagueScreenState();
}

class _LeagueScreenState extends State<LeagueScreen> {
  late final LeagueApi _api = widget.api ?? LeagueApi();
  LeagueState? _state;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    leagueVersion.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    leagueVersion.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final LeagueState state = await _api.fetchState();
      if (!mounted) return;
      setState(() {
        _state = state;
        _error = null;
        _loading = false;
      });
      await showSeasonResultOnce(context, state.lastSeasonResult);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = leagueErrorMessage(error);
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final LeagueState? state = _state;
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        title: Text(
          'Ligue',
          style: GoogleFonts.nunito(
            fontSize: 24,
            fontWeight: FontWeight.w900,
            color: AppColors.textDark,
          ),
        ),
      ),
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(color: AppColors.orange))
          : _error != null
              ? _Message(text: _error!, onRetry: _load)
              : RefreshIndicator(
                  color: AppColors.orange,
                  onRefresh: _load,
                  child: _LeagueBody(state: state!),
                ),
      bottomNavigationBar: state == null ? null : const _PlayButton(),
    );
  }
}

class _LeagueBody extends StatelessWidget {
  const _LeagueBody({required this.state});

  final LeagueState state;

  @override
  Widget build(BuildContext context) {
    final LeagueGroup? group = state.group;

    final List<Widget> rows = <Widget>[];
    if (group != null) {
      final int count = group.players.length;
      for (int i = 0; i < count; i++) {
        final LeaguePlayer player = group.players[i];
        final bool firstRelegated = group.relegationCount > 0 &&
            player.rank == count - group.relegationCount + 1;
        if (firstRelegated) {
          rows.add(const _ZoneDivider(promotion: false));
        }
        rows.add(
          _PlayerRow(player: player, zone: group.zoneOf(player.rank)),
        );
        final bool lastPromoted = group.promotionCount > 0 &&
            player.rank == group.promotionCount &&
            count > group.promotionCount;
        if (lastPromoted) rows.add(const _ZoneDivider(promotion: true));
      }
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
      children: <Widget>[
        _Hero(state: state),
        const SizedBox(height: 16),
        _GoalBanner(state: state),
        if (state.collection?.nextCard != null) ...<Widget>[
          const SizedBox(height: 12),
          _NextCardTile(collection: state.collection!),
        ],
        const SizedBox(height: 24),
        _DivisionLadder(current: state.division),
        const SizedBox(height: 28),
        if (group != null) ...<Widget>[
          _GroupHeader(group: group),
          const SizedBox(height: 12),
          Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.neutral),
            ),
            child: Column(children: rows),
          ),
        ],
      ],
    );
  }
}

/// Bandeau aux couleurs de la division : médaille, temps restant, chiffres.
class _Hero extends StatelessWidget {
  const _Hero({required this.state});

  final LeagueState state;

  @override
  Widget build(BuildContext context) {
    final Color color = leagueDivisionColor(state.division.level);
    final LeagueGroup? group = state.group;
    final int? rank = state.myRank;
    final LeagueZone? zone =
        group == null || rank == null ? null : group.zoneOf(rank);
    final String endsIn = leagueEndsIn(state.endsAt, DateTime.now());

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.24)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              LeagueMedal(level: state.division.level, size: 56),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'DIVISION ACTUELLE',
                      style: GoogleFonts.nunito(
                        fontSize: 10,
                        letterSpacing: 1.1,
                        fontWeight: FontWeight.w900,
                        color: AppColors.textGray,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Ligue ${state.division.name}',
                      style: GoogleFonts.nunito(
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                        color: AppColors.textDark,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 9, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          const Icon(Icons.schedule_rounded,
                              size: 14, color: AppColors.textGray),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              endsIn.isEmpty
                                  ? endsIn
                                  : endsIn[0].toUpperCase() +
                                      endsIn.substring(1),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.nunito(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: AppColors.textDark,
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
          const SizedBox(height: 18),
          Divider(height: 1, color: color.withValues(alpha: 0.2)),
          const SizedBox(height: 14),
          Row(
            children: <Widget>[
              _Stat(
                label: 'Rang',
                value: rank == null ? '–' : leagueRank(rank),
                detail: group == null ? null : 'sur ${group.players.length}',
              ),
              const _StatDivider(),
              _Stat(
                label: 'Points',
                value: '${state.myPoints ?? 0}',
                detail: 'cette semaine',
              ),
              const _StatDivider(),
              _Stat(
                label: 'Zone',
                value: switch (zone) {
                  LeagueZone.promotion => 'Montée',
                  LeagueZone.relegation => 'Descente',
                  LeagueZone.safe => 'Maintien',
                  null => '–',
                },
                valueColor: switch (zone) {
                  LeagueZone.promotion => AppColors.correct,
                  LeagueZone.relegation => AppColors.incorrect,
                  _ => AppColors.textDark,
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({
    required this.label,
    required this.value,
    this.detail,
    this.valueColor = AppColors.textDark,
  });

  final String label;
  final String value;
  final String? detail;
  final Color valueColor;

  @override
  Widget build(BuildContext context) => Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              label,
              style: GoogleFonts.nunito(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: AppColors.textGray,
              ),
            ),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                style: GoogleFonts.nunito(
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                  color: valueColor,
                ),
              ),
            ),
            if (detail != null)
              Text(
                detail!,
                style: GoogleFonts.nunito(
                  fontSize: 11,
                  color: AppColors.textGray,
                ),
              ),
          ],
        ),
      );
}

class _StatDivider extends StatelessWidget {
  const _StatDivider();

  @override
  Widget build(BuildContext context) => Container(
        width: 1,
        height: 38,
        margin: const EdgeInsets.symmetric(horizontal: 12),
        color: AppColors.neutral,
      );
}

/// L'objectif de la semaine.
class _GoalBanner extends StatelessWidget {
  const _GoalBanner({required this.state});

  final LeagueState state;

  @override
  Widget build(BuildContext context) {
    final LeagueGroup? group = state.group;
    final int? rank = state.myRank;
    final LeagueZone? zone =
        group == null || rank == null ? null : group.zoneOf(rank);
    final (IconData icon, Color color) = switch (zone) {
      LeagueZone.promotion => (Icons.trending_up_rounded, AppColors.correct),
      LeagueZone.relegation => (
          Icons.warning_amber_rounded,
          AppColors.incorrect
        ),
      LeagueZone.safe => (Icons.flag_rounded, AppColors.orange),
      null => (Icons.play_circle_outline_rounded, AppColors.orange),
    };
    return Container(
      key: const Key('league-goal'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.neutral),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  'Objectif de la semaine',
                  style: GoogleFonts.nunito(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textGray,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  leagueGoalText(state),
                  style: GoogleFonts.nunito(
                    fontSize: 14,
                    height: 1.3,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textDark,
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

/// Prochaine carte de la Collection à gagner ; ouvre l'album.
class _NextCardTile extends StatelessWidget {
  const _NextCardTile({required this.collection});

  final LeagueCollection collection;

  @override
  Widget build(BuildContext context) {
    final CollectionCard card = collection.nextCard!;
    final CardProgress? progress = card.progress;
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        key: const Key('league-next-card'),
        borderRadius: BorderRadius.circular(16),
        onTap: () => context.push('/collection'),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.neutral),
          ),
          child: Row(
            children: <Widget>[
              CollectionCardArt(card: card, width: 48),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            'Prochaine carte',
                            style: GoogleFonts.nunito(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: AppColors.textGray,
                            ),
                          ),
                        ),
                        Text(
                          '${collection.unlockedCount}/${collection.total} '
                          'cartes',
                          style: GoogleFonts.nunito(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: AppColors.orange,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      card.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.nunito(
                        fontSize: 15,
                        fontWeight: FontWeight.w900,
                        color: AppColors.textDark,
                      ),
                    ),
                    if (card.howToUnlock.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 2),
                      Text(
                        card.howToUnlock,
                        style: GoogleFonts.nunito(
                          fontSize: 13,
                          height: 1.25,
                          color: AppColors.textGray,
                        ),
                      ),
                    ],
                    if (progress != null) ...<Widget>[
                      const SizedBox(height: 8),
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(4),
                              child: LinearProgressIndicator(
                                value: progress.ratio,
                                minHeight: 6,
                                backgroundColor: AppColors.neutral,
                                color: rarityColor(card.rarity),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '${progress.current}/${progress.target}',
                            style: GoogleFonts.nunito(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: AppColors.textDark,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 4),
              const Icon(Icons.chevron_right_rounded,
                  color: AppColors.textGray),
            ],
          ),
        ),
      ),
    );
  }
}

/// Bronze → Argent → Or → Diamant, la division actuelle en avant.
class _DivisionLadder extends StatelessWidget {
  const _DivisionLadder({required this.current});

  final LeagueDivision current;

  @override
  Widget build(BuildContext context) {
    final List<Widget> children = <Widget>[];
    for (int i = 0; i < leagueDivisionNames.length; i++) {
      final int level = i + 1;
      final bool isCurrent = level == current.level;
      final bool reached = level <= current.level;
      if (i > 0) {
        children.add(Expanded(
          child: Container(
            height: 3,
            margin: const EdgeInsets.only(bottom: 22),
            color: reached ? leagueDivisionColor(level) : AppColors.neutral,
          ),
        ));
      }
      children.add(Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Opacity(
            opacity: reached ? 1 : 0.35,
            child: LeagueMedal(level: level, size: isCurrent ? 44 : 32),
          ),
          const SizedBox(height: 4),
          Text(
            isCurrent ? current.name : leagueDivisionNames[i],
            style: GoogleFonts.nunito(
              fontSize: 11,
              fontWeight: isCurrent ? FontWeight.w900 : FontWeight.w600,
              color: isCurrent ? AppColors.textDark : AppColors.textGray,
            ),
          ),
        ],
      ));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          'Progression',
          style: GoogleFonts.nunito(
            fontSize: 17,
            fontWeight: FontWeight.w900,
            color: AppColors.textDark,
          ),
        ),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: children,
        ),
      ],
    );
  }
}

class _GroupHeader extends StatelessWidget {
  const _GroupHeader({required this.group});

  final LeagueGroup group;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text.rich(
            TextSpan(
              text: 'Classement',
              style: GoogleFonts.nunito(
                fontSize: 18,
                fontWeight: FontWeight.w900,
                color: AppColors.textDark,
              ),
              children: <TextSpan>[
                TextSpan(
                  text: '  ·  ${group.players.length} joueurs',
                  style: GoogleFonts.nunito(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textGray,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 12,
            children: <Widget>[
              if (group.promotionCount > 0)
                _Legend(
                  color: AppColors.correct,
                  text: 'Les ${group.promotionCount} premiers montent',
                ),
              if (group.relegationCount > 0)
                _Legend(
                  color: AppColors.incorrect,
                  text: 'Les ${group.relegationCount} derniers descendent',
                ),
            ],
          ),
        ],
      );
}

class _Legend extends StatelessWidget {
  const _Legend({required this.color, required this.text});

  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 4),
          Text(
            text,
            style: GoogleFonts.nunito(fontSize: 11, color: AppColors.textGray),
          ),
        ],
      );
}

/// Ligne pointillée entre les zones du classement.
class _ZoneDivider extends StatelessWidget {
  const _ZoneDivider({required this.promotion});

  final bool promotion;

  @override
  Widget build(BuildContext context) {
    final Color color = promotion ? AppColors.correct : AppColors.incorrect;
    return Container(
      color: color.withValues(alpha: 0.05),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      child: Row(
        children: <Widget>[
          Icon(
            promotion
                ? Icons.keyboard_double_arrow_up_rounded
                : Icons.keyboard_double_arrow_down_rounded,
            size: 16,
            color: color,
          ),
          const SizedBox(width: 4),
          Text(
            promotion ? 'Zone de montée' : 'Zone de descente',
            style: GoogleFonts.nunito(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
          const Spacer(),
        ],
      ),
    );
  }
}

class _PlayerRow extends StatelessWidget {
  const _PlayerRow({required this.player, required this.zone});

  final LeaguePlayer player;
  final LeagueZone zone;

  static const List<Color> _avatarColors = <Color>[
    Color(0xFF6366F1),
    Color(0xFF14B8A6),
    Color(0xFFF59E0B),
    Color(0xFFEC4899),
    Color(0xFF0EA5E9),
    Color(0xFF8B5CF6),
    Color(0xFF22C55E),
  ];

  @override
  Widget build(BuildContext context) {
    final String initial =
        player.pseudo.isEmpty ? '?' : player.pseudo[0].toUpperCase();
    final Color avatar =
        _avatarColors[player.userId.abs() % _avatarColors.length];
    final Color? podium = switch (player.rank) {
      1 => AppColors.gold,
      2 => const Color(0xFFC0C7D1),
      3 => const Color(0xFFCD7F32),
      _ => null,
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      decoration: BoxDecoration(
        color: player.isMe ? const Color(0xFFFFF7ED) : Colors.white,
        border: Border(
          left: BorderSide(
            color: player.isMe ? AppColors.orange : Colors.transparent,
            width: 3,
          ),
          bottom: const BorderSide(color: AppColors.neutral, width: 0.6),
        ),
      ),
      child: Row(
        children: <Widget>[
          SizedBox(
            width: 30,
            child: podium == null
                ? Text(
                    '${player.rank}',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.nunito(
                      fontWeight: FontWeight.w900,
                      color: AppColors.textGray,
                    ),
                  )
                : Container(
                    height: 26,
                    alignment: Alignment.center,
                    decoration:
                        BoxDecoration(color: podium, shape: BoxShape.circle),
                    child: Text(
                      '${player.rank}',
                      style: GoogleFonts.nunito(
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                      ),
                    ),
                  ),
          ),
          const SizedBox(width: 10),
          CircleAvatar(
            radius: 17,
            backgroundColor: avatar.withValues(alpha: 0.15),
            child: Text(
              initial,
              style: GoogleFonts.nunito(
                fontWeight: FontWeight.w900,
                color: avatar,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Row(
              children: <Widget>[
                Flexible(
                  child: Text(
                    player.pseudo,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.nunito(
                      fontWeight:
                          player.isMe ? FontWeight.w900 : FontWeight.w700,
                      color: AppColors.textDark,
                    ),
                  ),
                ),
                if (player.isMe) ...<Widget>[
                  const SizedBox(width: 6),
                  Text(
                    'Toi',
                    style: GoogleFonts.nunito(
                      fontSize: 10,
                      fontWeight: FontWeight.w900,
                      color: AppColors.orange,
                    ),
                  ),
                ],
              ],
            ),
          ),
          Text(
            '${player.points}',
            style: GoogleFonts.nunito(
              fontSize: 16,
              fontWeight: FontWeight.w900,
              color: AppColors.textDark,
            ),
          ),
          Text(
            ' pts',
            style: GoogleFonts.nunito(fontSize: 12, color: AppColors.textGray),
          ),
          if (zone != LeagueZone.safe) ...<Widget>[
            const SizedBox(width: 4),
            Icon(
              zone == LeagueZone.promotion
                  ? Icons.arrow_upward_rounded
                  : Icons.arrow_downward_rounded,
              size: 16,
              color: zone == LeagueZone.promotion
                  ? AppColors.correct
                  : AppColors.incorrect,
            ),
          ],
        ],
      ),
    );
  }
}

class _PlayButton extends StatelessWidget {
  const _PlayButton();

  @override
  Widget build(BuildContext context) => Container(
        color: Colors.white,
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 54,
            width: double.infinity,
            child: FilledButton.icon(
              key: const Key('league-play'),
              onPressed: () => context.push('/league/play'),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.orange,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              icon: const Icon(Icons.play_arrow_rounded, size: 24),
              label: Text(
                'Jouer une partie',
                style: GoogleFonts.nunito(
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ),
        ),
      );
}

class _Message extends StatelessWidget {
  const _Message({required this.text, required this.onRetry});

  final String text;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(text, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              OutlinedButton(
                  onPressed: onRetry, child: const Text('Réessayer')),
            ],
          ),
        ),
      );
}
