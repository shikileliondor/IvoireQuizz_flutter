import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../core/celebrations/celebrations.dart';
import '../../../core/theme/app_theme.dart';
import '../../collection/data/collection_api.dart';
import '../../collection/screens/collection_screen.dart';
import '../../collection/widgets/collection_card_art.dart';
import '../../collection/widgets/new_card_announcement.dart';
import '../data/league_api.dart';
import '../data/league_shared_timer.dart';

/// Partie de Ligue : 10 questions chronométrées, puis score et nouveau rang.
/// Le serveur vérifie chaque réponse et calcule les points.
///
/// Deux chronos selon la saison (`timer` de `POST /v1/league/games`) :
/// - `per_question` : 10 s par question, le joueur attend chaque verdict ;
/// - `shared` : un seul chrono pour la partie. Le joueur enchaîne sans
///   attendre : les réponses partent dans une file, et chaque verdict
///   (✓/✗, « +5 s ») recale le chrono sur le temps du serveur. Aides :
///   « Passer » (gratuit, la question revient en fin de partie) et
///   « Indice » (payant, le chrono s'arrête quelques secondes).
class LeagueGameScreen extends StatefulWidget {
  const LeagueGameScreen({super.key, this.api, this.clock});

  final LeagueApi? api;

  /// Horloge en millisecondes ; un chronomètre par défaut (remplacée en test).
  final LeagueClock? clock;

  @override
  State<LeagueGameScreen> createState() => _LeagueGameScreenState();
}

LeagueClock _stopwatchClock() {
  final Stopwatch stopwatch = Stopwatch()..start();
  return () => stopwatch.elapsedMilliseconds;
}

class _LeagueGameScreenState extends State<LeagueGameScreen> {
  late final LeagueApi _api = widget.api ?? LeagueApi();
  late final LeagueClock _now = widget.clock ?? _stopwatchClock();
  final Stopwatch _clock = Stopwatch();
  Timer? _ticker;

  // ── Chrono partagé ──
  LeagueSharedTimer? _shared;
  LeagueAnswerQueue? _queue;

  /// 3, 2, 1 avant la 1re question ; 0 = images encore en chargement.
  int? _countdown;
  int _questionShownAt = 0;

  /// Questions déjà répondues (verdict reçu ou non).
  final Set<int> _sent = <int>{};

  /// Verdict par question : `true`/`false`, `null` si l'envoi a échoué.
  /// Absente tant que le verdict n'est pas arrivé.
  final Map<int, bool?> _verdicts = <int, bool?>{};

  /// Questions sans réponse, dans l'ordre d'affichage : « Passer » remet
  /// la question en fin de liste.
  final List<int> _toAnswer = <int>[];

  /// Temps déjà passé sur une question passée (pauses retirées).
  final Map<int, int> _elapsed = <int, int>{};
  final Set<int> _skipped = <int>{};

  /// Indice acheté, par question.
  final Map<int, String> _hints = <int, String>{};

  /// Achat d'indice en cours, par question : la réponse attend sa fin.
  final Map<int, Future<void>> _hintRequests = <int, Future<void>>{};

  /// Plus d'indice à acheter (`no_hint`, `hint_already_used`).
  final Set<int> _noHint = <int>{};
  bool _hintsOff = false;
  String? _helperMessage;
  int? _coins;

  /// Saisie arrêtée : chrono à 0, dernière réponse donnée ou temps écoulé.
  bool _locked = false;
  bool _allAnswered = false;
  bool _timeOver = false;
  int _flashSeconds = 0;
  int _flashUntil = 0;

  /// Carte visée après une bonne réponse : « Cheick Cissé 7/10 », ou
  /// « Carte gagnée ! » quand l'objectif est atteint.
  CardProgressUpdate? _cardFlash;
  int _cardFlashUntil = 0;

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
      if (game.timer == LeagueTimer.shared) {
        await _prepareShared(game);
      } else {
        _startQuestion();
      }
    } catch (error) {
      if (mounted) setState(() => _error = leagueErrorMessage(error));
    }
  }

  bool get _isShared => _game?.timer == LeagueTimer.shared;

  /// Images préchargées pendant le 3-2-1 : le chrono ne part qu'une fois
  /// la 1re question affichée.
  Future<void> _prepareShared(LeagueGame game) async {
    final Future<void> images = _preloadImages(game);
    for (final int second in const <int>[3, 2, 1]) {
      if (!mounted) return;
      setState(() => _countdown = second);
      await Future<void>.delayed(const Duration(seconds: 1));
    }
    if (!mounted) return;
    setState(() => _countdown = 0);
    await images;
    if (!mounted) return;
    _beginShared(game);
  }

  /// Le serveur lance son chrono au plus tard 30 s après le départ : on
  /// n'attend pas les images plus de 15 s.
  Future<void> _preloadImages(LeagueGame game) async {
    final Set<String> urls =
        game.questions.map((q) => q.imageUrl).whereType<String>().toSet();
    if (urls.isEmpty) return;
    try {
      await Future.wait(urls.map((String url) => precacheImage(
            NetworkImage(url),
            context,
            onError: (_, __) {},
          ))).timeout(const Duration(seconds: 15));
    } catch (_) {
      // Une image manquante s'affichera vide, la partie continue.
    }
  }

  void _beginShared(LeagueGame game) {
    final LeagueSharedTimer timer = LeagueSharedTimer(
      startMs: game.startSeconds * 1000,
      clock: _now,
    )..start();
    _shared = timer;
    _queue = LeagueAnswerQueue(
      send: (LeagueQueuedAnswer answer) => _api.answer(
        gameId: game.gameId,
        questionId: answer.questionId,
        optionId: answer.optionId,
        timeMs: answer.timeMs,
      ),
      onVerdict: _onVerdict,
      clock: _now,
    );
    _toAnswer
      ..clear()
      ..addAll(List<int>.generate(game.questions.length, (int i) => i));
    _coins = game.coinsBalance;
    _questionShownAt = _now();
    // En tête de file : la 1re réponse ne part qu'après `ready`.
    _queue!.runFirst(() => _sendReady(game.gameId, timer));
    _ticker?.cancel();
    _ticker =
        Timer.periodic(const Duration(milliseconds: 100), (_) => _tickShared());
    setState(() => _countdown = null);
  }

  /// `POST …/ready`, réessayé : sans lui, le chrono serveur compte depuis le
  /// départ de la partie, préchargement compris (jusqu'à 15 s perdues).
  Future<void> _sendReady(int gameId, LeagueSharedTimer timer) async {
    const List<Duration> retryAfter = <Duration>[
      Duration(milliseconds: 400),
      Duration(milliseconds: 1000),
    ];
    for (int attempt = 0;; attempt++) {
      final int sentAt = _now();
      try {
        final int? remaining = await _api.ready(gameId);
        if (remaining != null) timer.sync(remaining, sentAt: sentAt);
        return;
      } on DioException catch (error) {
        // Seuls le réseau et les erreurs serveur valent un nouvel essai.
        final int status = error.response?.statusCode ?? 0;
        final bool retryable = error.response == null || status >= 500;
        if (!retryable || attempt >= retryAfter.length || !mounted) return;
        await Future<void>.delayed(retryAfter[attempt]);
      }
    }
  }

  void _tickShared() {
    if (!mounted) return;
    if (!_locked && _shared!.remainingMs <= 0) {
      _locked = true;
      _checkSharedEnd();
    }
    if (mounted) setState(() {});
  }

  /// Le joueur passe tout de suite à la question suivante ; le verdict
  /// arrivera plus tard.
  void _answerShared(int optionId) {
    final LeagueGame game = _game!;
    final int index = _index;
    if (_locked || _sent.contains(index)) return;
    final int now = _now();
    _shared!.endPause();
    _sent.add(index);
    _queue!.add(LeagueQueuedAnswer(
      index: index,
      questionId: game.questions[index].id,
      optionId: optionId,
      timeMs: _timeOn(index, now),
      after: _hintRequests[index],
    ));
    _toAnswer.remove(index);
    setState(() {
      if (_toAnswer.isNotEmpty) {
        _show(_toAnswer.first, now);
      } else {
        _allAnswered = true;
        _locked = true;
        _shared!.stop();
      }
    });
    if (_allAnswered) _checkSharedEnd();
  }

  /// Temps passé sur une question, tous passages compris, pauses retirées.
  int _timeOn(int index, int now) =>
      (_elapsed[index] ?? 0) + _shared!.activeMsBetween(_questionShownAt, now);

  void _show(int index, int now) {
    _index = index;
    _questionShownAt = now;
    _helperMessage = null;
  }

  bool get _canSkip =>
      _game!.helpers.skip.available && !_locked && _toAnswer.length > 1;

  /// « Passer » : pas d'appel serveur, la question revient à la fin.
  void _skipShared() {
    if (!_canSkip) return;
    final int now = _now();
    _shared!.endPause();
    final int index = _index;
    _elapsed[index] = _timeOn(index, now);
    _skipped.add(index);
    _toAnswer
      ..remove(index)
      ..add(index);
    setState(() => _show(_toAnswer.first, now));
  }

  bool _hintOffered(int index) {
    final LeagueGame game = _game!;
    return game.helpers.hint.available &&
        !_hintsOff &&
        game.questions[index].hasHint &&
        !_hints.containsKey(index) &&
        !_noHint.contains(index);
  }

  /// Achat d'un indice : le chrono s'arrête pendant la lecture, jusqu'à la
  /// réponse au plus tard.
  Future<void> _buyHint() async {
    final LeagueGame game = _game!;
    final int index = _index;
    if (_locked ||
        _sent.contains(index) ||
        !_hintOffered(index) ||
        _hintRequests.containsKey(index)) {
      return;
    }
    final int price = game.helpers.hint.price;
    if (_coins != null && _coins! < price) {
      setState(() => _helperMessage = leagueNoCoinsMessage(price));
      return;
    }
    final Completer<void> done = Completer<void>();
    setState(() {
      _hintRequests[index] = done.future;
      _helperMessage = null;
    });
    try {
      // Le chrono serveur doit être lancé avant l'achat.
      await _queue!.firstDone;
      final LeagueHintResult hint = await _api.buyHint(
        gameId: game.gameId,
        questionId: game.questions[index].id,
      );
      if (!mounted) return;
      final int pauseSeconds = !game.helpers.pauseOnHint
          ? 0
          : hint.pauseSeconds > 0
              ? hint.pauseSeconds
              : game.helpers.pauseSeconds;
      setState(() {
        _hints[index] = hint.hint;
        _coins = hint.coinsBalance ?? _coins;
        // Déjà répondu ou passé à une autre question : pas de pause.
        if (_index == index && !_sent.contains(index) && !_locked) {
          _shared!.pause(pauseSeconds * 1000);
        }
      });
    } catch (error) {
      if (mounted) _onHintError(index, error);
    } finally {
      _hintRequests.remove(index);
      done.complete();
      if (mounted) setState(() {});
    }
  }

  void _onHintError(int index, Object error) {
    final String? reason = leagueErrorReason(error);
    setState(() {
      switch (reason) {
        case 'no_hint' || 'hint_already_used':
          _noHint.add(index);
        case 'hint_unavailable':
          _hintsOff = true;
        case 'time_over' || 'game_finished':
          // Le serveur fait foi : la saisie s'arrête au prochain tic.
          _shared!.sync(0, sentAt: _now());
          return;
      }
      if (_index == index) {
        _helperMessage =
            leagueHintErrorMessage(error, price: _game!.helpers.hint.price);
      }
    });
  }

  void _onVerdict(
    LeagueQueuedAnswer answer,
    LeagueAnswerResult? result,
    int sentAt,
  ) {
    if (!mounted) return;
    setState(() {
      _verdicts[answer.index] = result?.isCorrect;
      if (result == null) return;
      _points += result.pointsEarned;
      _showCardProgress(result.card);
      final int? remaining = result.remainingMs;
      if (remaining != null) _shared!.sync(remaining, sentAt: sentAt);
      if (result.secondsAdded > 0) {
        _flashSeconds = result.secondsAdded;
        _flashUntil = _now() + 1500;
      }
      if (result.timeOver) {
        _timeOver = true;
        _locked = true;
        _queue!.close();
      }
    });
    if (_locked) _checkSharedEnd();
  }

  /// À appeler dans un `setState`.
  void _showCardProgress(CardProgressUpdate? card) {
    if (card == null) return;
    _cardFlash = card;
    _cardFlashUntil = _now() + (card.completed ? 2500 : 2000);
  }

  /// Saisie arrêtée : on attend les verdicts en attente, puis /finish. Si
  /// un verdict rend du temps (bonne réponse jugée après le 0 local), la
  /// partie reprend : le serveur fait foi.
  void _checkSharedEnd() {
    if (!mounted || _finishing || _result != null) return;
    if (_queue!.pending > 0) return;
    if (!_timeOver && !_allAnswered && _shared!.remainingMs > 0) {
      setState(() => _locked = false);
      return;
    }
    _ticker?.cancel();
    _finish();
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
        _showCardProgress(result.card);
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

  /// Nouvelle carte de collection d'abord, puis petite félicitation :
  /// première place, ou entrée dans la zone de montée.
  Future<void> _celebrate(LeagueGameResult result) async {
    final bool openCollection =
        await announceNewCards(context, result.unlockedCards);
    if (!mounted) return;
    await announceCompletedAlbums(
      context,
      gameId: _game!.gameId,
      albums: result.completedAlbums,
    );
    if (!mounted) return;
    if (openCollection) {
      unawaited(context.push('/collection'));
      return;
    }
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
    final int gameId = _game!.gameId;
    // Les points déjà gagnés comptent : les réponses en file partent d'abord.
    final Future<void> pending = _queue?.whenIdle() ?? Future<void>.value();
    unawaited(pending
        .then((_) => _api.finish(gameId))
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
            surfaceTintColor: Colors.transparent,
            elevation: 0,
            centerTitle: false,
            leading: IconButton(
              tooltip: 'Quitter la partie',
              onPressed: _playing ? _confirmQuit : () => context.pop(),
              icon: const Icon(Icons.close_rounded),
            ),
            title: Text(
              'Partie de ligue',
              style: GoogleFonts.nunito(
                fontSize: 18,
                fontWeight: FontWeight.w900,
                color: AppColors.textDark,
              ),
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
    if (_isShared && _shared == null) return _buildCountdown(_game!);
    return _buildQuestion(_game!);
  }

  Widget _buildCountdown(LeagueGame game) => _centered(<Widget>[
        if (_countdown != null && _countdown! > 0)
          Text(
            '$_countdown',
            key: const Key('league-countdown'),
            style: GoogleFonts.nunito(
              fontSize: 72,
              fontWeight: FontWeight.w900,
              color: AppColors.orange,
            ),
          )
        else
          const CircularProgressIndicator(color: AppColors.orange),
        const SizedBox(height: 12),
        Text(
          _countdown == 0 ? 'Chargement des images…' : 'Prépare-toi !',
          style: GoogleFonts.nunito(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: AppColors.textDark,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Un seul chrono : ${game.startSeconds} s au départ, '
          '+${game.bonusSeconds} s par bonne réponse.',
          textAlign: TextAlign.center,
          style: GoogleFonts.nunito(color: AppColors.textGray),
        ),
        if (game.nextCard != null) ...<Widget>[
          const SizedBox(height: 24),
          _objective(game.nextCard!),
        ],
      ]);

  /// « Objectif : Cheick Cissé 6/10 » pendant le 3-2-1.
  Widget _objective(CollectionCard card) {
    final CardProgress? progress = card.progress;
    return Container(
      key: const Key('league-objective'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: rarityColor(card.rarity).withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          CollectionCardArt(card: card, width: 36),
          const SizedBox(width: 10),
          Flexible(
            child: Text(
              'Objectif : ${card.name}'
              '${progress == null ? '' : ' ${progress.current}/${progress.target}'}',
              style: GoogleFonts.nunito(
                fontSize: 15,
                fontWeight: FontWeight.w900,
                color: AppColors.textDark,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Puce de la carte visée, à la place de « Choisis la bonne réponse » :
  /// même hauteur, les réponses ne bougent pas.
  Widget _cardChip(CardProgressUpdate card) {
    final Color color =
        card.completed ? const Color(0xFFB45309) : rarityColor(card.rarity);
    return Container(
      key: Key(card.completed ? 'league-card-won' : 'league-card-progress'),
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: card.completed ? AppColors.gold : color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(
            card.completed ? Icons.auto_awesome_rounded : Icons.style_rounded,
            size: 15,
            color: color,
          ),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              card.completed ? 'Carte gagnée ! ${card.name}' : card.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.nunito(
                fontSize: 13,
                fontWeight: FontWeight.w900,
                color: card.completed ? AppColors.textDark : color,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Une pastille par question : ✓/✗ dès que le verdict arrive.
  Widget _sharedProgress(LeagueGame game) => Row(
        key: const Key('league-question-progress'),
        children: <Widget>[
          for (int i = 0; i < game.questions.length; i++)
            Expanded(child: Center(child: _verdictDot(i))),
        ],
      );

  Widget _verdictDot(int index) {
    Color fill = Colors.white;
    Color border = AppColors.neutral;
    Color iconColor = Colors.white;
    IconData? icon;
    if (_verdicts.containsKey(index)) {
      final bool? verdict = _verdicts[index];
      fill = border = verdict == true
          ? AppColors.correct
          : verdict == false
              ? AppColors.incorrect
              : AppColors.textGray;
      icon = verdict == true
          ? Icons.check_rounded
          : verdict == false
              ? Icons.close_rounded
              : Icons.question_mark_rounded;
    } else if (_sent.contains(index)) {
      // Réponse envoyée, verdict en attente.
      fill = border = AppColors.orange.withValues(alpha: 0.45);
    } else if (index == _index) {
      border = AppColors.orange;
    } else if (_skipped.contains(index)) {
      // Passée : elle reviendra.
      border = iconColor = AppColors.textGray;
      icon = Icons.redo_rounded;
    }
    return AnimatedContainer(
      key: Key('league-verdict-$index'),
      duration: const Duration(milliseconds: 200),
      width: 22,
      height: 22,
      decoration: BoxDecoration(
        color: fill,
        shape: BoxShape.circle,
        border: Border.all(color: border, width: 2),
      ),
      child: icon == null ? null : Icon(icon, size: 14, color: iconColor),
    );
  }

  Widget _centered(List<Widget> children) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: children),
        ),
      );

  Widget _buildQuestion(LeagueGame game) {
    final LeagueQuestion question = game.questions[_index];
    final bool shared = _isShared;
    // Partagé : la barre se mesure au temps de départ (pleine au-delà).
    final int limitMs = shared ? game.startSeconds * 1000 : _limitMs;
    final int remainingMs = shared
        ? _shared!.remainingMs
        : (_limitMs - _clock.elapsedMilliseconds).clamp(0, _limitMs);
    final double left = (remainingMs / limitMs).clamp(0.0, 1.0);
    final int secondsLeft = (remainingMs / 1000).ceil();
    final Color timerColor = (shared ? remainingMs < 3000 : left < 0.3)
        ? AppColors.incorrect
        : AppColors.orange;
    final bool flash = shared && _now() < _flashUntil;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
      children: <Widget>[
        Row(
          children: <Widget>[
            Text(
              'QUESTION ${_index + 1} SUR ${game.questions.length}',
              style: GoogleFonts.nunito(
                fontSize: 11,
                letterSpacing: 0.9,
                fontWeight: FontWeight.w900,
                color: AppColors.textGray,
              ),
            ),
            const Spacer(),
            if (shared && _coins != null && game.helpers.hint.available) ...[
              _coinChip(_coins!),
              const SizedBox(width: 6),
            ],
            Container(
              key: const Key('league-points'),
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF7ED),
                borderRadius: BorderRadius.circular(9),
              ),
              child: Text(
                '$_points pts',
                style: GoogleFonts.nunito(
                  fontSize: 12,
                  fontWeight: FontWeight.w900,
                  color: AppColors.orange,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (shared)
          _sharedProgress(game)
        else
          Row(
            key: const Key('league-question-progress'),
            children: <Widget>[
              for (int questionIndex = 0;
                  questionIndex < game.questions.length;
                  questionIndex++) ...<Widget>[
                Expanded(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOut,
                    height: 4,
                    decoration: BoxDecoration(
                      color: questionIndex <= _index
                          ? AppColors.orange
                          : AppColors.neutral,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
                if (questionIndex < game.questions.length - 1)
                  const SizedBox(width: 4),
              ],
            ],
          ),
        const SizedBox(height: 22),
        Row(
          children: <Widget>[
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: _cardFlash != null && _now() < _cardFlashUntil
                    ? _cardChip(_cardFlash!)
                    : Text(
                        'Choisis la bonne réponse',
                        style: GoogleFonts.nunito(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textGray,
                        ),
                      ),
              ),
            ),
            AnimatedOpacity(
              opacity: flash ? 1 : 0,
              duration: const Duration(milliseconds: 200),
              child: Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Text(
                  '+$_flashSeconds s',
                  key: const Key('league-seconds-added'),
                  style: GoogleFonts.nunito(
                    fontSize: 14,
                    fontWeight: FontWeight.w900,
                    color: AppColors.correct,
                  ),
                ),
              ),
            ),
            Container(
              key: const Key('league-timer'),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: timerColor.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  if (shared && _shared!.isPaused)
                    Icon(
                      Icons.pause_rounded,
                      key: const Key('league-paused'),
                      size: 17,
                      color: timerColor,
                    )
                  else
                    Icon(Icons.schedule_rounded, size: 17, color: timerColor),
                  const SizedBox(width: 5),
                  Text(
                    '${secondsLeft}s',
                    style: GoogleFonts.nunito(
                      fontSize: 14,
                      fontWeight: FontWeight.w900,
                      color: timerColor,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: LinearProgressIndicator(
            value: left,
            minHeight: 3,
            backgroundColor: timerColor.withValues(alpha: 0.12),
            color: timerColor,
          ),
        ),
        if (shared && _locked) ...<Widget>[
          const SizedBox(height: 12),
          Text(
            _allAnswered
                ? 'Vérification de tes réponses…'
                : 'Temps écoulé ! Vérification de tes réponses…',
            key: const Key('league-locked'),
            textAlign: TextAlign.center,
            style: GoogleFonts.nunito(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: _allAnswered ? AppColors.textGray : AppColors.incorrect,
            ),
          ),
        ],
        const SizedBox(height: 24),
        if (question.imageUrl != null) ...<Widget>[
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Image.network(
              question.imageUrl!,
              height: 176,
              width: double.infinity,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => const SizedBox.shrink(),
            ),
          ),
          const SizedBox(height: 20),
        ],
        Text(
          question.text,
          textAlign: TextAlign.left,
          style: GoogleFonts.nunito(
            fontSize: 21,
            height: 1.25,
            fontWeight: FontWeight.w900,
            color: AppColors.textDark,
          ),
        ),
        if (shared) ..._sharedHelpers(game),
        const SizedBox(height: 24),
        for (final MapEntry<int, LeagueOption> entry
            in question.options.asMap().entries)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: _optionButton(entry.value, entry.key),
          ),
      ],
    );
  }

  Widget _coinChip(int coins) => Container(
        key: const Key('league-coins'),
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: AppColors.coinBackground,
          borderRadius: BorderRadius.circular(9),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const Icon(
              Icons.monetization_on_rounded,
              size: 14,
              color: AppColors.coin,
            ),
            const SizedBox(width: 3),
            Text(
              '$coins',
              style: GoogleFonts.nunito(
                fontSize: 12,
                fontWeight: FontWeight.w900,
                color: AppColors.textDark,
              ),
            ),
          ],
        ),
      );

  /// Boutons « Indice » et « Passer », texte de l'indice acheté.
  List<Widget> _sharedHelpers(LeagueGame game) {
    final int index = _index;
    final bool hint = _hintOffered(index);
    final bool skip = game.helpers.skip.available;
    final bool buying = _hintRequests.containsKey(index);
    final String? hintText = _hints[index];
    return <Widget>[
      if (hint || skip) ...<Widget>[
        const SizedBox(height: 16),
        Row(
          children: <Widget>[
            if (hint)
              Expanded(
                child: _helperButton(
                  key: const Key('league-hint'),
                  icon: Icons.lightbulb_outline_rounded,
                  label: 'Indice',
                  price: game.helpers.hint.price,
                  busy: buying,
                  onPressed: _locked || buying ? null : _buyHint,
                ),
              ),
            if (hint && skip) const SizedBox(width: 10),
            if (skip)
              Expanded(
                child: _helperButton(
                  key: const Key('league-skip'),
                  icon: Icons.skip_next_rounded,
                  label: 'Passer',
                  onPressed: _canSkip ? _skipShared : null,
                ),
              ),
          ],
        ),
      ],
      if (hintText != null) ...<Widget>[
        const SizedBox(height: 12),
        Container(
          key: const Key('league-hint-text'),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFFFF3E8),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            'Indice : $hintText',
            style: GoogleFonts.nunito(
              fontWeight: FontWeight.w700,
              color: AppColors.textDark,
            ),
          ),
        ),
      ],
      if (_helperMessage != null) ...<Widget>[
        const SizedBox(height: 10),
        Text(
          _helperMessage!,
          key: const Key('league-helper-message'),
          style: GoogleFonts.nunito(
            fontWeight: FontWeight.w700,
            color: AppColors.incorrect,
          ),
        ),
      ],
    ];
  }

  Widget _helperButton({
    required Key key,
    required IconData icon,
    required String label,
    required VoidCallback? onPressed,
    int price = 0,
    bool busy = false,
  }) =>
      OutlinedButton(
        key: key,
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 44),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (busy)
                const SizedBox.square(
                  dimension: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else
                Icon(icon, size: 18),
              const SizedBox(width: 6),
              Text(
                label,
                style: GoogleFonts.nunito(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (price > 0) ...<Widget>[
                const SizedBox(width: 8),
                const Icon(
                  Icons.monetization_on_rounded,
                  size: 14,
                  color: AppColors.coin,
                ),
                const SizedBox(width: 2),
                Text(
                  '$price',
                  style: GoogleFonts.nunito(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textDark,
                  ),
                ),
              ],
            ],
          ),
        ),
      );

  Widget _optionButton(LeagueOption option, int index) {
    Color background = Colors.white;
    Color border = AppColors.neutral;
    Color markerBackground = AppColors.cardBg;
    Color markerForeground = AppColors.textGray;
    IconData? feedbackIcon;
    final bool shared = _isShared;
    // Partagé : pas de verdict sur la question, le joueur est déjà passé à
    // la suivante ; il s'affiche dans les pastilles du haut.
    final VoidCallback? onTap = shared
        ? (_locked ? null : () => _answerShared(option.id))
        : (_answering ? null : () => _answer(option.id));
    if (!shared && _answering) {
      if (option.id == _correct) {
        background = const Color(0xFFF0FDF4);
        border = AppColors.correct;
        markerBackground = AppColors.correct;
        markerForeground = Colors.white;
        feedbackIcon = Icons.check_rounded;
      } else if (option.id == _selected) {
        if (_correct == null) {
          background = const Color(0xFFFFF7ED);
          border = AppColors.orange;
          markerBackground = AppColors.orange;
          markerForeground = Colors.white;
        } else {
          background = const Color(0xFFFEF2F2);
          border = AppColors.incorrect;
          markerBackground = AppColors.incorrect;
          markerForeground = Colors.white;
          feedbackIcon = Icons.close_rounded;
        }
      }
    }
    return Material(
      color: background,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        key: Key('league-option-${option.id}'),
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 62),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: border, width: 1.5),
          ),
          child: Row(
            children: <Widget>[
              AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                width: 32,
                height: 32,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: markerBackground,
                  shape: BoxShape.circle,
                ),
                child: Text(
                  String.fromCharCode(65 + index),
                  style: GoogleFonts.nunito(
                    fontSize: 13,
                    fontWeight: FontWeight.w900,
                    color: markerForeground,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  option.text,
                  textAlign: TextAlign.left,
                  style: GoogleFonts.nunito(
                    fontSize: 15,
                    height: 1.25,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textDark,
                  ),
                ),
              ),
              if (_answering && option.id == _selected && _correct == null)
                const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.orange,
                  ),
                )
              else if (feedbackIcon != null)
                Icon(feedbackIcon, size: 20, color: border),
            ],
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
    final int? secondsLeft = result.remainingSeconds;
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 32),
      children: <Widget>[
        Text(
          '${result.correctAnswers} / ${result.totalQuestions}',
          textAlign: TextAlign.center,
          style: GoogleFonts.nunito(
            fontSize: 44,
            fontWeight: FontWeight.w900,
            color: AppColors.textDark,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          '+${result.leaguePoints} points de Ligue',
          textAlign: TextAlign.center,
          style: GoogleFonts.nunito(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: AppColors.orange,
          ),
        ),
        if (result.timeBonusPoints > 0)
          Text(
            // Déjà compris dans les points de Ligue.
            'dont +${result.timeBonusPoints} pts de bonus de temps'
            '${secondsLeft == null ? '' : ' ($secondsLeft s restantes)'}',
            key: const Key('league-time-bonus'),
            textAlign: TextAlign.center,
            style: GoogleFonts.nunito(
              fontWeight: FontWeight.w700,
              color: AppColors.correct,
            ),
          ),
        if (rankText.isNotEmpty) ...<Widget>[
          const SizedBox(height: 12),
          Text(
            rankText,
            key: const Key('league-rank-change'),
            textAlign: TextAlign.center,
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
          textAlign: TextAlign.center,
          style: GoogleFonts.nunito(color: AppColors.textGray),
        ),
        if (result.unlockedCards.isNotEmpty) ...<Widget>[
          const SizedBox(height: 20),
          for (final CollectionCard card in result.unlockedCards)
            _newCardTile(card),
        ],
        const SizedBox(height: 28),
        ..._resultActions(),
        if (result.recap.isNotEmpty) ...<Widget>[
          const SizedBox(height: 20),
          Text(
            'Tes réponses',
            style: GoogleFonts.nunito(
              fontSize: 18,
              fontWeight: FontWeight.w900,
              color: AppColors.textDark,
            ),
          ),
          const SizedBox(height: 12),
          for (final MapEntry<int, LeagueRecapItem> entry
              in result.recap.asMap().entries)
            _recapTile(entry.key, entry.value),
        ],
      ],
    );
  }

  /// Carte gagnée pendant la partie : sa fiche s'ouvre au tap.
  Widget _newCardTile(CollectionCard card) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Material(
          color: rarityColor(card.rarity).withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            key: Key('league-new-card-${card.id}'),
            borderRadius: BorderRadius.circular(14),
            onTap: () => showCollectionCardSheet(context, card),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: <Widget>[
                  CollectionCardArt(card: card, width: 42),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          'Nouvelle carte !',
                          style: GoogleFonts.nunito(
                            fontSize: 12,
                            fontWeight: FontWeight.w900,
                            color: rarityColor(card.rarity),
                          ),
                        ),
                        Text(
                          card.name,
                          style: GoogleFonts.nunito(
                            fontSize: 15,
                            fontWeight: FontWeight.w900,
                            color: AppColors.textDark,
                          ),
                        ),
                        const SizedBox(height: 2),
                        RarityChip(rarity: card.rarity, small: true),
                      ],
                    ),
                  ),
                  const Icon(
                    Icons.chevron_right_rounded,
                    color: AppColors.textGray,
                  ),
                ],
              ),
            ),
          ),
        ),
      );

  /// Une question du récapitulatif : ta réponse, et la bonne si tu t'es
  /// trompé.
  Widget _recapTile(int index, LeagueRecapItem item) {
    final Color color =
        item.isCorrect ? AppColors.correct : AppColors.incorrect;
    final LeagueOption? yours = item.yourOption;
    final LeagueOption? correct = item.correctOption;
    return Container(
      key: Key('league-recap-$index'),
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.neutral),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(
            !item.answered
                ? Icons.remove_circle_outline_rounded
                : item.isCorrect
                    ? Icons.check_circle_rounded
                    : Icons.cancel_rounded,
            color: item.answered ? color : AppColors.textGray,
            size: 22,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  item.text,
                  style: GoogleFonts.nunito(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textDark,
                  ),
                ),
                if (item.hintUsed) ...<Widget>[
                  const SizedBox(height: 4),
                  _hintBadge(index),
                ],
                if (item.card != null) ...<Widget>[
                  const SizedBox(height: 4),
                  Row(
                    key: Key('league-recap-card-$index'),
                    children: <Widget>[
                      Icon(
                        item.card!.completed
                            ? Icons.auto_awesome_rounded
                            : Icons.style_rounded,
                        size: 14,
                        color: rarityColor(item.card!.rarity),
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          item.card!.completed
                              ? 'Carte gagnée : ${item.card!.name}'
                              : item.card!.label,
                          style: GoogleFonts.nunito(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: rarityColor(item.card!.rarity),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 4),
                Text(
                  item.answered && yours != null
                      ? 'Ta réponse : ${yours.text}'
                      : 'Pas de réponse',
                  style: GoogleFonts.nunito(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: item.answered ? color : AppColors.textGray,
                  ),
                ),
                if (!item.isCorrect && correct != null)
                  Text(
                    'Bonne réponse : ${correct.text}',
                    style: GoogleFonts.nunito(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AppColors.correct,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: <Widget>[
              Text(
                '+${item.points} pts',
                style: GoogleFonts.nunito(
                  fontSize: 13,
                  fontWeight: FontWeight.w900,
                  color:
                      item.points > 0 ? AppColors.orange : AppColors.textGray,
                ),
              ),
              if (item.imageUrl != null) ...<Widget>[
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.network(
                    item.imageUrl!,
                    width: 48,
                    height: 48,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _hintBadge(int index) => Container(
        key: Key('league-recap-hint-$index'),
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(
          color: const Color(0xFFFFF3E8),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const Icon(
              Icons.lightbulb_outline_rounded,
              size: 13,
              color: AppColors.orange,
            ),
            const SizedBox(width: 3),
            Text(
              'indice',
              style: GoogleFonts.nunito(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: AppColors.orange,
              ),
            ),
          ],
        ),
      );

  List<Widget> _resultActions() => <Widget>[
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
          onPressed: () => context.go('/home/league'),
          child: const Text('Voir mon groupe'),
        ),
      ];
}
