import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../core/celebrations/celebrations.dart';
import '../../../core/theme/app_theme.dart';
import '../data/league_api.dart';

/// Partie de Ligue : 10 questions chronométrées, puis score et nouveau rang.
/// Le serveur vérifie chaque réponse et calcule les points.
class LeagueGameScreen extends StatefulWidget {
  const LeagueGameScreen({super.key, this.api});

  final LeagueApi? api;

  @override
  State<LeagueGameScreen> createState() => _LeagueGameScreenState();
}

class _LeagueGameScreenState extends State<LeagueGameScreen> {
  late final LeagueApi _api = widget.api ?? LeagueApi();
  final Stopwatch _clock = Stopwatch();
  Timer? _ticker;

  LeagueGame? _game;
  LeagueGameResult? _result;
  String? _error;
  int _index = 0;
  int _points = 0;
  int? _selected;
  int? _correct;
  bool _answering = false;
  bool _finishing = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  int get _limitMs => (_game?.secondsPerQuestion ?? 10) * 1000;

  Future<void> _start() async {
    setState(() {
      _error = null;
      _game = null;
    });
    try {
      final LeagueGame game = await _api.startGame();
      if (!mounted) return;
      if (game.questions.isEmpty) {
        setState(() => _error = 'Aucune question disponible. Réessaie.');
        return;
      }
      setState(() => _game = game);
      _startQuestion();
    } catch (error) {
      if (mounted) setState(() => _error = leagueErrorMessage(error));
    }
  }

  void _startQuestion() {
    _selected = null;
    _correct = null;
    _answering = false;
    _clock
      ..reset()
      ..start();
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(milliseconds: 100), (_) {
      if (!mounted) return;
      if (_clock.elapsedMilliseconds >= _limitMs) {
        _answer(null);
      } else {
        setState(() {});
      }
    });
  }

  Future<void> _answer(int? optionId) async {
    if (_answering) return;
    final LeagueGame game = _game!;
    _ticker?.cancel();
    _clock.stop();
    final int timeMs = _clock.elapsedMilliseconds.clamp(0, _limitMs);
    setState(() {
      _answering = true;
      _selected = optionId;
    });
    try {
      final LeagueAnswerResult result = await _api.answer(
        gameId: game.gameId,
        questionId: game.questions[_index].id,
        optionId: optionId,
        timeMs: timeMs,
      );
      if (!mounted) return;
      setState(() {
        _correct = result.correctOptionId;
        _points += result.pointsEarned;
      });
    } catch (_) {
      // Réponse non enregistrée : elle comptera comme fausse.
    }
    await Future<void>.delayed(const Duration(milliseconds: 900));
    if (!mounted) return;
    if (_index + 1 < game.questions.length) {
      setState(() => _index++);
      _startQuestion();
    } else {
      await _finish();
    }
  }

  Future<void> _finish() async {
    setState(() {
      _finishing = true;
      _error = null;
    });
    try {
      final LeagueGameResult result = await _api.finish(_game!.gameId);
      leagueVersion.value++;
      if (mounted) setState(() => _result = result);
      unawaited(_celebrate(result));
    } catch (error) {
      if (mounted) setState(() => _error = leagueErrorMessage(error));
    } finally {
      if (mounted) setState(() => _finishing = false);
    }
  }

  /// Petite félicitation : première place, ou entrée dans la zone de montée.
  Future<void> _celebrate(LeagueGameResult result) async {
    final int? before = result.rankBefore;
    final int? after = result.rankAfter;
    if (after == null || (before != null && after >= before)) return;
    String? title;
    if (after == 1) {
      title = 'Tu es 1er de ton groupe !';
    } else {
      try {
        final LeagueGroup? group = (await _api.fetchState()).group;
        if (group != null &&
            group.zoneOf(after) == LeagueZone.promotion &&
            (before == null || group.zoneOf(before) != LeagueZone.promotion)) {
          title = 'Zone de montée !';
        }
      } catch (_) {
        return;
      }
    }
    if (title == null || !mounted) return;
    await Celebrations.show(context, <Celebration>[
      Celebration(
        title: title,
        message: 'Reste dans le haut du groupe jusqu’à la fin de la saison '
            'pour monter de division.',
        icon: Icons.arrow_upward_rounded,
        color: AppColors.correct,
      ),
    ]);
  }

  Future<void> _confirmQuit() async {
    final bool? quit = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        content: const Text(
          'Quitter la partie ? Les questions restantes compteront comme '
          'fausses.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Continuer'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Quitter'),
          ),
        ],
      ),
    );
    if (quit != true || !mounted) return;
    _ticker?.cancel();
    // Les points déjà gagnés comptent.
    unawaited(_api
        .finish(_game!.gameId)
        .then((_) => leagueVersion.value++, onError: (_) {}));
    context.pop();
  }

  bool get _playing => _game != null && _result == null && _error == null;

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: !_playing,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _confirmQuit();
        },
        child: Scaffold(
          backgroundColor: Colors.white,
          appBar: AppBar(
            backgroundColor: Colors.white,
            elevation: 0,
            title: Text(
              'Ligue',
              style: GoogleFonts.nunito(fontWeight: FontWeight.w900),
            ),
          ),
          body: SafeArea(child: _body()),
        ),
      );

  Widget _body() {
    if (_error != null) {
      return _centered(<Widget>[
        Text(_error!, textAlign: TextAlign.center),
        const SizedBox(height: 16),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: AppColors.orange),
          onPressed: _game == null ? _start : _finish,
          child: const Text('Réessayer'),
        ),
        TextButton(onPressed: () => context.pop(), child: const Text('Retour')),
      ]);
    }
    if (_result != null) return _buildResult(_result!);
    if (_game == null || _finishing) {
      return _centered(<Widget>[
        const CircularProgressIndicator(color: AppColors.orange),
        const SizedBox(height: 16),
        Text(_finishing ? 'Calcul de ton score…' : 'Préparation de la partie…'),
      ]);
    }
    return _buildQuestion(_game!);
  }

  Widget _centered(List<Widget> children) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: children),
        ),
      );

  Widget _buildQuestion(LeagueGame game) {
    final LeagueQuestion question = game.questions[_index];
    final double left =
        1 - (_clock.elapsedMilliseconds / _limitMs).clamp(0.0, 1.0);
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      children: <Widget>[
        Row(
          children: <Widget>[
            Text(
              'Question ${_index + 1}/${game.questions.length}',
              style: GoogleFonts.nunito(
                fontWeight: FontWeight.w800,
                color: AppColors.textGray,
              ),
            ),
            const Spacer(),
            Text(
              '$_points pts',
              key: const Key('league-points'),
              style: GoogleFonts.nunito(
                fontWeight: FontWeight.w900,
                color: AppColors.orange,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: LinearProgressIndicator(
            value: left,
            minHeight: 8,
            backgroundColor: AppColors.neutral,
            color: left < 0.3 ? AppColors.incorrect : AppColors.orange,
          ),
        ),
        const SizedBox(height: 20),
        if (question.imageUrl != null) ...<Widget>[
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Image.network(
              question.imageUrl!,
              height: 160,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => const SizedBox.shrink(),
            ),
          ),
          const SizedBox(height: 16),
        ],
        Text(
          question.text,
          textAlign: TextAlign.center,
          style: GoogleFonts.nunito(
            fontSize: 19,
            fontWeight: FontWeight.w800,
            color: AppColors.textDark,
          ),
        ),
        const SizedBox(height: 20),
        for (final LeagueOption option in question.options)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _optionButton(option),
          ),
      ],
    );
  }

  Widget _optionButton(LeagueOption option) {
    Color background = AppColors.cardBg;
    Color border = AppColors.neutral;
    if (_answering) {
      if (option.id == _correct) {
        background = const Color(0xFFDCFCE7);
        border = AppColors.correct;
      } else if (option.id == _selected) {
        background = const Color(0xFFFEE2E2);
        border = AppColors.incorrect;
      }
    }
    return Material(
      color: background,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        key: Key('league-option-${option.id}'),
        borderRadius: BorderRadius.circular(14),
        onTap: _answering ? null : () => _answer(option.id),
        child: Container(
          constraints: const BoxConstraints(minHeight: 56),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: border, width: 2),
          ),
          child: _answering && option.id == _selected && _correct == null
              ? const SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(
                  option.text,
                  textAlign: TextAlign.center,
                  style: GoogleFonts.nunito(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textDark,
                  ),
                ),
        ),
      ),
    );
  }

  Widget _buildResult(LeagueGameResult result) {
    final int? before = result.rankBefore;
    final int? after = result.rankAfter;
    final String rankText = after == null
        ? ''
        : before == null || before == after
            ? '${leagueRank(after)} de ton groupe'
            : '${leagueRank(before)} → ${leagueRank(after)}';
    return _centered(<Widget>[
      Text(
        '${result.correctAnswers} / ${result.totalQuestions}',
        style: GoogleFonts.nunito(
          fontSize: 44,
          fontWeight: FontWeight.w900,
          color: AppColors.textDark,
        ),
      ),
      const SizedBox(height: 4),
      Text(
        '+${result.leaguePoints} points de Ligue',
        style: GoogleFonts.nunito(
          fontSize: 20,
          fontWeight: FontWeight.w800,
          color: AppColors.orange,
        ),
      ),
      if (rankText.isNotEmpty) ...<Widget>[
        const SizedBox(height: 12),
        Text(
          rankText,
          key: const Key('league-rank-change'),
          style: GoogleFonts.nunito(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: after != null && before != null && after < before
                ? AppColors.correct
                : AppColors.textDark,
          ),
        ),
      ],
      const SizedBox(height: 4),
      Text(
        'Total de la semaine : ${result.totalPoints} pts',
        style: GoogleFonts.nunito(color: AppColors.textGray),
      ),
      const SizedBox(height: 28),
      SizedBox(
        width: double.infinity,
        height: 56,
        child: ElevatedButton(
          key: const Key('league-replay'),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.orange,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
          onPressed: () => context.pushReplacement('/league/play'),
          child: Text(
            'Rejouer',
            style: GoogleFonts.nunito(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
        ),
      ),
      TextButton(
        onPressed: () => context.pushReplacement('/league'),
        child: const Text('Voir mon groupe'),
      ),
    ]);
  }
}
