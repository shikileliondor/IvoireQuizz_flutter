import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../core/celebrations/celebrations.dart';
import '../../../core/config/api_config.dart';
import '../../../core/theme/app_theme.dart';
import '../../auth/screens/save_account_screen.dart';
import '../models/result_rewards.dart';
import '../models/result_score.dart';
import '../widgets/result_celebration.dart';

const _orange = Color(0xFFF77F00);
const _gold = Color(0xFFFFD700);
const _textDark = Color(0xFF1A1A2E);
const _textGray = Color(0xFF6B7280);
const _cardBg = Color(0xFFF8F9FA);
const _neutral = Color(0xFFE5E7EB);
const _correct = Color(0xFF22C55E);
const _incorrect = Color(0xFFEF4444);

class ResultScreen extends StatelessWidget {
  final Map<String, dynamic> resultData;

  const ResultScreen({
    super.key,
    required this.resultData,
  });

  @override
  Widget build(BuildContext context) => GuestSaveReminderTrigger(
        campaignWon: resultData['campaign_passed'] == true,
        child: ResultCelebrationsTrigger(
          resultData: resultData,
          child: Builder(builder: _buildPage),
        ),
      );

  Widget _buildPage(BuildContext context) {
    final ResultScore score = ResultScore.fromResultData(resultData);
    final int correctAnswers = score.correctAnswers;
    final int totalQuestions = score.totalQuestions;
    final int totalScore = score.totalScore;
    final int bonusScore = score.bonusScore;
    final int baseScore = score.baseScore;
    final ResultRewards rewards = ResultRewards.fromResultData(resultData);
    final String categoryName = resultData['category']?['name'] ?? 'Quiz mixte';
    final List answers = resultData['answers'] ?? [];
    final dynamic campaignPassed = resultData['campaign_passed'];
    final ResultOutcome outcome = campaignPassed is bool
        ? ResultOutcome.forCampaign(
            passed: campaignPassed,
            correct: correctAnswers,
            total: totalQuestions,
          )
        : ResultOutcome.fromScore(correctAnswers, totalQuestions);
    final bool showConfetti =
        outcome.celebrates && !MediaQuery.of(context).disableAnimations;

    return Scaffold(
      backgroundColor: Colors.white,
      body: Stack(
        children: [
          SafeArea(
            child: SingleChildScrollView(
              child: Column(
                children: [
                  if (resultData['challenge_code'] != null)
                    _ChallengeStatus(
                      code: resultData['challenge_code'].toString(),
                      initialStatus: resultData['challenge_status']?.toString(),
                      initialChallengerScore:
                          parseScoreValue(resultData['challenger_score']),
                      initialOpponentScore:
                          parseScoreValue(resultData['opponent_score']),
                    ),
                  ResultCelebrationHeader(
                    correctAnswers: correctAnswers,
                    totalQuestions: totalQuestions,
                    categoryName: categoryName,
                    outcome: campaignPassed is bool ? outcome : null,
                  ),
                  if (resultData['offline'] == true)
                    _OfflineNotice(message: offlineResultNotice(resultData)),
                  _buildScoreCard(
                      correctAnswers, totalScore, bonusScore, baseScore),
                  if (!rewards.isEmpty) _buildRewardsCard(rewards),
                  _buildAnswersList(answers),
                  _buildButtons(context, resultData),
                  const SizedBox(height: 24),
                ],
              ),
            ),
          ),
          if (showConfetti)
            Positioned.fill(
              child: ConfettiBurst(
                pieces: outcome == ResultOutcome.perfect ? 140 : 90,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildRewardsCard(ResultRewards rewards) {
    final List<({IconData icon, String label, int value, Color color})> items =
        [
      if (rewards.coins != 0)
        (
          icon: Icons.monetization_on_rounded,
          label: 'Pièces',
          value: rewards.coins,
          color: AppColors.coin,
        ),
      if (rewards.xp != 0)
        (
          icon: Icons.bolt_rounded,
          label: 'XP',
          value: rewards.xp,
          color: _orange,
        ),
    ];

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(20, 16, 20, 0),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.neutral),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Récompenses gagnées',
            style: GoogleFonts.nunito(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: _textDark,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: items
                .map(
                  (item) => Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: item.label == 'Pièces'
                          ? AppColors.coinBackground
                          : Colors.white,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(item.icon, color: item.color, size: 21),
                        const SizedBox(width: 6),
                        Text(
                          '+${item.value} ${item.label}',
                          style: GoogleFonts.nunito(
                            fontWeight: FontWeight.w800,
                            color: _textDark,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
                .toList(),
          ),
        ],
      ),
    ).animate().fadeIn(duration: 400.ms, delay: 750.ms).slideY(begin: 0.15);
  }

  Widget _buildScoreCard(
    int correctAnswers,
    int totalScore,
    int bonusScore,
    int baseScore,
  ) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: _textDark,
          borderRadius: const BorderRadius.all(Radius.circular(20)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Points gagnés cette session',
              style: GoogleFonts.nunito(
                fontSize: 13,
                fontWeight: FontWeight.w400,
                color: Colors.white54,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '$totalScore',
                  style: GoogleFonts.nunito(
                    fontSize: 48,
                    fontWeight: FontWeight.w800,
                    color: _gold,
                    height: 1,
                  ),
                ).animate().fadeIn(duration: 400.ms, delay: 600.ms).custom(
                      delay: 600.ms,
                      duration: 1200.ms,
                      curve: Curves.easeOutCubic,
                      builder: (context, value, child) => Text(
                        '${(totalScore * value).round()}',
                        style: GoogleFonts.nunito(
                          fontSize: 48,
                          fontWeight: FontWeight.w800,
                          color: _gold,
                          height: 1,
                        ),
                      ),
                    ),
                const SizedBox(width: 6),
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(
                    'pts',
                    style: GoogleFonts.nunito(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: _gold,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            const Divider(color: Colors.white12),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Score de base',
                      style: GoogleFonts.nunito(
                        fontSize: 12,
                        fontWeight: FontWeight.w400,
                        color: Colors.white54,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$baseScore pts',
                      style: GoogleFonts.nunito(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      'Bonus rapidité',
                      style: GoogleFonts.nunito(
                        fontSize: 12,
                        fontWeight: FontWeight.w400,
                        color: Colors.white54,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '+$bonusScore pts',
                      style: GoogleFonts.nunito(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: _gold,
                      ),
                    ),
                  ],
                ),
              ],
            )
                .animate()
                .fadeIn(duration: 400.ms, delay: 700.ms)
                .slideY(begin: 0.2, delay: 700.ms),
          ],
        ),
      ),
    );
  }

  Widget _buildAnswersList(List answers) {
    if (answers.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Détail des réponses',
            style: GoogleFonts.nunito(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: _textDark,
            ),
          ),
          const SizedBox(height: 12),
          ...List.generate(answers.length, (i) {
            final answer = answers[i] as Map<String, dynamic>;
            final isCorrect = answer['is_correct'] == true;
            final questionText = answer['question']?['question_text'] ?? '';
            final explanation = answer['question']?['explanation'] ?? '';
            final selectedText =
                answer['selected_option']?['option_text'] ?? 'Pas de réponse';
            final correctText = answer['correct_option']?['option_text'] ?? '';
            final pointsEarned = answer['points_earned'] ?? 0;

            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: isCorrect
                    ? const Color(0xFFE8F5E9)
                    : const Color(0xFFFFEBEB),
                borderRadius: const BorderRadius.all(Radius.circular(14)),
                border: Border.all(
                  color: isCorrect ? _correct : _incorrect,
                  width: 1,
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isCorrect ? _correct : _incorrect,
                    ),
                    child: Icon(
                      isCorrect ? Icons.check_rounded : Icons.close_rounded,
                      color: Colors.white,
                      size: 16,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Q${i + 1}. $questionText',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.nunito(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: _textDark,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Text(
                              'Ta réponse : ',
                              style: GoogleFonts.nunito(
                                fontSize: 12,
                                fontWeight: FontWeight.w400,
                                color: _textGray,
                              ),
                            ),
                            Expanded(
                              child: Text(
                                selectedText,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.nunito(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: isCorrect ? _correct : _incorrect,
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (!isCorrect) ...[
                          const SizedBox(height: 2),
                          Row(
                            children: [
                              Text(
                                'Bonne réponse : ',
                                style: GoogleFonts.nunito(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w400,
                                  color: _textGray,
                                ),
                              ),
                              Expanded(
                                child: Text(
                                  correctText,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: GoogleFonts.nunito(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: _correct,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                        const SizedBox(height: 4),
                        Text(
                          explanation,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.nunito(
                            fontSize: 11,
                            fontWeight: FontWeight.w400,
                            color: _textGray,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${isCorrect ? '+' : ''}$pointsEarned pts',
                          style: GoogleFonts.nunito(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: isCorrect ? _correct : _incorrect,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            )
                .animate()
                .fadeIn(
                  duration: 300.ms,
                  delay: Duration(milliseconds: 100 * i),
                )
                .slideX(
                  begin: 0.1,
                  delay: Duration(milliseconds: 100 * i),
                );
          }),
        ],
      ),
    );
  }

  Widget _buildButtons(BuildContext context, Map<String, dynamic> resultData) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
      child: Column(
        children: [
          SizedBox(
            width: double.infinity,
            height: 56,
            child: ElevatedButton(
              onPressed: () {
                final categoryId = resultData['category']?['id'];
                final mode = resultData['mode'] ?? 'category';
                if (mode == 'campaign') {
                  context.go('/campaign');
                  return;
                }
                context.go('/quiz/$categoryId/$mode');
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: _orange,
                shape: RoundedRectangleBorder(
                  borderRadius: const BorderRadius.all(Radius.circular(16)),
                ),
                elevation: 0,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(
                    Icons.replay_rounded,
                    color: Colors.white,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Rejouer',
                    style: GoogleFonts.nunito(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            height: 56,
            child: OutlinedButton(
              onPressed: () => context.go('/home'),
              style: OutlinedButton.styleFrom(
                backgroundColor: _cardBg,
                side: const BorderSide(color: _neutral, width: 1.5),
                shape: RoundedRectangleBorder(
                  borderRadius: const BorderRadius.all(Radius.circular(16)),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(
                    Icons.home_outlined,
                    color: _textDark,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Retour à l\'accueil',
                    style: GoogleFonts.nunito(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: _textDark,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ChallengeStatus extends StatefulWidget {
  const _ChallengeStatus(
      {required this.code,
      this.initialStatus,
      this.initialChallengerScore,
      this.initialOpponentScore});
  final String code;
  final String? initialStatus;
  final int? initialChallengerScore;
  final int? initialOpponentScore;

  @override
  State<_ChallengeStatus> createState() => _ChallengeStatusState();
}

class _ChallengeStatusState extends State<_ChallengeStatus> {
  static const _storage = FlutterSecureStorage();
  Timer? _timer;
  String? _status;
  int? _challengerScore;
  int? _opponentScore;

  @override
  void initState() {
    super.initState();
    _status = widget.initialStatus;
    _challengerScore = widget.initialChallengerScore;
    _opponentScore = widget.initialOpponentScore;
    _refresh();
    _timer = Timer.periodic(const Duration(seconds: 5), (_) => _refresh());
  }

  Future<void> _refresh() async {
    try {
      final token = await _storage.read(key: 'auth_token');
      final response = await ApiConfig.createDio(authToken: token)
          .get('/challenges/${widget.code}');
      final payload = response.data is Map ? response.data['data'] : null;
      if (!mounted || payload is! Map) return;
      setState(() {
        _status = payload['status']?.toString();
        _challengerScore = parseScoreValue(payload['challenger_score']);
        _opponentScore = parseScoreValue(payload['opponent_score']);
      });
      if (_status == 'completed') _timer?.cancel();
    } catch (_) {}
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final completed = _status == 'completed';
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(20, 16, 20, 0),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
          color: const Color(0xFFEAF2FF),
          borderRadius: BorderRadius.circular(12)),
      child: Text(completed
          ? 'Défi ${widget.code} terminé · scores : ${_challengerScore ?? 0} — ${_opponentScore ?? 0}'
          : 'Score envoyé · ${_challengerScore ?? '—'} — ${_opponentScore ?? '—'} · en attente de votre ami.'),
    );
  }
}

/// Partie jouée sans réseau : le serveur confirmera pièces et XP à l'envoi.
/// Mention d'une partie jouée hors ligne : rien n'est définitif tant que le
/// serveur n'a pas reçu la partie.
String offlineResultNotice(Map<String, dynamic> resultData) {
  const String confirm = 'Récompenses confirmées à la prochaine connexion.';
  final dynamic passed = resultData['campaign_passed'];
  if (passed is! bool) return 'Partie jouée hors ligne. $confirm';
  final num? threshold = parseScoreValue(resultData['passing_score']);
  final String need = threshold == null ? '' : ' (il fallait $threshold %)';
  if (passed) {
    return 'Étape réussie hors ligne$need : la suivante est débloquée sur ce '
        'téléphone. $confirm';
  }
  final int? lives = parseScoreValue(resultData['lives_left']);
  final String left = lives == null
      ? 'Une vie en moins.'
      : lives <= 0
          ? 'Plus de vie pour le moment.'
          : 'Une vie en moins : il t’en reste $lives.';
  return 'Étape perdue$need. $left Résultat confirmé à la prochaine connexion.';
}

class _OfflineNotice extends StatelessWidget {
  const _OfflineNotice({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(20, 16, 20, 0),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF3E8),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFFFD8B0)),
      ),
      child: Row(
        children: [
          const Icon(Icons.cloud_upload_outlined, color: _orange, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              message,
              style: GoogleFonts.nunito(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: _textDark,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
