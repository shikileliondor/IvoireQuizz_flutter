class QuizHelperConfig {
  const QuizHelperConfig({
    this.available = false,
    this.price = 0,
    this.used = false,
  });

  factory QuizHelperConfig.fromJson(dynamic value) {
    if (value is num) {
      return QuizHelperConfig(available: value > 0, price: value.toInt());
    }
    if (value is! Map) return const QuizHelperConfig();
    final price = _int(value['price'] ?? value['cost']) ?? 0;
    final availability = value['available'] ?? value['enabled'];
    return QuizHelperConfig(
      available: availability == null ? price > 0 : _bool(availability),
      price: price,
      used: _bool(value['used'] ?? value['already_used']),
    );
  }

  final bool available;
  final int price;
  final bool used;

  bool canUse({required int coins, bool used = false, bool busy = false}) =>
      available && !this.used && !used && !busy && price >= 0 && coins >= price;
}

bool shouldDisplayQuizHelpers({required bool offline}) => !offline;

class QuizRuntimeConfig {
  const QuizRuntimeConfig({
    this.sessionId,
    this.secondsPerQuestion,
    this.coinsBalance,
    this.hint = const QuizHelperConfig(),
    this.skip = const QuizHelperConfig(),
  });

  factory QuizRuntimeConfig.fromPayload(dynamic payload) {
    final root = _map(payload);
    final maps = _mapsDeep(root).toList();
    final session = _firstNamedMap(root, const <String>[
      'game_session',
      'session',
    ]);
    final helpersRaw = _firstValue(maps, const <String>[
      'helpers',
      'helper_config',
      'quiz_helpers',
    ]);
    final helpers = _helperMap(helpersRaw);
    return QuizRuntimeConfig(
      sessionId: _int(session['id']) ??
          _int(_firstValue(maps, const <String>['session_id'])),
      secondsPerQuestion: _positiveInt(
        _firstValue(maps, const <String>[
          'seconds_per_question',
          'question_duration_seconds',
          'chrono_seconds',
        ]),
      ),
      coinsBalance: _int(_firstValue(maps, const <String>['coins_balance'])) ??
          _int(_firstValue(maps, const <String>['coins'])) ??
          _coinsFromOwner(root),
      hint: QuizHelperConfig.fromJson(helpers['hint']),
      skip: QuizHelperConfig.fromJson(helpers['skip']),
    );
  }

  final int? sessionId;
  final int? secondsPerQuestion;
  final int? coinsBalance;
  final QuizHelperConfig hint;
  final QuizHelperConfig skip;
}

int questionDuration(Map<String, dynamic> question, {required int fallback}) =>
    _positiveInt(question['seconds_per_question']) ??
    _positiveInt(question['time_limit']) ??
    fallback;

int questionDurationForMode(
  Map<String, dynamic> question, {
  required String mode,
  required int? serverSecondsPerQuestion,
  required int fallback,
}) {
  if (mode == 'chrono' && serverSecondsPerQuestion != null) {
    return serverSecondsPerQuestion;
  }
  return questionDuration(
    question,
    fallback: serverSecondsPerQuestion ?? fallback,
  );
}

int timerStartSeconds({
  required int current,
  required int duration,
  required bool reset,
}) =>
    reset ? duration : current;

class QuizTimerState {
  const QuizTimerState({required this.secondsLeft, this.pausedUntil});

  final int secondsLeft;
  final DateTime? pausedUntil;

  bool get canAnswer => secondsLeft > 0;

  QuizTimerState tick(DateTime now) {
    if (pausedUntil != null && now.isBefore(pausedUntil!)) return this;
    return QuizTimerState(secondsLeft: secondsLeft > 0 ? secondsLeft - 1 : 0);
  }

  @override
  bool operator ==(Object other) =>
      other is QuizTimerState &&
      other.secondsLeft == secondsLeft &&
      other.pausedUntil == pausedUntil;

  @override
  int get hashCode => Object.hash(secondsLeft, pausedUntil);
}

class QuizHelperResult {
  QuizHelperResult({
    required this.coinsBalance,
    this.hint,
    this.timerPausedUntil,
  });

  factory QuizHelperResult.fromJson(Map<String, dynamic> json) {
    final balance = _int(json['coins_balance']);
    if (balance == null) throw const FormatException('coins_balance absent');
    return QuizHelperResult(
      coinsBalance: balance,
      hint: json['hint']?.toString(),
      timerPausedUntil: json['timer_paused_until'] == null
          ? null
          : DateTime.tryParse(json['timer_paused_until'].toString()),
    );
  }

  final int coinsBalance;
  final String? hint;
  final DateTime? timerPausedUntil;
}

Map<String, dynamic> skippedAnswer({
  required int questionId,
  required int responseTimeSeconds,
}) =>
    <String, dynamic>{
      'question_id': questionId,
      'selected_option_id': null,
      'response_time_seconds': responseTimeSeconds,
      'is_correct': false,
      'skipped': true,
      'score': 0,
    };

Map<String, dynamic> _map(dynamic value) => value is Map
    ? value.map((key, dynamic item) => MapEntry(key.toString(), item))
    : <String, dynamic>{};

Iterable<Map<String, dynamic>> _mapsDeep(dynamic value) sync* {
  if (value is Map) {
    final map = _map(value);
    yield map;
    for (final child in map.values) {
      yield* _mapsDeep(child);
    }
  } else if (value is List) {
    for (final child in value) {
      yield* _mapsDeep(child);
    }
  }
}

dynamic _firstValue(
  Iterable<Map<String, dynamic>> maps,
  List<String> keys,
) {
  for (final key in keys) {
    for (final map in maps) {
      if (map[key] != null) return map[key];
    }
  }
  return null;
}

Map<String, dynamic> _firstNamedMap(
  Map<String, dynamic> root,
  List<String> keys,
) {
  for (final map in _mapsDeep(root)) {
    for (final key in keys) {
      final candidate = _map(map[key]);
      if (candidate.isNotEmpty) return candidate;
    }
  }
  return const <String, dynamic>{};
}

Map<String, dynamic> _helperMap(dynamic raw) {
  if (raw is Map) return _map(raw);
  if (raw is! List) return const <String, dynamic>{};
  final result = <String, dynamic>{};
  for (final item in raw) {
    final helper = _map(item);
    final type = (helper['type'] ?? helper['key'] ?? helper['name'])
        ?.toString()
        .toLowerCase();
    if (type == 'hint' || type == 'indice') result['hint'] = helper;
    if (type == 'skip' || type == 'passer') result['skip'] = helper;
  }
  return result;
}

int? _coinsFromOwner(Map<String, dynamic> root) {
  const owners = <String>['user', 'player', 'wallet', 'stats'];
  for (final map in _mapsDeep(root)) {
    for (final owner in owners) {
      final owned = _map(map[owner]);
      final coins = _int(owned['coins'] ?? owned['balance']);
      if (coins != null) return coins;
    }
  }
  return null;
}

int? _int(dynamic value) =>
    value is num ? value.toInt() : int.tryParse(value?.toString() ?? '');

int? _positiveInt(dynamic value) {
  final parsed = _int(value);
  return parsed != null && parsed > 0 ? parsed : null;
}

bool _bool(dynamic value) =>
    value == true || value == 1 || value?.toString().toLowerCase() == 'true';
