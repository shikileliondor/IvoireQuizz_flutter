import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../core/theme/app_theme.dart';
import '../data/league_api.dart';
import '../widgets/league_widgets.dart';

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
        elevation: 0,
        title: Text(
          state == null ? 'Ligue' : 'Ligue ${state.division.name}',
          style: GoogleFonts.nunito(fontWeight: FontWeight.w900),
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
                  child: _buildGroup(state!),
                ),
      bottomNavigationBar: state == null
          ? null
          : SafeArea(
              minimum: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: SizedBox(
                height: 56,
                child: ElevatedButton(
                  key: const Key('league-play'),
                  onPressed: () => context.push('/league/play'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.orange,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  child: Text(
                    'Jouer',
                    style: GoogleFonts.nunito(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ),
    );
  }

  Widget _buildGroup(LeagueState state) {
    final LeagueGroup? group = state.group;
    final Widget header = Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
      child: Row(
        children: <Widget>[
          LeagueMedal(level: state.division.level, size: 52),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              state.myRank == null
                  ? 'Joue ta première partie de la semaine pour entrer dans '
                      'un groupe.'
                  : 'Tu es ${leagueRank(state.myRank!)} avec '
                      '${state.myPoints ?? 0} points.',
              style: GoogleFonts.nunito(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: AppColors.textDark,
              ),
            ),
          ),
          Text(
            leagueEndsIn(state.endsAt, DateTime.now()),
            style: GoogleFonts.nunito(fontSize: 12, color: AppColors.textGray),
          ),
        ],
      ),
    );
    if (group == null) {
      return ListView(children: <Widget>[header]);
    }
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 16),
      itemCount: group.players.length + 1,
      itemBuilder: (context, index) {
        if (index == 0) return header;
        final LeaguePlayer player = group.players[index - 1];
        final LeagueZone zone = group.zoneOf(player.rank);
        final Color zoneColor = switch (zone) {
          LeagueZone.promotion => AppColors.correct,
          LeagueZone.relegation => AppColors.incorrect,
          LeagueZone.safe => Colors.transparent,
        };
        return Container(
          margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: player.isMe ? const Color(0xFFFFF3E8) : AppColors.cardBg,
            borderRadius: BorderRadius.circular(12),
            border: Border(left: BorderSide(color: zoneColor, width: 4)),
          ),
          child: Row(
            children: <Widget>[
              SizedBox(
                width: 34,
                child: Text(
                  '${player.rank}',
                  style: GoogleFonts.nunito(
                    fontWeight: FontWeight.w900,
                    color: AppColors.textDark,
                  ),
                ),
              ),
              Expanded(
                child: Text(
                  player.isMe ? '${player.pseudo} (toi)' : player.pseudo,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.nunito(
                    fontWeight: player.isMe ? FontWeight.w900 : FontWeight.w600,
                    color: AppColors.textDark,
                  ),
                ),
              ),
              Text(
                '${player.points} pts',
                style: GoogleFonts.nunito(
                  fontWeight: FontWeight.w800,
                  color: AppColors.textDark,
                ),
              ),
              if (zone != LeagueZone.safe) ...<Widget>[
                const SizedBox(width: 6),
                Icon(
                  zone == LeagueZone.promotion
                      ? Icons.arrow_upward_rounded
                      : Icons.arrow_downward_rounded,
                  size: 16,
                  color: zoneColor,
                ),
              ],
            ],
          ),
        );
      },
    );
  }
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
