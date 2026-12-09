import 'dart:async';
import 'dart:math';

import 'league_api.dart';

/// Heure locale en millisecondes, croissante (un chronomètre).
typedef LeagueClock = int Function();

/// Chrono partagé d'une partie de Ligue (saison `timer: shared`) : un seul
/// temps pour toute la partie. Le serveur fait foi : chaque `remaining_ms`
/// reçu recale l'affichage, moins le temps écoulé depuis l'envoi.
class LeagueSharedTimer {
  LeagueSharedTimer({required int startMs, required LeagueClock clock})
      : _clock = clock,
        _anchorMs = startMs,
        _anchorAt = clock();

  final LeagueClock _clock;
  int _anchorMs;
  int _anchorAt;
  bool _running = false;

  /// Pauses d'indice `[début, fin)` ; la dernière peut finir plus tard.
  final List<(int, int)> _pauses = <(int, int)>[];

  /// Le chrono part quand la 1re question s'affiche.
  void start() {
    _anchorAt = _clock();
    _running = true;
  }

  /// Fige le temps restant (toutes les questions répondues).
  void stop() {
    _anchorMs = remainingMs;
    _running = false;
  }

  bool get isRunning => _running;

  int get remainingMs => _running
      ? max(0, _anchorMs - activeMsBetween(_anchorAt, _clock()))
      : max(0, _anchorMs);

  /// Arrête le chrono [ms] ms à partir de maintenant (lecture d'un indice).
  void pause(int ms) {
    endPause();
    final int now = _clock();
    if (ms > 0) _pauses.add((now, now + ms));
  }

  /// Fin de la pause en cours, plus tôt que prévu (le joueur a répondu ou
  /// est passé à une autre question).
  void endPause() {
    if (_pauses.isEmpty) return;
    final int now = _clock();
    final (int from, int to) = _pauses.last;
    if (to > now) _pauses.last = (from, max(from, now));
  }

  bool get isPaused {
    if (!_running || _pauses.isEmpty) return false;
    final int now = _clock();
    final (int from, int to) = _pauses.last;
    return from <= now && now < to;
  }

  /// Temps écoulé entre [from] et [to], pauses retirées.
  int activeMsBetween(int from, int to) {
    int paused = 0;
    for (final (int start, int end) in _pauses) {
      paused += max(0, min(end, to) - max(start, from));
    }
    return max(0, to - from - paused);
  }

  /// Temps restant selon le serveur, pour une requête partie à [sentAt].
  void sync(int serverRemainingMs, {required int sentAt}) {
    if (!_running) return;
    _anchorMs = serverRemainingMs;
    _anchorAt = sentAt;
  }
}

/// Réponse en attente d'envoi.
class LeagueQueuedAnswer {
  const LeagueQueuedAnswer({
    required this.index,
    required this.questionId,
    required this.optionId,
    required this.timeMs,
    this.after,
  });

  /// Position de la question dans la partie.
  final int index;
  final int questionId;
  final int? optionId;

  /// Temps passé sur cette question seulement (tous ses passages, pauses
  /// retirées).
  final int timeMs;

  /// Achat d'indice en cours : la réponse part après lui, sinon le serveur
  /// la refuserait (`already_answered`).
  final Future<void>? after;
}

/// Envoie les réponses une à une, dans l'ordre où le joueur répond, sans
/// le bloquer. [onVerdict] reçoit `null` si l'envoi a échoué, et l'heure de
/// l'envoi pour recaler le chrono.
class LeagueAnswerQueue {
  LeagueAnswerQueue({
    required this.send,
    required this.onVerdict,
    required LeagueClock clock,
  }) : _clock = clock;

  final Future<LeagueAnswerResult> Function(LeagueQueuedAnswer answer) send;
  final void Function(
    LeagueQueuedAnswer answer,
    LeagueAnswerResult? result,
    int sentAt,
  ) onVerdict;
  final LeagueClock _clock;

  final List<LeagueQueuedAnswer> _waiting = <LeagueQueuedAnswer>[];
  bool _draining = false;
  bool _sending = false;
  bool _closed = false;
  Completer<void>? _idle;
  Future<void>? _first;

  /// Réponses pas encore jugées (en cours d'envoi comprise).
  int get pending => _waiting.length + (_sending ? 1 : 0);

  /// Tâche en tête de file (`ready`) : lancée tout de suite, les réponses
  /// partent après elle, qu'elle réussisse ou non.
  void runFirst(Future<void> Function() task) {
    _first = Future<void>.sync(task).then<void>((_) {}, onError: (_) {});
  }

  /// Se termine quand la tâche de tête (`ready`) est finie.
  Future<void> get firstDone => _first ?? Future<void>.value();

  void add(LeagueQueuedAnswer answer) {
    if (_closed) return;
    _waiting.add(answer);
    unawaited(_drain());
  }

  /// Chrono terminé côté serveur : les réponses pas encore parties ne
  /// rapporteraient plus rien, elles ne sont pas envoyées.
  void close() {
    _closed = true;
    _waiting.clear();
    if (!_sending) _completeIdle();
  }

  /// Se termine quand plus aucune réponse n'attend son verdict.
  Future<void> whenIdle() {
    if (pending == 0) return Future<void>.value();
    return (_idle ??= Completer<void>()).future;
  }

  Future<void> _drain() async {
    if (_draining) return;
    _draining = true;
    final Future<void>? first = _first;
    if (first != null) await first;
    while (_waiting.isNotEmpty && !_closed) {
      final LeagueQueuedAnswer answer = _waiting.removeAt(0);
      _sending = true;
      final Future<void>? after = answer.after;
      if (after != null) {
        await after.then<void>((_) {}, onError: (_) {});
        if (_closed) {
          _sending = false;
          break;
        }
      }
      final int sentAt = _clock();
      LeagueAnswerResult? result;
      try {
        result = await send(answer);
      } catch (_) {
        result = null;
      }
      _sending = false;
      onVerdict(answer, result, sentAt);
    }
    _draining = false;
    _completeIdle();
  }

  void _completeIdle() {
    final Completer<void>? idle = _idle;
    _idle = null;
    if (idle != null && !idle.isCompleted) idle.complete();
  }
}
