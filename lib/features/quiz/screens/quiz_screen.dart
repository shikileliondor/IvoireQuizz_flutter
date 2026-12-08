import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/audio/app_audio_controller.dart';
import '../../../core/config/api_config.dart';
import '../../../core/theme/app_theme.dart';
import '../../offline/data/offline_pack_service.dart';
import '../../offline/domain/network_errors.dart';
import '../../offline/domain/offline_rules.dart';
import '../../offline/offline_coordinator.dart';
import '../models/quiz_runtime.dart';
import '../utils/logo_mode.dart';
import '../utils/question_payload.dart';
import '../utils/score_calculator.dart';
import '../widgets/logo_legal_notice.dart';
import '../widgets/question_image.dart';
import '../widgets/shrinkable_height.dart';

const _orange = Color(0xFFF77F00);
const _textDark = Color(0xFF1A1A2E);
const _textGray = Color(0xFF6B7280);
const _cardBg = Color(0xFFF8F9FA);
const _neutral = Color(0xFFE5E7EB);
const _correct = Color(0xFF22C55E);
const _incorrect = Color(0xFFEF4444);
final ValueNotifier<Map<String, dynamic>?> activeQuizDraftNotifier =
    ValueNotifier<Map<String, dynamic>?>(null);

class QuizScreen extends StatefulWidget {
  final int? categoryId;
  final String? categorySlug;
  final String mode;
  final String? challengeCode;
  final Map<String, dynamic>? resumeData;
  final int? campaignSessionId;
  final Map<String, dynamic>? campaignLevel;
  final Map<String, dynamic>? campaignRuntime;
  final List<Map<String, dynamic>>? campaignQuestions;
  final bool offlineCampaign;
  const QuizScreen({
    super.key,
    this.categoryId,
    this.categorySlug,
    this.challengeCode,
    this.resumeData,
    this.campaignSessionId,
    this.campaignLevel,
    this.campaignRuntime,
    this.campaignQuestions,
    this.offlineCampaign = false,
    required this.mode,
  });

  @override
  State<QuizScreen> createState() => _QuizScreenState();
}

class _QuizScreenState extends State<QuizScreen> {
  List<Map<String, dynamic>> _questions = [];
  int _currentIndex = 0;
  int? _selectedOptionId;
  bool _answered = false;
  bool _isCorrectAnswer = false;
  bool _hasStarted = false;
  bool _isLoading = false;
  String? _questionLoadError;
  bool _isSubmitting = false;
  bool _isCampaignAnswerSubmitting = false;
  String? _submitError;
  String? _helperError;
  bool _finishPending = false;
  int? _campaignCorrectAnswerId;
  int? _campaignPendingResponseTime;
  int _timeLeft = 20;
  int _questionDuration = 20;
  int? _serverSecondsPerQuestion;
  int? _activeSessionId;
  int _coinsBalance = 0;
  QuizHelperConfig _hintHelper = const QuizHelperConfig();
  QuizHelperConfig _skipHelper = const QuizHelperConfig();
  bool _hintUsed = false;
  bool _skipUsed = false;
  bool _helperRequestPending = false;
  String? _hintText;
  DateTime? _timerPausedUntil;
  bool _offlineGame = false;
  int _sessionStartTime = 0;
  Timer? _timer;
  String? _categorySlug;
  bool _logoGame = false;
  QuestionImageStatus _imageStatus = QuestionImageStatus.ready;
  int _imageAttempts = 0;
  List<Map<String, dynamic>> _answers = [];
  static const _storage = FlutterSecureStorage();

  /// Client HTTP de la partie en cours : le jeton n'est lu qu'une fois et la
  /// connexion reste ouverte d'une réponse à l'autre.
  Future<Dio>? _gameDioFuture;
  Dio? _gameDioClient;

  Future<Dio> _gameDio() => _gameDioFuture ??= () async {
        final token = await _storage.read(key: 'auth_token');
        if (token == null || token.isEmpty) {
          _gameDioFuture = null;
          throw StateError('Session expirée. Reconnecte-toi.');
        }
        return _gameDioClient = ApiConfig.createDio(
          authToken: token,
          keepConnectionFor: const Duration(seconds: 60),
        );
      }();

  /// Ouvre la connexion pendant que le joueur lit la première question :
  /// la première réponse n'a plus à l'établir.
  Future<void> _warmUpGameConnection(int sessionId) async {
    try {
      await (await _gameDio()).get<dynamic>('/v1/game-sessions/$sessionId');
    } catch (_) {
      // Simple préparation : la réponse reste envoyée normalement.
    }
  }

  @override
  void initState() {
    super.initState();
    _sessionStartTime = DateTime.now().millisecondsSinceEpoch;
    final saved = widget.resumeData;
    _categorySlug = widget.categorySlug ?? saved?['category_slug']?.toString();
    _logoGame = _categorySlug == logoCategorySlug;
    if (widget.mode == 'campaign' && widget.campaignQuestions != null) {
      _activeSessionId = widget.campaignSessionId;
      _offlineGame = widget.offlineCampaign;
      _applyRuntimeConfig(widget.campaignRuntime ?? widget.campaignLevel);
      // Hors ligne, indices et passes sont masqués : pas besoin du solde.
      if (!widget.offlineCampaign) unawaited(_refreshCoinsFromApi());
      final int? sessionId = widget.campaignSessionId;
      if (sessionId != null && !widget.offlineCampaign) {
        unawaited(_warmUpGameConnection(sessionId));
      }
      _questions = widget.campaignQuestions!
          .asMap()
          .entries
          .map((entry) => _normalizeQuestion(entry.value, entry.key))
          .whereType<Map<String, dynamic>>()
          .toList();
      _hasStarted = _questions.isNotEmpty;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _hasStarted) _beginQuestion();
      });
    } else if (saved != null && saved['questions'] is List) {
      _activeSessionId = _asInt(saved['active_session_id']);
      _coinsBalance = _asInt(saved['coins_balance']) ?? 0;
      _hintHelper = QuizHelperConfig.fromJson(saved['hint_helper']);
      _skipHelper = QuizHelperConfig.fromJson(saved['skip_helper']);
      _hintUsed = saved['hint_used'] == true;
      _skipUsed = saved['skip_used'] == true;
      _hintText = saved['hint_text']?.toString();
      _timerPausedUntil = saved['timer_paused_until'] == null
          ? null
          : DateTime.tryParse(saved['timer_paused_until'].toString())
              ?.toLocal();
      activeQuizDraftNotifier.value = saved;
      _questions = (saved['questions'] as List)
          .asMap()
          .entries
          .map((entry) => _normalizeQuestion(entry.value, entry.key))
          .whereType<Map<String, dynamic>>()
          .toList();
      _answers = (saved['answers'] as List? ?? const [])
          .whereType<Map>()
          .map((answer) => Map<String, dynamic>.from(answer))
          .toList();
      _currentIndex = ((_asInt(saved['current_index']) ?? 0)
          .clamp(0, _questions.isEmpty ? 0 : _questions.length - 1));
      _sessionStartTime = _asInt(saved['started_at']) ?? _sessionStartTime;
      _questionDuration =
          _asInt(saved['question_duration']) ?? _questionDuration;
      _serverSecondsPerQuestion = _asInt(saved['server_seconds_per_question']);
      _timeLeft = _questionDuration;
      _hasStarted = _questions.isNotEmpty;
      final currentId =
          _questions.isEmpty ? null : _questions[_currentIndex]['id'];
      final last = _answers.isEmpty ? null : _answers.last;
      if (last != null && last['question_id'] == currentId) {
        _selectedOptionId = _asInt(last['selected_option_id']);
        _answered = true;
        _isCorrectAnswer =
            isCorrectOption(_questions[_currentIndex], _selectedOptionId);
      }
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted || !_hasStarted) return;
        // Reprise d'une partie de Logos : mention légale à chaque entrée.
        if (_logoGame) await showLogoLegalNoticeDialog(context);
        if (!mounted) return;
        if (_answered) {
          Future.delayed(const Duration(seconds: 2), () {
            if (mounted) _nextQuestion();
          });
        } else {
          _beginQuestion();
        }
      });
    }
  }

  int? _asInt(dynamic value) =>
      value is int ? value : int.tryParse(value?.toString() ?? '');

  /// Temps accordé pour la question [questionId] (`time_limit`, ou le temps
  /// du chrono).
  int _durationOfQuestion(dynamic questionId) {
    for (final question in _questions) {
      if (question['id'] == questionId) {
        return questionDurationForMode(
          question,
          mode: widget.mode,
          serverSecondsPerQuestion: _serverSecondsPerQuestion,
          fallback: _questionDuration,
        );
      }
    }
    return _questionDuration;
  }

  void _applyRuntimeConfig(dynamic payload) {
    final config = QuizRuntimeConfig.fromPayload(payload);
    _activeSessionId = config.sessionId ?? _activeSessionId;
    if (config.secondsPerQuestion != null) {
      _serverSecondsPerQuestion = config.secondsPerQuestion;
      _questionDuration = config.secondsPerQuestion!;
      _timeLeft = _questionDuration;
    }
    if (config.coinsBalance != null) {
      _coinsBalance = config.coinsBalance!;
    }
    if (config.hint.available || config.hint.price > 0 || config.hint.used) {
      _hintHelper = config.hint;
    }
    if (config.skip.available || config.skip.price > 0 || config.skip.used) {
      _skipHelper = config.skip;
    }
  }

  Future<void> _refreshCoinsFromApi() async {
    try {
      final token = await _storage.read(key: 'auth_token');
      if (token == null || token.isEmpty) return;
      final response =
          await ApiConfig.createDio(authToken: token).get<dynamic>('/auth/me');
      final coins = QuizRuntimeConfig.fromPayload(response.data).coinsBalance;
      if (!mounted || coins == null) return;
      setState(() => _coinsBalance = coins);
    } on DioException {
      // La partie reste jouable si le profil ne peut pas être rafraîchi.
    }
  }

  Future<void> _persistDraft() async {
    if (widget.challengeCode != null ||
        widget.campaignSessionId != null ||
        _offlineGame ||
        _questions.isEmpty) {
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    final draft = <String, dynamic>{
      'category_id': widget.categoryId,
      'mode': widget.mode,
      'category_slug': _categorySlug,
      'questions': _questions,
      'answers': _answers,
      'current_index': _currentIndex,
      'started_at': _sessionStartTime,
      'question_duration': _questionDuration,
      'server_seconds_per_question': _serverSecondsPerQuestion,
      'active_session_id': _activeSessionId,
      'coins_balance': _coinsBalance,
      'hint_helper': <String, dynamic>{
        'available': _hintHelper.available,
        'price': _hintHelper.price,
        'used': _hintHelper.used,
      },
      'skip_helper': <String, dynamic>{
        'available': _skipHelper.available,
        'price': _skipHelper.price,
        'used': _skipHelper.used,
      },
      'hint_used': _hintUsed,
      'skip_used': _skipUsed,
      'hint_text': _hintText,
      'timer_paused_until': _timerPausedUntil?.toUtc().toIso8601String(),
    };
    await prefs.setString('active_quiz_draft', jsonEncode(draft));
    activeQuizDraftNotifier.value = draft;
  }

  @override
  void dispose() {
    _timer?.cancel();
    _gameDioClient?.close();
    super.dispose();
  }

  Future<void> _startQuiz() async {
    if (_isLoading || _hasStarted) return;
    setState(() {
      _hasStarted = true;
      _isLoading = true;
    });
    _sessionStartTime = DateTime.now().millisecondsSinceEpoch;
    await _loadQuestions();
  }

  Future<void> _loadQuestions() async {
    try {
      final token = await _storage.read(key: 'auth_token');

      debugPrint('=== QUIZ DEBUG ===');
      debugPrint('CATEGORY: ${widget.categoryId}');
      debugPrint('MODE: ${widget.mode}');

      if (token == null) {
        if (mounted) context.go('/auth');
        return;
      }

      final offline = OfflineCoordinator.instance;
      // Sans réseau du tout, la partie part du paquet sans attendre l'échec
      // des requêtes. Les défis demandent toujours le serveur.
      if (widget.challengeCode == null && !offline.hasNetwork) {
        await _loadOfflineQuestions();
        return;
      }
      final dio = ApiConfig.createDio(authToken: token);
      // Les parties jouées hors ligne partent avant d'en ouvrir une en ligne.
      await offline.syncBeforeGame();
      unawaited(_refreshCoinsFromApi());

      if (widget.challengeCode != null) {
        final challengeResponse =
            await dio.get('/challenges/${widget.challengeCode}');
        _applyRuntimeConfig(challengeResponse.data);
        final challengeList = _extractQuestionsPayload(challengeResponse.data);
        final challengeQuestions = challengeList
            .asMap()
            .entries
            .map((entry) => _normalizeQuestion(entry.value, entry.key))
            .whereType<Map<String, dynamic>>()
            .toList();
        if (challengeQuestions.isEmpty) {
          throw StateError('Le défi ne contient pas de questions.');
        }
        final dynamic challengeBody =
            _decodeIfJsonString(challengeResponse.data);
        final bool logoChallenge = hasLogoCategory(
                challengeBody is Map ? challengeBody['data'] : null) ||
            challengeQuestions.any(hasLogoCategory);
        if (!mounted) return;
        setState(() {
          _questions = challengeQuestions;
          _logoGame = logoChallenge;
          _isLoading = false;
          _questionLoadError = null;
        });
        // Défi accepté dans la catégorie Logos : mention légale d'abord.
        if (logoChallenge) await showLogoLegalNoticeDialog(context);
        if (mounted) _beginQuestion();
        return;
      }

      final Map<String, dynamic> params = quizQuestionQuery(
        mode: widget.mode,
        categoryId: widget.categoryId,
      );

      debugPrint('PARAMS: $params');

      final response = await dio.get(
        '/quiz/questions',
        queryParameters: params,
      );

      _applyRuntimeConfig(response.data);

      debugPrint('STATUS: ${response.statusCode}');
      debugPrint('DATA TYPE: ${response.data.runtimeType}');
      debugPrint('DATA: ${response.data}');

      final list = _extractQuestionsPayload(response.data);
      final questions = list
          .asMap()
          .entries
          .map((entry) => _normalizeQuestion(entry.value, entry.key))
          .whereType<Map<String, dynamic>>()
          .toList();

      debugPrint('QUESTIONS PAYLOAD TYPE: ${list.runtimeType}');
      debugPrint('QUESTIONS: ${questions.length}');

      if (questions.isNotEmpty) {
        if (!mounted) return;
        setState(() {
          _questions = questions;
          _isLoading = false;
        });
        await _persistDraft();
        if (mounted) _beginQuestion();
      } else {
        debugPrint('Aucune question exploitable dans la réponse API.');
        await _loadOfflineQuestions();
      }
    } on DioException catch (e) {
      debugPrint('DIO ERROR: ${e.message}');
      debugPrint('STATUS: ${e.response?.statusCode}');
      debugPrint('DATA: ${e.response?.data}');
      if (widget.challengeCode != null) {
        if (e.response?.statusCode == 401) {
          await _storage.delete(key: 'auth_token');
          if (mounted) context.go('/auth');
          return;
        }
        if (!mounted) return;
        final dynamic body = e.response?.data;
        setState(() {
          _isLoading = false;
          _questionLoadError = body is Map && body['message'] is String
              ? body['message'] as String
              : 'Impossible de charger ce défi. Vérifie le code puis réessaie.';
        });
        return;
      }
      if (e.response?.statusCode == 401) {
        await _loadOfflineQuestions();
        if (_offlineGame) {
          // La partie sera envoyée après la reconnexion.
          OfflineCoordinator.instance.markSessionExpired();
        } else {
          await _storage.delete(key: 'auth_token');
          if (mounted) context.go('/auth');
        }
        return;
      }
      if (shouldPlayOffline(e)) {
        await _loadOfflineQuestions();
        return;
      }
      // Refus du serveur (quiz du jour déjà joué…) : il vaut aussi hors ligne.
      if (!mounted) return;
      final dynamic body = e.response?.data;
      setState(() {
        _isLoading = false;
        _questionLoadError = body is Map && body['message'] is String
            ? body['message'] as String
            : 'Impossible de charger les questions. Réessaie.';
      });
    } catch (e) {
      debugPrint('ERROR: $e');
      if (widget.challengeCode != null) {
        if (!mounted) return;
        setState(() {
          _isLoading = false;
          _questionLoadError = e is StateError
              ? e.message
              : 'Impossible de charger ce défi. Vérifie le code puis réessaie.';
        });
        return;
      }
      await _loadOfflineQuestions();
    }
  }

  Future<void> _loadOfflineQuestions() async {
    final game = await OfflineCoordinator.instance.packs.quickGame(
      mode: widget.mode,
      categoryId: widget.categoryId,
    );
    final questions = game.questions
        .asMap()
        .entries
        .map((entry) => _normalizeQuestion(entry.value, entry.key))
        .whereType<Map<String, dynamic>>()
        .toList();
    if (!mounted) return;
    if (questions.isEmpty) {
      setState(() {
        _isLoading = false;
        _questionLoadError = game.unavailableMessage ??
            'Aucune question n’est disponible hors ligne.';
      });
      return;
    }
    setState(() {
      _questions = questions;
      _offlineGame = true;
      _isLoading = false;
      _questionLoadError = null;
      // Mode chrono : le temps par question du paquet (`chrono_seconds`).
      if (game.secondsPerQuestion != null) {
        _serverSecondsPerQuestion = game.secondsPerQuestion;
        _questionDuration = game.secondsPerQuestion!;
        _timeLeft = _questionDuration;
      }
    });
    _beginQuestion();
  }

  dynamic _decodeIfJsonString(dynamic payload) {
    if (payload is! String) return payload;
    try {
      final decoded = jsonDecode(payload);
      debugPrint('DATA DECODED TYPE: ${decoded.runtimeType}');
      return decoded;
    } on FormatException catch (e) {
      debugPrint('DATA JSON DECODE ERROR: $e');
      return payload;
    }
  }

  List<dynamic> _extractQuestionsPayload(dynamic payload) {
    final data = _decodeIfJsonString(payload);
    debugPrint('ROOT PAYLOAD TYPE: ${data.runtimeType}');
    final questions = extractQuestionPayload(data);
    debugPrint('QUESTIONS PAYLOAD LENGTH: ${questions.length}');
    return questions;
  }

  Map<String, dynamic>? _normalizeQuestion(dynamic json, int index) {
    if (json is! Map) {
      debugPrint(
        'QUESTION[$index] ignorée: type ${json.runtimeType} non supporté',
      );
      return null;
    }

    final question = _stringKeyMap(json);
    // Campagne (en ligne comme hors ligne) : les réponses s'appellent
    // `answers`.
    final dynamic rawOptions = widget.mode == 'campaign'
        ? (question['options'] ?? question['answers'])
        : question['options'];
    final options = _normalizeOptions(rawOptions);

    question['id'] = _parseInt(question['id']) ?? index + 1;
    question['question_text'] = _firstText(
      question,
      const ['question_text', 'question', 'text', 'label'],
    );
    question['explanation'] = _firstText(question, const ['explanation']);
    // 0 : badge neutre « Question » plutôt qu'un faux « Facile ».
    question['difficulty'] = parseDifficulty(question['difficulty']) ?? 0;
    question['options'] = options;

    debugPrint(
      'QUESTION[$index]: id=${question['id']}, '
      'options=${options.length}, keys=${question.keys.join(', ')}',
    );
    return question;
  }

  List<Map<String, dynamic>> _normalizeOptions(dynamic json) {
    if (json is! List) return <Map<String, dynamic>>[];
    return json
        .asMap()
        .entries
        .map((entry) => _normalizeOption(entry.value, entry.key))
        .toList();
  }

  Map<String, dynamic> _normalizeOption(dynamic json, int index) {
    if (json is String) {
      return <String, dynamic>{
        'id': index + 1,
        'option_text': json,
        'text': json,
        'label': json,
        'is_correct': false,
      };
    }

    if (json is Map) {
      final option = _stringKeyMap(json);
      final text = _firstText(
        option,
        const ['option_text', 'text', 'label'],
      );
      option['id'] = _parseInt(option['id']) ?? index + 1;
      option['option_text'] = text;
      option['text'] = option['text']?.toString() ?? text;
      option['label'] = option['label']?.toString() ?? text;
      option['is_correct'] = _parseBool(option['is_correct']);
      return option;
    }

    debugPrint(
      'OPTION[$index] remplacée par une option vide: '
      'type ${json.runtimeType} non supporté',
    );
    return <String, dynamic>{
      'id': index + 1,
      'option_text': '',
      'text': '',
      'label': '',
      'is_correct': false,
    };
  }

  List<Map<String, dynamic>> _optionsOf(Map<String, dynamic> question) {
    final options = question['options'];
    if (options is List<Map<String, dynamic>>) return options;
    if (options is List) return _normalizeOptions(options);
    return <Map<String, dynamic>>[];
  }

  Map<String, dynamic> _stringKeyMap(Map<dynamic, dynamic> json) {
    return json.map(
      (key, value) => MapEntry(key.toString(), value),
    );
  }

  String _firstText(Map<String, dynamic> json, List<String> keys) {
    for (final key in keys) {
      final value = json[key];
      if (value != null) return value.toString();
    }
    return '';
  }

  String _optionText(Map<String, dynamic> option) {
    return _firstText(option, const ['option_text', 'text', 'label']);
  }

  int? _parseInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '');
  }

  bool _parseBool(dynamic value) {
    if (value is bool) return value;
    if (value is num) return value != 0;
    final normalized = value?.toString().trim().toLowerCase();
    return normalized == 'true' || normalized == '1' || normalized == 'yes';
  }

  /// Affiche la question courante. Le chrono ne démarre qu'une fois son
  /// image affichée, s'il y en a une.
  void _beginQuestion() {
    final Map<String, dynamic> question = _questions[_currentIndex];
    final ImageProvider? image = _questionImage(question);
    _imageAttempts = 0;
    if (image == null) {
      setState(() => _imageStatus = isImageQuestion(question)
          ? QuestionImageStatus.failed
          : QuestionImageStatus.ready);
      _startTimer();
      _precacheNextImage();
      return;
    }
    unawaited(_loadCurrentImage(image));
  }

  /// Image gardée sur le téléphone (campagne hors ligne), sinon l'adresse
  /// du serveur.
  ImageProvider? _questionImage(Map<String, dynamic> question) {
    final String? path = questionLocalImagePath(question);
    if (path != null) return FileImage(File(path));
    final String? url = questionImageUrl(question);
    return url == null ? null : NetworkImage(url);
  }

  Future<void> _loadCurrentImage(ImageProvider image) async {
    final int index = _currentIndex;
    // Un nouvel essai repart du réseau plutôt que de l'échec gardé en cache.
    if (_imageAttempts > 0) await image.evict();
    if (!mounted) return;
    _imageAttempts++;
    setState(() => _imageStatus = QuestionImageStatus.loading);
    final bool loaded = await loadQuestionImage(image, context);
    if (!mounted || index != _currentIndex || _answered) return;
    if (loaded) {
      setState(() => _imageStatus = QuestionImageStatus.ready);
      _startTimer();
      _precacheNextImage();
    } else if (_imageAttempts < 2) {
      setState(() => _imageStatus = QuestionImageStatus.failed);
    } else {
      // Second échec : sans réponse, comme à l'expiration du chrono.
      setState(() => _imageStatus = QuestionImageStatus.failed);
      _timeLeft = 0;
      _onOptionSelected(null, allowExpired: true);
    }
  }

  /// Précharge l'image de la question suivante pendant que le joueur répond.
  void _precacheNextImage() {
    final int next = _currentIndex + 1;
    if (next >= _questions.length) return;
    final ImageProvider? image = _questionImage(_questions[next]);
    if (image == null) return;
    unawaited(precacheImage(image, context, onError: (_, __) {}));
  }

  void _startTimer({bool reset = true}) {
    _timer?.cancel();
    _questionDuration = _currentIndex < _questions.length
        ? questionDurationForMode(
            _questions[_currentIndex],
            mode: widget.mode,
            serverSecondsPerQuestion: _serverSecondsPerQuestion,
            fallback: _questionDuration,
          )
        : _questionDuration;
    _timeLeft = timerStartSeconds(
      current: _timeLeft,
      duration: _questionDuration,
      reset: reset,
    );
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_helperRequestPending) return;
      if (_timerPausedUntil != null &&
          DateTime.now().isBefore(_timerPausedUntil!)) {
        return;
      }
      _timerPausedUntil = null;
      if (_timeLeft <= 0) {
        timer.cancel();
        _onOptionSelected(null, allowExpired: true);
      } else {
        setState(() => _timeLeft--);
      }
    });
  }

  void _stopTimer() => _timer?.cancel();

  void _onOptionSelected(int? optionId, {bool allowExpired = false}) {
    if (_answered ||
        _isCampaignAnswerSubmitting ||
        _helperRequestPending ||
        (_timeLeft <= 0 && !allowExpired)) {
      return;
    }
    _stopTimer();
    if (widget.campaignSessionId != null && !widget.offlineCampaign) {
      _submitCampaignAnswer(optionId);
      return;
    }
    final responseTime = _questionDuration - _timeLeft;
    final question = _questions[_currentIndex];
    final bool isCorrect = isCorrectOption(question, optionId);
    if (widget.offlineCampaign) {
      final correct =
          _optionsOf(question).where((option) => option['is_correct'] == true);
      _campaignCorrectAnswerId =
          correct.isEmpty ? null : _parseInt(correct.first['id']);
    }
    setState(() {
      _selectedOptionId = optionId;
      _answered = true;
      _isCorrectAnswer = isCorrect;
    });
    unawaited(
      AppAudioController.instance.playEffect(
        GameSound.forAnswer(isCorrect: isCorrect),
      ),
    );
    _answers.add({
      'question_id': question['id'],
      'selected_option_id': optionId,
      'response_time_seconds': responseTime.clamp(0, 30),
    });
    _persistDraft();
    Future.delayed(const Duration(seconds: 2), () {
      if (!mounted) return;
      _nextQuestion();
    });
  }

  void _nextQuestion() {
    if (_currentIndex < _questions.length - 1) {
      setState(() {
        _currentIndex++;
        _selectedOptionId = null;
        _answered = false;
        _isCorrectAnswer = false;
        _campaignCorrectAnswerId = null;
        _submitError = null;
        _helperError = null;
        _campaignPendingResponseTime = null;
        _hintUsed = false;
        _skipUsed = false;
        _hintText = null;
        _timerPausedUntil = null;
        _timeLeft = _questionDuration;
      });
      _persistDraft();
      _beginQuestion();
    } else {
      _submitSession();
    }
  }

  Future<void> _buyHint() async {
    final sessionId = _activeSessionId;
    if (sessionId == null ||
        _currentIndex >= _questions.length ||
        _isCampaignAnswerSubmitting ||
        !_hintHelper.canUse(
          coins: _coinsBalance,
          used: _hintUsed,
          busy: _helperRequestPending,
        )) {
      return;
    }
    setState(() {
      _helperRequestPending = true;
      _submitError = null;
      _helperError = null;
    });
    try {
      final payload = await _postHelper(
        sessionId: sessionId,
        questionId: _parseInt(_questions[_currentIndex]['id'])!,
        action: 'hint',
      );
      if (!mounted) return;
      final result = QuizHelperResult.fromJson(payload);
      setState(() {
        _coinsBalance = result.coinsBalance;
        _hintText = result.hint ?? '';
        _hintUsed = true;
        _timerPausedUntil = result.timerPausedUntil?.toLocal();
        _helperRequestPending = false;
      });
      unawaited(_persistDraft());
    } on DioException catch (error) {
      await _handleHelperError(error, action: 'hint');
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _helperRequestPending = false;
        _helperError = 'Réponse du serveur invalide. Réessaie.';
      });
    }
  }

  Future<void> _skipQuestion() async {
    final sessionId = _activeSessionId;
    if (sessionId == null ||
        _currentIndex >= _questions.length ||
        _isCampaignAnswerSubmitting ||
        !_skipHelper.canUse(
          coins: _coinsBalance,
          used: _skipUsed,
          busy: _helperRequestPending,
        )) {
      return;
    }
    _stopTimer();
    setState(() {
      _helperRequestPending = true;
      _submitError = null;
      _helperError = null;
    });
    try {
      final question = _questions[_currentIndex];
      final payload = await _postHelper(
        sessionId: sessionId,
        questionId: _parseInt(question['id'])!,
        action: 'skip',
      );
      if (!mounted) return;
      final result = QuizHelperResult.fromJson(payload);
      _answers.add(skippedAnswer(
        questionId: _parseInt(question['id'])!,
        responseTimeSeconds: _questionDuration - _timeLeft,
      ));
      setState(() {
        _coinsBalance = result.coinsBalance;
        _skipUsed = true;
        _helperRequestPending = false;
      });
      _nextQuestion();
    } on DioException catch (error) {
      await _handleHelperError(error, action: 'skip');
      if (mounted && !_answered) _startTimer(reset: false);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _helperRequestPending = false;
        _helperError = 'Réponse du serveur invalide. Réessaie.';
      });
      _startTimer(reset: false);
    }
  }

  Future<Map<String, dynamic>> _postHelper({
    required int sessionId,
    required int questionId,
    required String action,
  }) async {
    final Dio dio;
    try {
      dio = await _gameDio();
    } on StateError {
      throw DioException(
        requestOptions: RequestOptions(),
        response: Response<dynamic>(
          requestOptions: RequestOptions(),
          statusCode: 401,
        ),
      );
    }
    final response = await dio.post<dynamic>(
      '/v1/game-sessions/$sessionId/questions/$questionId/$action',
    );
    final decoded = _decodeIfJsonString(response.data);
    final dynamic raw = decoded is Map ? (decoded['data'] ?? decoded) : null;
    if (raw is! Map) throw const FormatException('Helper payload absent');
    return raw.map((key, value) => MapEntry(key.toString(), value));
  }

  Future<void> _handleHelperError(
    DioException error, {
    required String action,
  }) async {
    final status = error.response?.statusCode;
    final dynamic body = error.response?.data;
    if (status == 401) {
      await _storage.delete(key: 'auth_token');
      if (mounted) context.go('/auth');
      return;
    }
    final fallback = switch (status) {
      409 => 'Cette aide a déjà été utilisée.',
      422 => 'Solde insuffisant ou aide indisponible.',
      429 => 'Trop de tentatives. Réessaie dans un instant.',
      _ => 'Impossible d’utiliser cette aide. Réessaie.',
    };
    if (!mounted) return;
    setState(() {
      _helperRequestPending = false;
      _helperError = body is Map && body['message'] is String
          ? body['message'] as String
          : fallback;
      if (status == 409) {
        if (action == 'hint') _hintUsed = true;
        if (action == 'skip') _skipUsed = true;
      }
    });
  }

  Future<void> _submitCampaignAnswer(int? optionId) async {
    final sessionId = widget.campaignSessionId;
    if (sessionId == null || _currentIndex >= _questions.length) return;
    final question = _questions[_currentIndex];
    _campaignPendingResponseTime ??=
        (_questionDuration - _timeLeft).clamp(0, 300);
    setState(() {
      _selectedOptionId = optionId;
      _isCampaignAnswerSubmitting = true;
      _submitError = null;
      _finishPending = false;
    });

    try {
      final dio = await _gameDio();
      final response = await dio.post<dynamic>(
        '/v1/game-sessions/$sessionId/answer',
        data: <String, dynamic>{
          'question_id': question['id'],
          'answer_id': optionId,
          'response_time': _campaignPendingResponseTime,
        },
      );
      final dynamic envelope = response.data;
      final dynamic payload = envelope is Map ? envelope['data'] : null;
      if (response.statusCode != 200 ||
          envelope is! Map ||
          envelope['success'] != true ||
          payload is! Map ||
          payload['is_correct'] is! bool) {
        throw StateError('Réponse serveur invalide. Réessaie.');
      }

      final int? correctAnswerId = _parseInt(payload['correct_answer_id']);
      question['explanation'] =
          payload['explanation']?.toString() ?? question['explanation'] ?? '';
      _answers.add(<String, dynamic>{
        'question_id': question['id'],
        'selected_option_id': optionId,
        'response_time_seconds': _campaignPendingResponseTime,
        'is_correct': payload['is_correct'],
      });
      if (!mounted) return;
      setState(() {
        _campaignCorrectAnswerId = correctAnswerId;
        _isCorrectAnswer = payload['is_correct'] as bool;
        _answered = true;
        _isCampaignAnswerSubmitting = false;
        _campaignPendingResponseTime = null;
      });
      unawaited(
        AppAudioController.instance.playEffect(
          GameSound.forAnswer(isCorrect: _isCorrectAnswer),
        ),
      );
      Future.delayed(const Duration(seconds: 2), () {
        if (mounted) _nextQuestion();
      });
    } on DioException catch (error) {
      if (!mounted) return;
      final dynamic body = error.response?.data;
      setState(() {
        _isCampaignAnswerSubmitting = false;
        _submitError = body is Map && body['message'] is String
            ? body['message'] as String
            : 'La réponse n’a pas été envoyée. Vérifie ta connexion et réessaie.';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isCampaignAnswerSubmitting = false;
        _submitError = error is StateError
            ? error.message
            : 'La réponse n’a pas été envoyée. Réessaie.';
      });
    }
  }

  Future<void> _submitSession() async {
    setState(() => _isSubmitting = true);
    if (widget.offlineCampaign) {
      final correct = countCorrectAnswers(_questions, _answers);
      final levelId = _asInt(widget.campaignLevel?['id']);
      if (levelId == null) {
        setState(() {
          _isSubmitting = false;
          _submitError = 'Niveau hors ligne invalide.';
        });
        return;
      }
      final level = widget.campaignLevel ?? const <String, dynamic>{};
      final String levelName =
          (level['name'] ?? level['title'] ?? 'Campagne').toString();
      final String? cityName = level['city_name']?.toString();
      OfflineLevelResult? local;
      try {
        local = await OfflineCoordinator.instance.packs.completeCampaignLevel(
          levelId: levelId,
          correct: correct,
          total: _questions.length,
          now: DateTime.now(),
        );
      } on StateError catch (error) {
        // Paquet remplacé pendant la partie : le serveur tranchera à l'envoi.
        debugPrint('[Hors ligne] progression locale non appliquée : $error');
      }
      final num passingScore = local?.passingScore ??
          num.tryParse(level['passing_score']?.toString() ?? '') ??
          50;
      final outcome = local?.outcome ??
          campaignOutcome(
            correct: correct,
            total: _questions.length,
            passingScore: passingScore,
          );
      await OfflineCoordinator.instance.enqueueCampaign(
        <String, dynamic>{
          'level_id': levelId,
          'mode': level['offline_mode'] ?? 'level',
          'answers': _answers
              .map((answer) => <String, dynamic>{
                    'question_id': answer['question_id'],
                    'answer_id': answer['selected_option_id'],
                    // Jamais plus que la limite de cette question.
                    'response_time': (_asInt(answer['response_time_seconds']) ??
                            0)
                        .clamp(0, _durationOfQuestion(answer['question_id'])),
                  })
              .toList(),
        },
        label: cityName == null ? levelName : '$cityName · $levelName',
      );
      if (mounted) {
        context.go('/result', extra: <String, dynamic>{
          'mode': 'campaign',
          'level': widget.campaignLevel,
          'category': <String, dynamic>{'name': levelName},
          'correct_answers': correct,
          'total_questions': _questions.length,
          'total_score': correct * offlinePointsPerCorrectAnswer,
          'accuracy': outcome.accuracy,
          'answers': _answers,
          'offline': true,
          'campaign_passed': outcome.won,
          'passing_score': passingScore,
          if (local != null) 'lives_left': local.lives.lives,
          if (local?.lives.nextLifeAt != null)
            'next_life_at': local!.lives.nextLifeAt!.toIso8601String(),
        });
      }
      return;
    }
    if (widget.campaignSessionId != null) {
      try {
        final dio = await _gameDio();
        final response = await dio.post<dynamic>(
          '/v1/game-sessions/${widget.campaignSessionId}/finish',
        );
        final dynamic envelope = response.data;
        final dynamic payload = envelope is Map ? envelope['data'] : null;
        if (response.statusCode != 200 ||
            envelope is! Map ||
            envelope['success'] != true ||
            payload is! Map) {
          throw StateError('Le résultat de la campagne est invalide.');
        }
        final prefs = await SharedPreferences.getInstance();
        await prefs.remove('active_quiz_draft');
        await prefs.remove('home_cache');
        activeQuizDraftNotifier.value = null;
        if (mounted) {
          context.go('/result', extra: <String, dynamic>{
            'mode': 'campaign',
            'level': widget.campaignLevel,
            'category': <String, dynamic>{
              'name': widget.campaignLevel?['name'] ?? 'Campagne',
            },
            'correct_answers': payload['correct_answers'] ?? 0,
            'total_questions': _questions.length,
            'total_score': payload['score'] ?? 0,
            'score': payload['score'] ?? 0,
            'xp_earned': payload['xp_earned'] ?? 0,
            'coins_earned': payload['coins_earned'] ?? 0,
            'gems_earned': payload['gems_earned'] ?? 0,
            'accuracy': payload['accuracy'] ?? 0,
            'answers': _answers,
            'rewards': payload['rewards'],
            'unlocked_badges': payload['unlocked_badges'],
            'streak': payload['streak'],
            'city_completed': payload['city_completed'],
          });
        }
      } on DioException catch (error) {
        if (!mounted) return;
        final dynamic body = error.response?.data;
        setState(() {
          _isSubmitting = false;
          _submitError = body is Map && body['message'] is String
              ? body['message'] as String
              : 'Impossible de terminer la session. Réessaie.';
          _finishPending = true;
        });
      } catch (error) {
        if (!mounted) return;
        setState(() {
          _isSubmitting = false;
          _submitError = error is StateError
              ? error.message
              : 'Impossible de terminer la session. Réessaie.';
          _finishPending = true;
        });
      }
      return;
    }
    if (widget.challengeCode != null) {
      try {
        final token = await _storage.read(key: 'auth_token');
        final dio = ApiConfig.createDio(authToken: token);
        final response =
            await dio.post('/challenges/${widget.challengeCode}/submit', data: {
          'answers': _answers
              .map((answer) => {
                    'question_id': answer['question_id'],
                    'answer_id': answer['selected_option_id'],
                    'response_time': answer['response_time_seconds'],
                  })
              .toList(),
        });
        final payload = response.data is Map ? response.data['data'] : null;
        if (payload is Map && mounted) {
          context.go('/result', extra: {
            'correct_answers': payload['your_correct'] ?? 0,
            'total_questions': _questions.length,
            'total_score': payload['your_score'] ?? 0,
            'challenge_code': widget.challengeCode,
            'challenge_status': payload['status'],
            'challenger_score': payload['challenger_score'],
            'opponent_score': payload['opponent_score'],
            'winner_id': payload['winner_id'],
          });
        }
      } catch (e) {
        debugPrint('CHALLENGE SUBMIT ERROR: $e');
        if (!mounted) return;
        final dynamic body = e is DioException ? e.response?.data : null;
        setState(() {
          _isSubmitting = false;
          _submitError = body is Map && body['message'] is String
              ? body['message'] as String
              : 'Impossible d’envoyer ton score de défi. Réessaie.';
          _finishPending = true;
        });
      }
      return;
    }
    if (_offlineGame) {
      final correct = countCorrectAnswers(_questions, _answers);
      final duration =
          ((DateTime.now().millisecondsSinceEpoch - _sessionStartTime) / 1000)
              .round();
      final String gameName = switch (widget.mode) {
        'daily' => 'Quiz du jour',
        'chrono' => 'Chrono',
        _ => 'Lancement rapide',
      };
      await OfflineCoordinator.instance.enqueueQuiz(
        <String, dynamic>{
          'mode': widget.mode,
          if (widget.categoryId != null) 'category_id': widget.categoryId,
          'duration_seconds': duration,
          'answers': _answers
              .map((answer) => <String, dynamic>{
                    'question_id': answer['question_id'],
                    'selected_option_id': answer['selected_option_id'],
                    'response_time_seconds':
                        (_asInt(answer['response_time_seconds']) ?? 0)
                            .clamp(0, 30),
                  })
              .toList(),
        },
        label: gameName,
      );
      final result = <String, dynamic>{
        'mode': widget.mode,
        'category': <String, dynamic>{
          if (widget.categoryId != null) 'id': widget.categoryId,
          'name': gameName,
        },
        'correct_answers': correct,
        'total_questions': _questions.length,
        'total_score': correct * offlinePointsPerCorrectAnswer,
        'duration_seconds': duration,
        'answers': _answers,
        'offline': true,
      };
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('active_quiz_draft');
      activeQuizDraftNotifier.value = null;
      if (mounted) context.go('/result', extra: result);
      return;
    }
    try {
      final token = await _storage.read(key: 'auth_token');
      final dio = ApiConfig.createDio(authToken: token);
      final durationSeconds =
          ((DateTime.now().millisecondsSinceEpoch - _sessionStartTime) / 1000)
              .round();
      final response = await dio.post(
        '/sessions',
        data: {
          'category_id': widget.categoryId,
          'mode': widget.mode,
          'duration_seconds': durationSeconds,
          'answers': _answers,
        },
      );
      debugPrint('SESSION: ${response.data}');
      final sessionData = _decodeIfJsonString(response.data);
      if (sessionData is Map && sessionData['success'] == true) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.remove('active_quiz_draft');
        activeQuizDraftNotifier.value = null;
        await prefs.remove('home_cache');
        debugPrint('Cache Home invalidé');
        if (mounted) {
          context.go('/result', extra: sessionData['data']);
        }
      } else {
        throw StateError('Le serveur n’a pas enregistré la partie. Réessaie.');
      }
    } on DioException catch (e) {
      debugPrint('SUBMIT ERROR ${e.response?.statusCode}: ${e.response?.data}');
      if (!mounted) return;
      final dynamic body = e.response?.data;
      setState(() {
        _isSubmitting = false;
        _submitError = body is Map && body['message'] is String
            ? body['message'] as String
            : 'Impossible d’enregistrer la partie. Vérifie ta connexion et réessaie.';
        _finishPending = true;
      });
    } catch (e) {
      debugPrint('SUBMIT ERROR: $e');
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _submitError = e is StateError
            ? e.message
            : 'Impossible d’enregistrer la partie. Réessaie.';
        _finishPending = true;
      });
    }
  }

  Widget _buildStartScreen() {
    final bool isChrono = widget.mode == 'chrono';
    final bool isDaily = widget.mode == 'daily';
    final bool isLogos = _logoGame;
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final double padding = constraints.maxWidth < 360 ? 16 : 24;
            return Column(
              children: <Widget>[
                // Le retour reste en haut à gauche ; le contenu se centre
                // dans la place restante et défile sur les petits écrans.
                Padding(
                  padding: EdgeInsets.fromLTRB(padding, 16, padding, 0),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Semantics(
                      button: true,
                      label: 'Retour',
                      child: GestureDetector(
                        onTap: () => context.pop(),
                        child: Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: _cardBg,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: _neutral),
                          ),
                          child: const Icon(Icons.arrow_back_rounded,
                              color: _textGray),
                        ),
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, inner) => SingleChildScrollView(
                      padding: EdgeInsets.fromLTRB(padding, 16, padding, 24),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          minHeight: math.max(0.0, inner.maxHeight - 40),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: <Widget>[
                            Container(
                              width: 96,
                              height: 96,
                              decoration: const BoxDecoration(
                                color: Color(0xFFFFF3E8),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                isChrono
                                    ? Icons.timer_rounded
                                    : isDaily
                                        ? Icons.today_rounded
                                        : isLogos
                                            ? logoCategoryStyle.icon
                                            : Icons.play_arrow_rounded,
                                color: _orange,
                                size: 44,
                              ),
                            ),
                            const SizedBox(height: 24),
                            Text(
                              isChrono
                                  ? 'Mode Chrono'
                                  : isDaily
                                      ? 'Questions du jour'
                                      : isLogos
                                          ? 'Logos'
                                          : 'Quiz par catégorie',
                              textAlign: TextAlign.center,
                              style: GoogleFonts.nunito(
                                fontSize: 26,
                                fontWeight: FontWeight.w900,
                                color: _textDark,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              isDaily
                                  ? 'Une série commune à tous les joueurs, renouvelée chaque jour.'
                                  : isLogos
                                      ? 'Retrouve les entreprises ivoiriennes à partir de leur logo.'
                                      : 'Les questions seront téléchargées uniquement quand vous démarrez la partie.',
                              textAlign: TextAlign.center,
                              style: GoogleFonts.nunito(
                                fontSize: 15,
                                height: 1.5,
                                color: _textGray,
                              ),
                            ),
                            if (isLogos) ...[
                              const SizedBox(height: 16),
                              const LogoLegalNotice(),
                            ],
                            const SizedBox(height: 32),
                            SizedBox(
                              width: double.infinity,
                              height: 56,
                              child: ElevatedButton.icon(
                                onPressed: _startQuiz,
                                icon: const Icon(Icons.play_arrow_rounded,
                                    color: Colors.white),
                                label: Text(
                                  'Lancer la partie',
                                  style: GoogleFonts.nunito(
                                    color: Colors.white,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: _orange,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildLoadingSkeleton() {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: const <Widget>[
                _QuizSkeletonBox(
                    width: double.infinity, height: 40, radius: 12),
                SizedBox(height: 32),
                _QuizSkeletonBox(width: 120, height: 28, radius: 20),
                SizedBox(height: 16),
                _QuizSkeletonBox(
                    width: double.infinity, height: 170, radius: 20),
                SizedBox(height: 24),
                _QuizSkeletonBox(
                    width: double.infinity, height: 64, radius: 16),
                SizedBox(height: 12),
                _QuizSkeletonBox(
                    width: double.infinity, height: 64, radius: 16),
                SizedBox(height: 12),
                _QuizSkeletonBox(
                    width: double.infinity, height: 64, radius: 16),
                SizedBox(height: 12),
                _QuizSkeletonBox(
                    width: double.infinity, height: 64, radius: 16),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Le badge n'a de sens que pour une difficulté connue (1 à 3) ; sinon il
  /// affichait « Question » juste avant « Question 1 sur 10 ».
  bool _hasDifficultyBadge(Map<String, dynamic> question) {
    final int difficulty = _parseInt(question['difficulty']) ?? 1;
    return difficulty >= 1 && difficulty <= 3;
  }

  Widget _buildDifficultyBadge(int difficulty) {
    Color bgColor;
    Color textColor;
    String label;
    switch (difficulty) {
      case 1:
        bgColor = const Color(0xFFE8F5E9);
        textColor = _correct;
        label = 'Facile';
        break;
      case 2:
        bgColor = const Color(0xFFFFF3E8);
        textColor = _orange;
        label = 'Moyen';
        break;
      case 3:
        bgColor = const Color(0xFFFFEBEB);
        textColor = _incorrect;
        label = 'Difficile';
        break;
      default:
        bgColor = _cardBg;
        textColor = _textGray;
        label = 'Question';
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: const BorderRadius.all(Radius.circular(20)),
      ),
      child: Text(label,
          style: GoogleFonts.nunito(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: textColor,
          )),
    );
  }

  Widget _buildTopBar() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      child: Row(children: [
        GestureDetector(
          onTap: () => context.pop(),
          child: Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: _cardBg,
              borderRadius: const BorderRadius.all(Radius.circular(10)),
              border: Border.all(color: _neutral),
            ),
            child: const Icon(Icons.close_rounded, color: _textGray, size: 20),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: ClipRRect(
            borderRadius: const BorderRadius.all(Radius.circular(4)),
            child: LinearProgressIndicator(
              value: _questions.isEmpty
                  ? 0
                  : (_currentIndex + 1) / _questions.length,
              backgroundColor: _neutral,
              valueColor: const AlwaysStoppedAnimation(_orange),
              minHeight: 8,
            ),
          ),
        ),
        const SizedBox(width: 12),
        AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: _timeLeft <= 5 ? const Color(0xFFFFEBEB) : _cardBg,
            borderRadius: const BorderRadius.all(Radius.circular(20)),
            border: Border.all(color: _timeLeft <= 5 ? _incorrect : _neutral),
          ),
          child: Row(children: [
            Icon(Icons.timer_outlined,
                color: _timeLeft <= 5 ? _incorrect : _textGray, size: 16),
            const SizedBox(width: 4),
            Text('$_timeLeft s',
                style: GoogleFonts.nunito(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: _timeLeft <= 5 ? _incorrect : _textDark,
                )),
          ]),
        ),
        if (!_offlineGame) ...[
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.coinBackground,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(children: [
              const Icon(Icons.monetization_on_rounded,
                  color: AppColors.coin, size: 16),
              const SizedBox(width: 4),
              Text('$_coinsBalance',
                  style: GoogleFonts.nunito(
                    fontSize: 13,
                    fontWeight: FontWeight.w900,
                    color: _textDark,
                  )),
            ]),
          ),
        ],
      ]),
    );
  }

  Widget _buildHelpers() {
    if (!shouldDisplayQuizHelpers(offline: _offlineGame)) {
      return const SizedBox.shrink();
    }
    final hintAvailable = _activeSessionId != null && _hintHelper.available;
    final skipAvailable = _activeSessionId != null && _skipHelper.available;
    final hintEnabled = hintAvailable &&
        !_answered &&
        !_isCampaignAnswerSubmitting &&
        _timeLeft > 0 &&
        _hintHelper.canUse(
          coins: _coinsBalance,
          used: _hintUsed,
          busy: _helperRequestPending,
        );
    final skipEnabled = skipAvailable &&
        !_answered &&
        !_isCampaignAnswerSubmitting &&
        _timeLeft > 0 &&
        _skipHelper.canUse(
          coins: _coinsBalance,
          used: _skipUsed,
          busy: _helperRequestPending,
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(
          child: _buildHelperButton(
            icon: Icons.lightbulb_outline_rounded,
            label: _hintUsed
                ? 'Indice utilisé'
                : !hintAvailable
                    ? 'Indice indisponible'
                    : 'Indice',
            price: _hintUsed || !hintAvailable ? null : _hintHelper.price,
            onPressed: hintEnabled ? _buyHint : null,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _buildHelperButton(
            icon: Icons.skip_next_rounded,
            label: _skipUsed
                ? 'Question passée'
                : !skipAvailable
                    ? 'Passer indisponible'
                    : 'Passer',
            price: _skipUsed || !skipAvailable ? null : _skipHelper.price,
            onPressed: skipEnabled ? _skipQuestion : null,
          ),
        ),
      ]),
      if (_hintText != null && _hintText!.isNotEmpty) ...[
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFFFF3E8),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text('Indice : $_hintText',
              style: GoogleFonts.nunito(fontWeight: FontWeight.w700)),
        ),
      ],
      if (_helperError != null) ...[
        const SizedBox(height: 10),
        Text(_helperError!,
            style: GoogleFonts.nunito(
              color: _incorrect,
              fontWeight: FontWeight.w700,
            )),
      ],
    ]);
  }

  /// Bouton d'aide sur une seule ligne : icône, libellé court et prix en
  /// pièces. Sur un écran étroit, le contenu se réduit au lieu de passer
  /// à la ligne.
  Widget _buildHelperButton({
    required IconData icon,
    required String label,
    required int? price,
    required VoidCallback? onPressed,
  }) {
    final bool showPrice = price != null && price > 0;
    return Semantics(
      button: true,
      enabled: onPressed != null,
      label: showPrice ? '$label, $price pièces' : label,
      excludeSemantics: true,
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 46),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 18),
              const SizedBox(width: 6),
              Text(
                label,
                maxLines: 1,
                style: GoogleFonts.nunito(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (showPrice) ...[
                const SizedBox(width: 8),
                Opacity(
                  opacity: onPressed == null ? .5 : 1,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF3C4),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.monetization_on_rounded,
                            size: 14, color: Color(0xFF9A6700)),
                        const SizedBox(width: 3),
                        Text(
                          '$price',
                          style: GoogleFonts.nunito(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: const Color(0xFF9A6700),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildQuestionCounter() {
    return Text(
      'Question ${_currentIndex + 1} sur ${_questions.length}',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: GoogleFonts.nunito(
        fontSize: 13,
        fontWeight: FontWeight.w700,
        color: _textGray,
      ),
    );
  }

  Widget _buildQuestionCard() {
    final question = _questions[_currentIndex];
    final questionText =
        '${question['question_text'] ?? question['question'] ?? question['text'] ?? ''}';
    final imageUrl = questionImageUrl(question);
    final String? localImagePath = questionLocalImagePath(question);
    final ImageProvider? image = _questionImage(question);
    final bool expectsImage = isImageQuestion(question);

    // Pas de LayoutBuilder ici : l'écran mesure la carte (IntrinsicHeight)
    // pour savoir si tout tient sans défiler. 40 = marges latérales du quiz.
    final screenSize = MediaQuery.sizeOf(context);
    final isCompact = screenSize.height < 700 || screenSize.width - 40 < 360;
    final isLogo = _logoGame || hasLogoCategory(question);
    final mascotSize = isCompact ? 32.0 : 38.0;
    final cardPadding = isCompact ? 16.0 : 20.0;
    final questionFontSize = isCompact ? 16.0 : 18.0;
    final gap = isCompact ? 12.0 : 14.0;

    return ConstrainedBox(
      constraints: BoxConstraints(
        minHeight: isCompact ? 150 : 180,
      ),
      child: Container(
        width: double.infinity,
        padding: EdgeInsets.all(cardPadding),
        decoration: BoxDecoration(
          color: _cardBg,
          borderRadius: const BorderRadius.all(Radius.circular(20)),
          border: Border.all(color: _neutral),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 20,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                if (_hasDifficultyBadge(question)) ...[
                  _buildDifficultyBadge(
                    _parseInt(question['difficulty']) ?? 1,
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(child: _buildQuestionCounter()),
                const SizedBox(width: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.asset(
                    'assets/avecfodn.jpeg',
                    width: mascotSize,
                    height: mascotSize,
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stack) {
                      return Container(
                        width: mascotSize,
                        height: mascotSize,
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFF3E8),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          Icons.pets,
                          color: _orange,
                          size: mascotSize * 0.58,
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
            if (expectsImage) ...[
              SizedBox(height: gap),
              // L'image prend la place qui reste à l'écran : elle se
              // réduit pour que les réponses restent visibles.
              Flexible(
                child: ShrinkableHeight(
                  minHeight: QuestionImage.minHeight(isLogo: isLogo),
                  child: QuestionImage(
                    url: imageUrl,
                    localPath: localImagePath,
                    status: _imageStatus,
                    onRetry: _answered || image == null
                        ? null
                        : () => _loadCurrentImage(image),
                    isLogo: isLogo,
                    isCompact: isCompact,
                  ),
                ),
              ),
            ],
            SizedBox(height: gap),
            Text(
              questionText,
              softWrap: true,
              maxLines: null,
              overflow: TextOverflow.visible,
              style: GoogleFonts.nunito(
                fontSize: questionFontSize,
                fontWeight: FontWeight.w700,
                color: _textDark,
                height: 1.45,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildExplanationCard() {
    final question = _questions[_currentIndex];
    final options = _optionsOf(question);
    final correctOption = options.firstWhere(
      (option) => widget.mode == 'campaign'
          ? _parseInt(option['id']) == _campaignCorrectAnswerId
          : option['is_correct'] == true,
      orElse: () => <String, dynamic>{
        'option_text': '',
      },
    );
    final correctText = _optionText(correctOption);
    final explanation = '${question['explanation'] ?? ''}';
    final statusColor = _isCorrectAnswer ? _correct : _incorrect;
    final backgroundColor =
        _isCorrectAnswer ? const Color(0xFFE8F5E9) : const Color(0xFFFFF7ED);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: const BorderRadius.all(Radius.circular(18)),
        border: Border.all(color: statusColor.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                _isCorrectAnswer
                    ? Icons.check_circle_outline
                    : Icons.cancel_outlined,
                color: statusColor,
                size: 20,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  _isCorrectAnswer
                      ? 'Bonne réponse ! +points'
                      : 'Mauvaise réponse',
                  softWrap: true,
                  style: GoogleFonts.nunito(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: statusColor,
                    height: 1.35,
                  ),
                ),
              ),
            ],
          ),
          if (!_isCorrectAnswer && correctText.isNotEmpty) ...[
            const SizedBox(height: 10),
            RichText(
              text: TextSpan(
                style: GoogleFonts.nunito(
                  fontSize: 14,
                  color: _textDark,
                  height: 1.4,
                ),
                children: [
                  const TextSpan(text: 'Bonne réponse : '),
                  TextSpan(
                    text: correctText,
                    style: GoogleFonts.nunito(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: _textDark,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (explanation.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text(
              'Explication',
              style: GoogleFonts.nunito(
                fontSize: 14,
                fontWeight: FontWeight.w900,
                color: _textDark,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              explanation,
              softWrap: true,
              maxLines: null,
              overflow: TextOverflow.visible,
              style: GoogleFonts.nunito(
                fontSize: 14,
                color: _textDark,
                height: 1.55,
              ),
            ),
          ],
        ],
      ),
    ).animate().fadeIn(duration: 300.ms).slideY(begin: 0.12);
  }

  Widget _buildOptions() {
    final question = _questions[_currentIndex];
    final options = _optionsOf(question);
    final letters = ['A', 'B', 'C', 'D'];
    return Column(
      children: List.generate(options.length, (i) {
        final option = options[i];
        final optionId = _parseInt(option['id']) ?? i + 1;
        final isSelected = _selectedOptionId == optionId;
        final isCorrectOption = widget.mode == 'campaign'
            ? _answered && _parseInt(option['id']) == _campaignCorrectAnswerId
            : option['is_correct'] == true;
        final isWrongSelected = isSelected && !isCorrectOption;
        final isRightOption = isCorrectOption && _answered;
        final isNotSelected = _answered && !isSelected && !isRightOption;

        Color bgColor;
        Color borderColor;
        Color circleColor;
        Color letterColor;
        Widget? trailingIcon;

        if (_answered) {
          if (isRightOption) {
            bgColor = const Color(0xFFE8F5E9);
            borderColor = const Color(0xFF22C55E);
            circleColor = const Color(0xFF22C55E);
            letterColor = Colors.white;
            trailingIcon = const Icon(
              Icons.check_circle_rounded,
              color: Color(0xFF22C55E),
              size: 22,
            );
          } else if (isWrongSelected) {
            bgColor = const Color(0xFFFFEBEB);
            borderColor = const Color(0xFFEF4444);
            circleColor = const Color(0xFFEF4444);
            letterColor = Colors.white;
            trailingIcon = const Icon(
              Icons.cancel_rounded,
              color: Color(0xFFEF4444),
              size: 22,
            );
          } else {
            bgColor = Colors.white;
            borderColor = _neutral;
            circleColor = _cardBg;
            letterColor = _textGray;
            trailingIcon = null;
          }
        } else {
          bgColor = isSelected ? const Color(0xFFFFF3E8) : Colors.white;
          borderColor = isSelected ? _orange : _neutral;
          circleColor = isSelected ? _orange : _cardBg;
          letterColor = isSelected ? Colors.white : _textGray;
          // En attente du verdict du serveur : la réponse touchée tourne.
          trailingIcon = isSelected && _isCampaignAnswerSubmitting
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: _orange,
                    semanticsLabel: 'Vérification de la réponse',
                  ),
                )
              : isSelected
                  ? const Icon(
                      Icons.radio_button_checked,
                      color: _orange,
                      size: 20,
                    )
                  : null;
        }

        return Padding(
          padding: EdgeInsets.only(
            bottom: i == options.length - 1 ? 0 : 10,
          ),
          child: GestureDetector(
            onTap: _answered ||
                    _isCampaignAnswerSubmitting ||
                    _helperRequestPending ||
                    _timeLeft <= 0 ||
                    _imageStatus == QuestionImageStatus.loading
                ? null
                : () => _onOptionSelected(optionId),
            child: AnimatedOpacity(
              duration: const Duration(milliseconds: 300),
              opacity: isNotSelected ? 0.4 : 1.0,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                width: double.infinity,
                constraints: const BoxConstraints(minHeight: 54),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: bgColor,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: borderColor,
                    width: (_answered && isRightOption) ||
                            (_answered && isWrongSelected) ||
                            (!_answered && isSelected)
                        ? 2
                        : 1,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.03),
                      blurRadius: 12,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: circleColor,
                        border: Border.all(color: borderColor),
                      ),
                      child: Center(
                        child: Text(
                          i < letters.length ? letters[i] : '?',
                          style: GoogleFonts.nunito(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: letterColor,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(
                        _optionText(option),
                        softWrap: true,
                        maxLines: null,
                        overflow: TextOverflow.visible,
                        style: GoogleFonts.nunito(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: _textDark,
                          height: 1.35,
                        ),
                      ),
                    ),
                    if (trailingIcon != null) ...[
                      const SizedBox(width: 10),
                      trailingIcon,
                    ],
                  ],
                ),
              ),
            ),
          ),
        );
      }),
    );
  }

  Widget _buildQuizBody() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth > 560;
        final horizontalPadding = isWide ? 32.0 : 20.0;
        final maxContentWidth = isWide ? 560.0 : double.infinity;

        const double topPadding = 8;
        const double bottomPadding = 16;

        // Question, aides et réponses tiennent sur un écran : la colonne prend
        // au moins toute la hauteur et l'image de la question se réduit pour
        // laisser la place aux réponses. On ne défile que si, même réduite,
        // tout ne tient pas (petit écran, longue explication après réponse).
        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            horizontalPadding,
            topPadding,
            horizontalPadding,
            bottomPadding,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: maxContentWidth,
                minHeight: math.max(
                  0,
                  constraints.maxHeight - topPadding - bottomPadding,
                ),
              ),
              child: IntrinsicHeight(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Flexible(child: _buildQuestionCard()),
                    const SizedBox(height: 14),
                    if (_submitError != null) ...[
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFEBEB),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(_submitError!,
                                style: GoogleFonts.nunito(
                                    color: _incorrect,
                                    fontWeight: FontWeight.w700)),
                            TextButton(
                              onPressed: _isSubmitting
                                  ? null
                                  : _finishPending
                                      ? _submitSession
                                      : () => _submitCampaignAnswer(
                                            _selectedOptionId,
                                          ),
                              child: Text(_finishPending
                                  ? 'Réessayer la fin de partie'
                                  : 'Réessayer l’envoi'),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                    _buildHelpers(),
                    if (!_offlineGame) const SizedBox(height: 12),
                    _buildOptions(),
                    if (_answered) ...[
                      const SizedBox(height: 16),
                      _buildExplanationCard(),
                    ],
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_hasStarted) {
      return _buildStartScreen();
    }
    if (_isLoading) {
      return _buildLoadingSkeleton();
    }
    if (_isSubmitting) {
      return Scaffold(
        backgroundColor: Colors.white,
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const CircularProgressIndicator(color: _orange),
                  const SizedBox(height: 16),
                  Text('Calcul de votre score...',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.nunito(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: _textGray)),
                ],
              ),
            ),
          ),
        ),
      );
    }
    if (_questions.isEmpty) {
      return Scaffold(
        backgroundColor: Colors.white,
        body: Center(
            child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                        _offlineGame || !OfflineCoordinator.instance.hasNetwork
                            ? Icons.cloud_off_rounded
                            : Icons.quiz_outlined,
                        size: 64,
                        color: _neutral),
                    const SizedBox(height: 16),
                    Text(_questionLoadError ?? 'Aucune question disponible',
                        textAlign: TextAlign.center,
                        style:
                            GoogleFonts.nunito(fontSize: 16, color: _textGray)),
                    const SizedBox(height: 24),
                    ElevatedButton(
                      onPressed: widget.challengeCode == null
                          ? () => context.canPop()
                              ? context.pop()
                              : context.go('/home')
                          : () {
                              setState(() {
                                _isLoading = true;
                                _questionLoadError = null;
                              });
                              _loadQuestions();
                            },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _orange,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14)),
                      ),
                      child: Text(
                          widget.challengeCode == null ? 'Retour' : 'Réessayer',
                          style: GoogleFonts.nunito(
                              color: Colors.white,
                              fontWeight: FontWeight.w700)),
                    ),
                  ],
                ))),
      );
    }
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Column(children: [
          _buildTopBar(),
          Expanded(child: _buildQuizBody()),
        ]),
      ),
    );
  }
}

class _QuizSkeletonBox extends StatefulWidget {
  const _QuizSkeletonBox({
    required this.width,
    required this.height,
    this.radius = 8,
  });

  final double width;
  final double height;
  final double radius;

  @override
  State<_QuizSkeletonBox> createState() => _QuizSkeletonBoxState();
}

class _QuizSkeletonBoxState extends State<_QuizSkeletonBox>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _animation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(milliseconds: 1200),
      vsync: this,
    )..repeat(reverse: true);
    _animation = Tween<double>(begin: 0.4, end: 0.9).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _animation,
      builder: (BuildContext context, Widget? child) {
        return Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            color: _neutral.withValues(alpha: _animation.value),
            borderRadius: BorderRadius.circular(widget.radius),
          ),
        );
      },
    );
  }
}
