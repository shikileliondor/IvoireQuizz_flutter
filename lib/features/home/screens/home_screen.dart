import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/celebrations/celebrations.dart';
import '../../../core/config/api_config.dart';
import '../../../core/config/app_features.dart';
import '../../../core/format/compact_count.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/user/player_name.dart';
import '../../account/guest_account.dart';
import '../../auth/welcome_gift.dart';
import '../../league/data/league_api.dart' show leagueVersion;
import '../../league/widgets/league_widgets.dart';
import '../../offline/offline_coordinator.dart';
import '../../quiz/screens/quiz_screen.dart' show activeQuizDraftNotifier;
import '../../quiz/utils/logo_mode.dart';
import '../utils/category_style.dart';
import '../utils/dashboard_counters.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  static const int _homeCategoriesLimit = 3;
  String _selectedMode = 'category';
  List<Map<String, dynamic>> _categories = <Map<String, dynamic>>[];
  Map<String, dynamic>? _lastSession;
  Map<String, dynamic>? _activeDraft;
  Map<String, dynamic>? _user;
  int _totalStars = 0;
  bool _isLoading = true;
  bool _loadingCategories = true;
  bool _loadingSession = true;
  Future<void>? _loadDataFuture;
  ({int coins, Map<String, dynamic> user})? _welcomeGift;

  @override
  void initState() {
    super.initState();
    savedPseudoNotifier.addListener(_onPseudoSaved);
    OfflineCoordinator.instance.serverDataVersion
        .addListener(_onServerDataChanged);
    // Compte invité sauvegardé : le solde contient le cadeau, on recharge.
    GuestAccount.isGuest.addListener(_onServerDataChanged);
    // Partie de Ligue finie : aides payées, album complet, le solde a bougé.
    leagueVersion.addListener(_onServerDataChanged);
    AppFeatures.campaignEnabled.addListener(_onFeaturesChanged);
    AppFeatures.leagueEnabled.addListener(_onFeaturesChanged);
    _welcomeGift = WelcomeGift.take();
    final welcomeGift = _welcomeGift;
    if (welcomeGift != null) {
      // Compte tout juste créé : le solde de la réponse d'inscription contient
      // déjà le cadeau, on l'affiche sans attendre `/auth/me`.
      _user = welcomeGift.user;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) showWelcomeGiftDialog(context, welcomeGift.coins);
      });
    }
    _loadData();
  }

  @override
  void dispose() {
    savedPseudoNotifier.removeListener(_onPseudoSaved);
    OfflineCoordinator.instance.serverDataVersion
        .removeListener(_onServerDataChanged);
    GuestAccount.isGuest.removeListener(_onServerDataChanged);
    leagueVersion.removeListener(_onServerDataChanged);
    AppFeatures.campaignEnabled.removeListener(_onFeaturesChanged);
    AppFeatures.leagueEnabled.removeListener(_onFeaturesChanged);
    _loadDataFuture = null;
    super.dispose();
  }

  /// Des parties jouées hors ligne viennent d'être enregistrées par le
  /// serveur : solde, XP et progression ont changé. Si un chargement est en
  /// cours, il a pu partir avant l'envoi : on recharge après lui.
  void _onServerDataChanged() {
    if (!mounted) return;
    final Future<void>? running = _loadDataFuture;
    if (running == null) {
      _loadData();
      return;
    }
    running.whenComplete(() {
      if (mounted) _loadData();
    });
  }

  /// L'accueil reste en mémoire : on reprend le pseudo modifié dans le profil.
  void _onPseudoSaved() {
    final String? pseudo = savedPseudoNotifier.value;
    if (pseudo == null || !mounted) return;
    setState(() => _user = <String, dynamic>{...?_user, 'pseudo': pseudo});
    _saveHomeCache();
  }

  Future<void> _loadData() {
    final Future<void>? runningLoad = _loadDataFuture;
    if (runningLoad != null) {
      return runningLoad;
    }

    final Future<void> load = _loadDataInternal();
    _loadDataFuture = load;
    return load;
  }

  Future<void> _loadDataInternal() async {
    // ÉTAPE 1 : Afficher le cache immédiatement
    await _loadFromCache();

    // ÉTAPE 2 : Charger les données essentielles depuis l'API.
    await _loadFromApi();

    if (!mounted) return;
    _loadDataFuture = null;
  }

  Future<void> _loadFromCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;

      final cached = prefs.getString('home_cache');
      final draft = prefs.getString('active_quiz_draft');
      if (draft != null) {
        final decodedDraft = jsonDecode(draft);
        if (decodedDraft is Map) {
          _activeDraft = Map<String, dynamic>.from(decodedDraft);
          activeQuizDraftNotifier.value = _activeDraft;
        }
      } else {
        _activeDraft = null;
        activeQuizDraftNotifier.value = null;
      }
      if (cached != null) {
        final data = jsonDecode(cached) as Map<String, dynamic>;
        setState(() {
          _categories = <Map<String, dynamic>>[];
          _lastSession = null;
          _user = null;
          _totalStars = (data['total_stars'] as num?)?.toInt() ?? 0;

          final rawCategories = data['categories'];
          if (rawCategories is List) {
            _categories = withLogosFirst(rawCategories
                .whereType<Map>()
                .map((e) => Map<String, dynamic>.from(e))
                .toList());
          }

          final rawSession = data['last_session'];
          if (rawSession != null && rawSession is Map) {
            _lastSession = Map<String, dynamic>.from(rawSession);
          }

          final rawUser = data['user'];
          if (_welcomeGift != null) {
            // Pas de cache pour un compte neuf : garder le solde de bienvenue.
            _user = _welcomeGift!.user;
          } else if (rawUser != null && rawUser is Map) {
            _user = Map<String, dynamic>.from(rawUser);
          }

          _loadingCategories = false;
          _loadingSession = false;
          _isLoading = _user == null;
        });
      }
    } catch (e) {
      debugPrint('CACHE ERROR: $e');
    }
  }

  Future<void> _loadFromApi() async {
    try {
      final token = await const FlutterSecureStorage().read(key: 'auth_token');
      if (!mounted) return;

      if (token == null) {
        context.go('/auth');
        return;
      }

      final dio = ApiConfig.createDio(authToken: token);

      setState(() {
        _loadingCategories = _categories.isEmpty;
        _loadingSession = _lastSession == null;
        _isLoading = _user == null && _categories.isEmpty;
      });

      // Données essentielles pour rendre la Home : utilisateur + catégories.
      // Elles partent en parallèle et ne sont plus bloquées par l'historique.
      final results =
          await Future.wait<Response<dynamic>>(<Future<Response<dynamic>>>[
        dio.get<dynamic>('/auth/me'),
        dio.get<dynamic>('/categories'),
      ]);
      // L'admin a pu masquer ou réafficher la Campagne.
      unawaited(AppFeatures.refresh(dio: dio));

      final userData = results[0].data['data'];
      final categoriesData = results[1].data['data'];

      if (!mounted) return;

      setState(() {
        final rawCategories = categoriesData;
        if (rawCategories is List) {
          _categories = withLogosFirst(rawCategories
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList());
        }

        final rawUser = userData is Map && userData['user'] is Map
            ? userData['user']
            : userData;
        if (rawUser != null && rawUser is Map) {
          _user = Map<String, dynamic>.from(rawUser);
          unawaited(GuestAccount.updateFromUser(rawUser));
          // Le serveur a pris le relais : le solde de bienvenue n'a plus
          // à masquer le cache aux rechargements suivants.
          _welcomeGift = null;
        }

        _loadingCategories = false;
        _isLoading = false;
      });

      await _saveHomeCache();
      unawaited(_celebrateLevelUp());
      await Future.wait<void>(<Future<void>>[
        _loadCampaignStars(dio),
        _loadLastSession(dio),
      ]);
    } on DioException catch (e) {
      debugPrint('API ERROR: $e');
      if (e.response?.statusCode == 401) {
        await const FlutterSecureStorage().delete(key: 'auth_token');
        if (!mounted) return;
        context.go('/auth');
        return;
      }
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _loadingCategories = false;
        _loadingSession = false;
      });
    } catch (e) {
      debugPrint('ERROR: $e');
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _loadingCategories = false;
        _loadingSession = false;
      });
    }
  }

  Future<void> _loadLastSession(Dio dio) async {
    try {
      final response = await dio.get<dynamic>('/sessions');
      final sessionsData = response.data['data'];
      final rawSession = sessionsData is List && sessionsData.isNotEmpty
          ? sessionsData.first
          : null;

      if (!mounted) return;

      setState(() {
        if (rawSession != null && rawSession is Map) {
          _lastSession = Map<String, dynamic>.from(rawSession);
        } else {
          _lastSession = null;
        }
        _loadingSession = false;
      });

      await _saveHomeCache();
    } catch (e) {
      debugPrint('SESSION API ERROR: $e');
      if (!mounted) return;
      setState(() => _loadingSession = false);
    }
  }

  Future<void> _loadCampaignStars(Dio dio) async {
    try {
      final response = await dio.get<dynamic>('/v1/game/map');
      final stars = totalCampaignStars(response.data);
      if (!mounted) return;

      setState(() => _totalStars = stars);
      await _saveHomeCache();
    } catch (e) {
      // Le cache reste affiché si la progression campagne est indisponible.
      debugPrint('CAMPAIGN STARS API ERROR: $e');
    }
  }

  Future<void> _celebrateLevelUp() async {
    final Celebration? item = await levelUpCelebration(
      userId: _user?['id'],
      level: _user?['level'],
    );
    if (item != null && mounted) {
      await Celebrations.show(context, <Celebration>[item]);
    }
  }

  Future<void> _saveHomeCache() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      'home_cache',
      jsonEncode({
        'user': _user,
        'categories': _categories,
        'last_session': _lastSession,
        'total_stars': _totalStars,
      }),
    );
  }

  String _getInitials(String name) {
    final List<String> parts = name.trim().split(RegExp(r'\s+'));
    if (parts.length >= 2) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return parts[0].substring(0, parts[0].length >= 2 ? 2 : 1).toUpperCase();
  }

  String _getTimeAgo(String completedAt) {
    final DateTime date = DateTime.parse(completedAt);
    final Duration diff = DateTime.now().difference(date);
    if (diff.inMinutes < 60) {
      return 'Il y a ${diff.inMinutes} min';
    }
    if (diff.inHours < 24) {
      return 'Il y a ${diff.inHours}h';
    }
    return 'Il y a ${diff.inDays}j';
  }

  Widget _buildSkeleton() {
    return const Padding(
      padding: EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(height: 16),

          // Header skeleton
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              Row(
                children: <Widget>[
                  _SkeletonBox(width: 46, height: 46, radius: 23),
                  SizedBox(width: 12),
                  _SkeletonBox(width: 120, height: 18),
                ],
              ),
              _SkeletonBox(width: 90, height: 36, radius: 20),
            ],
          ),

          SizedBox(height: 24),

          // Mode picker skeleton
          Row(
            children: <Widget>[
              Expanded(
                child: _SkeletonBox(
                  width: double.infinity,
                  height: 80,
                  radius: 16,
                ),
              ),
              SizedBox(width: 12),
              Expanded(
                child: _SkeletonBox(
                  width: double.infinity,
                  height: 80,
                  radius: 16,
                ),
              ),
            ],
          ),

          SizedBox(height: 24),

          // Title skeleton
          _SkeletonBox(width: 160, height: 20),
          SizedBox(height: 12),

          // Category cards skeleton
          _SkeletonBox(width: double.infinity, height: 72, radius: 16),
          SizedBox(height: 12),
          _SkeletonBox(width: double.infinity, height: 72, radius: 16),
          SizedBox(height: 12),
          _SkeletonBox(width: double.infinity, height: 72, radius: 16),

          SizedBox(height: 24),

          // Last session skeleton
          _SkeletonBox(width: double.infinity, height: 100, radius: 16),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Scaffold(
        backgroundColor: Colors.white,
        body: SafeArea(
          child: _buildSkeleton(),
        ),
      );
    }

    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: RefreshIndicator(
          color: const Color(0xFFF77F00),
          onRefresh: _loadData,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const SizedBox(height: 16),
                _buildHeader(),
                const SizedBox(height: 18),
                // Ligue : visible seulement si l'admin l'a activée.
                if (AppFeatures.leagueEnabled.value) ...<Widget>[
                  const LeagueHomeCard(),
                  const SizedBox(height: 12),
                ],
                // Masquée depuis l'admin Laravel.
                if (AppFeatures.campaignEnabled.value) ...<Widget>[
                  _buildCampaignAccess(),
                  const SizedBox(height: 20),
                ],
                _buildModePicker(),
                _buildResumeDraft(),
                const SizedBox(height: 24),
                _buildCategoriesSection(),
                const SizedBox(height: 24),
                _buildLastSession(),
                const SizedBox(height: 20),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    // Invité : le pseudo généré (« joueur16 ») n'est pas le sien.
    final String displayName =
        GuestAccount.isGuest.value ? 'Joueur' : playerDisplayName(_user);
    final int score = (_user?['total_score'] as num?)?.toInt() ?? 0;
    final int coins = (_user?['coins'] as num?)?.toInt() ?? 0;

    final Widget avatar = Container(
      width: 46,
      height: 46,
      decoration: const BoxDecoration(
        color: Color(0xFFF77F00),
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: Text(
        _getInitials(displayName),
        style: GoogleFonts.nunito(
          fontSize: 16,
          fontWeight: FontWeight.w700,
          color: Colors.white,
        ),
      ),
    );
    final Widget greeting = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          'Bonjour,',
          style: GoogleFonts.nunito(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: AppColors.textGray,
          ),
        ),
        Text(
          displayName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: GoogleFonts.nunito(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: AppColors.textDark,
          ),
        ),
      ],
    );
    List<Widget> chips({required bool expand}) => <Widget>[
          _buildBalanceChip(
            icon: Icons.emoji_events_rounded,
            value: compactCount(score),
            semanticLabel: '$score points',
            background: AppColors.pointBackground,
            foreground: AppColors.point,
            expand: expand,
          ),
          _buildBalanceChip(
            icon: Icons.star_rounded,
            value: compactCount(_totalStars),
            semanticLabel: '$_totalStars étoiles',
            background: AppColors.starBackground,
            foreground: AppColors.star,
            // Le jaune des étoiles est illisible en texte sur fond clair.
            textColor: const Color(0xFFA16207),
            expand: expand,
          ),
          _buildBalanceChip(
            icon: Icons.monetization_on_rounded,
            value: compactCount(coins),
            semanticLabel: '$coins pièces',
            background: AppColors.coinBackground,
            foreground: AppColors.coin,
            expand: expand,
          ),
        ];

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          // Sur une ligne, le pseudo doit garder assez de place à côté des
          // trois pastilles ; sinon les pastilles passent dessous, en
          // bandeau de largeurs égales.
          if (constraints.maxWidth >= 380) {
            return Row(
              children: <Widget>[
                avatar,
                const SizedBox(width: 12),
                Expanded(child: greeting),
                const SizedBox(width: 8),
                for (final Widget chip in chips(expand: false)) ...<Widget>[
                  chip,
                  const SizedBox(width: 6),
                ],
              ]..removeLast(),
            );
          }
          final List<Widget> stretched = chips(expand: true);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  avatar,
                  const SizedBox(width: 12),
                  Expanded(child: greeting),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: <Widget>[
                  for (int i = 0; i < stretched.length; i++) ...<Widget>[
                    if (i > 0) const SizedBox(width: 8),
                    Expanded(child: stretched[i]),
                  ],
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildBalanceChip({
    required IconData icon,
    required String value,
    required String semanticLabel,
    required Color background,
    required Color foreground,
    Color? textColor,
    bool expand = false,
  }) {
    return Semantics(
      label: semanticLabel,
      excludeSemantics: true,
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: 10,
          vertical: expand ? 8 : 6,
        ),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Icon(icon, size: 17, color: foreground),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.nunito(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: textColor ?? foreground,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildModePicker() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: _buildModeButton(
                  label: 'Par catégorie',
                  icon: Icons.grid_view_rounded,
                  mode: 'category',
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _buildModeButton(
                  label: 'Mode Chrono',
                  icon: Icons.timer_rounded,
                  mode: 'chrono',
                ),
              ),
            ],
          ),
          if (_selectedMode == 'chrono') ...<Widget>[
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              height: 56,
              child: ElevatedButton(
                onPressed: () => context.push('/quiz/null/chrono'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFF77F00),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  elevation: 0,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    const Icon(Icons.timer_rounded, color: Colors.white),
                    const SizedBox(width: 8),
                    Text(
                      'Lancer le mode Chrono',
                      style: GoogleFonts.nunito(
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: OutlinedButton.icon(
              onPressed: () => context.push('/quiz/null/daily'),
              icon: const Icon(Icons.today_rounded, color: Color(0xFFF77F00)),
              label: Text('Questions du jour',
                  style: GoogleFonts.nunito(
                    fontWeight: FontWeight.w800,
                    color: AppColors.textDark,
                  )),
            ),
          ),
        ],
      ),
    );
  }

  void _onFeaturesChanged() {
    if (mounted) setState(() {});
  }

  Widget _buildCampaignAccess() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Material(
        color: const Color(0xFFF77F00),
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => context.push('/campaign'),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(Icons.map_rounded, color: Colors.white),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Mode Campagne',
                        style: GoogleFonts.nunito(
                          color: Colors.white,
                          fontWeight: FontWeight.w900,
                          fontSize: 16,
                        ),
                      ),
                      Text(
                        'Explore les régions et relève les niveaux',
                        style: GoogleFonts.nunito(
                          color: Colors.white,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.arrow_forward_rounded, color: Colors.white),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildResumeDraft() {
    return ValueListenableBuilder<Map<String, dynamic>?>(
      valueListenable: activeQuizDraftNotifier,
      builder: (context, draft, _) {
        if (draft == null || draft['questions'] is! List) {
          return const SizedBox.shrink();
        }
        final questions = (draft['questions'] as List).length;
        final current = ((draft['current_index'] as num?)?.toInt() ?? 0) + 1;
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Card(
            color: const Color(0xFFFFF3E8),
            child: ListTile(
              leading:
                  const Icon(Icons.play_circle_fill, color: Color(0xFFF77F00)),
              title: const Text('Reprendre ma partie'),
              subtitle: Text(
                  'Question ${current.clamp(1, questions)} sur $questions'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push(
                '/quiz/${draft['category_id'] ?? 'null'}/${draft['mode'] ?? 'mixed'}',
                extra: draft,
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildModeButton({
    required String label,
    required IconData icon,
    required String mode,
  }) {
    final bool isSelected = _selectedMode == mode;
    return GestureDetector(
      onTap: () {
        setState(() {
          _selectedMode = mode;
        });
      },
      child: Container(
        height: 80,
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFFF77F00) : Colors.white,
          borderRadius: const BorderRadius.all(Radius.circular(16)),
          border: isSelected
              ? null
              : Border.all(color: AppColors.neutral, width: 1.5),
          boxShadow: isSelected
              ? <BoxShadow>[
                  BoxShadow(
                    color: const Color(0xFFF77F00).withValues(alpha: 0.3),
                    blurRadius: 8,
                    offset: const Offset(0, 4),
                  ),
                ]
              : null,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Icon(
              icon,
              size: 24,
              color: isSelected ? Colors.white : const Color(0xFFF77F00),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              style: GoogleFonts.nunito(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: isSelected ? Colors.white : AppColors.textDark,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCategoriesSection() {
    final List<Map<String, dynamic>> previewCategories =
        _categories.length > _homeCategoriesLimit
            ? _categories.take(_homeCategoriesLimit).toList()
            : _categories;
    final bool hasMoreCategories = _categories.length > _homeCategoriesLimit;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              Text(
                'Choisir une catégorie',
                style: GoogleFonts.nunito(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textDark,
                ),
              ),
              if (hasMoreCategories)
                GestureDetector(
                  onTap: () => context.push(
                    '/home/categories',
                    extra: <String, dynamic>{
                      'categories': _categories,
                      'selected_mode': _selectedMode,
                    },
                  ),
                  child: Row(
                    children: <Widget>[
                      Text(
                        'Voir tout',
                        style: GoogleFonts.nunito(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFFF77F00),
                        ),
                      ),
                      const SizedBox(width: 4),
                      const Icon(
                        Icons.arrow_forward_ios_rounded,
                        size: 14,
                        color: Color(0xFFF77F00),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (_loadingCategories)
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 20),
            child: Column(
              children: <Widget>[
                _SkeletonBox(width: double.infinity, height: 72, radius: 16),
                SizedBox(height: 12),
                _SkeletonBox(width: double.infinity, height: 72, radius: 16),
                SizedBox(height: 12),
                _SkeletonBox(width: double.infinity, height: 72, radius: 16),
              ],
            ),
          )
        else if (previewCategories.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
            child: Text(
              'Aucune catégorie disponible pour le moment.',
              style: GoogleFonts.nunito(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: AppColors.textGray,
              ),
            ),
          )
        else
          ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: previewCategories.length,
            separatorBuilder: (_, __) => const SizedBox(height: 12),
            itemBuilder: (BuildContext context, int index) {
              final Map<String, dynamic> category = previewCategories[index];
              final CategoryStyle style = categoryStyleFor(category, index);

              return _buildCategoryCard(
                category: category,
                style: style,
              );
            },
          ),
      ],
    );
  }

  Widget _buildCategoryCard({
    required Map<String, dynamic> category,
    required CategoryStyle style,
  }) {
    final String categoryName =
        (category['name'] as String?)?.trim().isNotEmpty == true
            ? (category['name'] as String).trim()
            : 'Catégorie';

    return GestureDetector(
      onTap: () => openQuickLaunchCategory(context, category, _selectedMode),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: style.bgColor,
          borderRadius: const BorderRadius.all(Radius.circular(16)),
        ),
        child: Row(
          children: <Widget>[
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.6),
                borderRadius: const BorderRadius.all(Radius.circular(10)),
              ),
              child: Icon(
                style.icon,
                size: 24,
                color: style.iconColor,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    categoryName,
                    style: GoogleFonts.nunito(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textDark,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              color: AppColors.textGray,
              size: 20,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLastSession() {
    if (_loadingSession) {
      return const Padding(
        padding: EdgeInsets.symmetric(horizontal: 20),
        child: _SkeletonBox(width: double.infinity, height: 100, radius: 16),
      );
    }

    if (_lastSession == null) {
      return const SizedBox.shrink();
    }

    final Map<String, dynamic> session = _lastSession!;
    final String categoryName = _getCategoryName(session['category']);
    final String scoreText =
        '${session['correct_answers'] ?? 0}/10 · ${session['total_score'] ?? 0} pts';
    final String completedAt = (session['completed_at'] as String?) ??
        DateTime.now().toIso8601String();

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: const BorderRadius.all(Radius.circular(16)),
        border: Border.all(color: AppColors.neutral),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
          ),
        ],
      ),
      child: Column(
        children: <Widget>[
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              Text(
                'Dernière partie',
                style: GoogleFonts.nunito(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textGray,
                ),
              ),
              GestureDetector(
                onTap: () => context.push('/result', extra: session),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      'Voir le détail',
                      style: GoogleFonts.nunito(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFFF77F00),
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Icon(
                      Icons.arrow_forward_rounded,
                      size: 15,
                      color: Color(0xFFF77F00),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: <Widget>[
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF3E8),
                  borderRadius: const BorderRadius.all(Radius.circular(8)),
                ),
                child: const Icon(
                  Icons.menu_book_rounded,
                  color: Color(0xFFF77F00),
                  size: 18,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      categoryName,
                      style: GoogleFonts.nunito(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textDark,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      scoreText,
                      style: GoogleFonts.nunito(
                        fontSize: 13,
                        fontWeight: FontWeight.w400,
                        color: AppColors.textGray,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                _getTimeAgo(completedAt),
                style: GoogleFonts.nunito(
                  fontSize: 12,
                  fontWeight: FontWeight.w400,
                  color: AppColors.textGray,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _getCategoryName(dynamic rawCategory) {
    if (rawCategory is Map) {
      final dynamic rawName = rawCategory['name'];
      if (rawName is String && rawName.trim().isNotEmpty) {
        return rawName;
      }
    }

    if (rawCategory is List) {
      final Iterable<Map<dynamic, dynamic>> categories =
          rawCategory.whereType<Map<dynamic, dynamic>>();
      final Map<dynamic, dynamic>? firstCategory =
          categories.isNotEmpty ? categories.first : null;
      final dynamic rawName = firstCategory?['name'];
      if (rawName is String && rawName.trim().isNotEmpty) {
        return rawName;
      }
    }

    return 'Catégorie';
  }
}

class _SkeletonBox extends StatefulWidget {
  final double width;
  final double height;
  final double radius;

  const _SkeletonBox({
    required this.width,
    required this.height,
    this.radius = 8,
  });

  @override
  State<_SkeletonBox> createState() => _SkeletonBoxState();
}

class _SkeletonBoxState extends State<_SkeletonBox>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _animation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(milliseconds: 1200),
      vsync: this,
    )..repeat(reverse: true);
    _animation = Tween<double>(
      begin: 0.4,
      end: 0.9,
    ).animate(
      CurvedAnimation(
        parent: _controller,
        curve: Curves.easeInOut,
      ),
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
            color: const Color(0xFFE5E7EB).withValues(alpha: _animation.value),
            borderRadius: BorderRadius.circular(widget.radius),
          ),
        );
      },
    );
  }
}
