import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/config/api_config.dart';
import '../../../core/config/app_features.dart';
import '../../collection/data/collection_api.dart';
import '../../league/data/league_api.dart' show leagueVersion;
import '../../account/guest_account.dart';
import '../../account/sign_out.dart';
import '../../offline/offline_coordinator.dart';
import '../../../core/user/player_name.dart';
import '../utils/game_history.dart';
import '../widgets/profile_menu.dart';

const _orange = Color(0xFFF77F00);
const _textDark = Color(0xFF1A1A2E);
const _textGray = Color(0xFF6B7280);
const _cardBg = Color(0xFFF8F9FA);
const _neutral = Color(0xFFE5E7EB);
const _incorrect = Color(0xFFEF4444);

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  Map<String, dynamic>? _user;
  Map<String, dynamic>? _stats;
  List<Map<String, dynamic>> _recentSessions = [];
  List<Map<String, dynamic>> _leagueGames = [];
  List<Map<String, dynamic>> _badges = [];
  List<Map<String, dynamic>> _objectives = [];
  CollectionAlbum? _collection;
  bool _isLoading = true;
  bool _isLoggingOut = false;
  bool _isResendingVerification = false;
  Future<void>? _loadDataFuture;
  static const _storage = FlutterSecureStorage();

  @override
  void initState() {
    super.initState();
    OfflineCoordinator.instance.serverDataVersion
        .addListener(_onServerDataChanged);
    // Compte sauvegardé : le solde contient le cadeau, on recharge.
    GuestAccount.isGuest.addListener(_onServerDataChanged);
    // Une partie de Ligue peut faire gagner une carte.
    leagueVersion.addListener(_onServerDataChanged);
    _loadData();
  }

  @override
  void dispose() {
    OfflineCoordinator.instance.serverDataVersion
        .removeListener(_onServerDataChanged);
    GuestAccount.isGuest.removeListener(_onServerDataChanged);
    leagueVersion.removeListener(_onServerDataChanged);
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

  Future<void> _loadData() {
    final Future<void>? runningLoad = _loadDataFuture;
    if (runningLoad != null) return runningLoad;

    final Future<void> load = _loadDataInternal();
    _loadDataFuture = load;
    return load;
  }

  Future<void> _loadDataInternal() async {
    if (mounted && _user == null) {
      setState(() => _isLoading = true);
    }
    try {
      final token = await _storage.read(key: 'auth_token');
      if (!mounted) return;

      if (token == null) {
        context.go('/auth');
        return;
      }

      final dio = ApiConfig.createDio(authToken: token);
      final userResponse = await dio.get<dynamic>('/v1/me');
      final dynamic userEnvelope = userResponse.data;
      final dynamic userData =
          userEnvelope is Map ? userEnvelope['data'] : null;

      if (!mounted) return;

      setState(() {
        if (userData is Map) {
          final dynamic rawUser =
              userData['user'] is Map ? userData['user'] : userData;
          _user = Map<String, dynamic>.from(rawUser as Map);
          // `data.friend_code` peut être à côté de `data.user`.
          _user!['friend_code'] ??= userData['friend_code'];
        }
        _isLoading = false;
        _loadDataFuture = null;
      });
      unawaited(GuestAccount.updateFromUser(_user));

      // Render the account as soon as /me responds. Each secondary section
      // updates the screen when its own request completes.
      _loadStats(dio);
      _loadRecentSessions(dio);
      _loadLeagueGames(dio);
      _loadAchievements(dio);
      _loadCollection(dio);
    } on DioException catch (e) {
      debugPrint('ERREUR PROFIL: $e');
      if (e.response?.statusCode == 401) {
        await _storage.delete(key: 'auth_token');
        if (!mounted) return;
        context.go('/auth');
        return;
      }
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _loadDataFuture = null;
      });
    } catch (e) {
      debugPrint('ERREUR: $e');
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _loadDataFuture = null;
      });
    }
  }

  Future<void> _loadStats(Dio dio) async {
    final data = await _getOptionalProfileData(dio, '/profile/stats');
    if (!mounted || data is! Map) return;
    setState(() => _stats = Map<String, dynamic>.from(data));
  }

  Future<void> _loadRecentSessions(Dio dio) async {
    final data = await _getOptionalProfileData(dio, '/sessions');
    if (!mounted || data is! List) return;
    setState(() {
      _recentSessions = data
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
    });
  }

  /// Parties de Ligue, absentes de `/sessions` alors que « Parties » les
  /// compte. Servi même si la Ligue est désactivée ; sans réponse (404 tant
  /// que l'API n'est pas déployée), l'historique garde les autres parties.
  Future<void> _loadLeagueGames(Dio dio) async {
    final data = await _getOptionalProfileData(
        dio, '$leagueGamesPath?per_page=$leagueGamesPerPage');
    if (!mounted || data is! Map) return;
    setState(() => _leagueGames = parseLeagueGames(data));
  }

  /// Cartes gagnées en Ligue ; sans réponse (API pas encore déployée),
  /// la ligne garde un texte d'invitation.
  Future<void> _loadCollection(Dio dio) async {
    final data = await _getOptionalProfileData(dio, '/v1/collection');
    if (!mounted || data is! Map) return;
    setState(() => _collection = CollectionAlbum.fromJson(data));
  }

  List<Map<String, dynamic>> get _gameHistory =>
      mergeGameHistory(_recentSessions, _leagueGames);

  Future<void> _loadAchievements(Dio dio) async {
    final data = await _getOptionalProfileData(dio, '/achievements');
    if (!mounted || data is! Map) return;
    final badges = data['badges'];
    final objectives = data['objectives'];
    setState(() {
      if (badges is List) {
        _badges = badges
            .whereType<Map>()
            .map((item) => Map<String, dynamic>.from(item))
            .toList();
      }
      if (objectives is List) {
        _objectives = objectives
            .whereType<Map>()
            .map((item) => Map<String, dynamic>.from(item))
            .toList();
      }
    });
  }

  Future<dynamic> _getOptionalProfileData(Dio dio, String path) async {
    try {
      final response = await dio.get<dynamic>(path);
      final dynamic envelope = response.data;
      return envelope is Map ? envelope['data'] : null;
    } on DioException catch (error) {
      if (error.response?.statusCode == 401) {
        await _storage.delete(key: 'auth_token');
        if (mounted) context.go('/auth');
        return null;
      }
      debugPrint('Section profil indisponible ($path): $error');
      return null;
    } catch (error) {
      debugPrint('Réponse profil invalide ($path): $error');
      return null;
    }
  }

  Future<void> _logout() async {
    final offline = OfflineCoordinator.instance;
    await offline.syncBeforeGame();
    final int pending = await offline.queue.count();
    if (pending > 0 && mounted) {
      final String parties = '$pending partie${pending > 1 ? 's' : ''}';
      final bool? confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Parties non envoyées'),
          content: Text(
            '$parties jouée${pending > 1 ? 's' : ''} hors ligne '
            '${pending > 1 ? 'ne sont' : 'n’est'} pas encore '
            'envoyée${pending > 1 ? 's' : ''}. Si tu te déconnectes '
            'maintenant, ${pending > 1 ? 'elles seront perdues' : 'elle sera perdue'}.',
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Annuler'),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Se déconnecter'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }
    if (mounted) {
      setState(() => _isLoggingOut = true);
    }
    await signOut();
    if (mounted) context.go('/auth');
  }

  Future<void> _resendVerification() async {
    final email = _user?['email']?.toString().trim() ?? '';
    if (email.isEmpty || _isResendingVerification) return;
    setState(() => _isResendingVerification = true);
    try {
      await ApiConfig.createDio().post<void>(
        '/v1/auth/email/verification-notification',
        data: <String, String>{'email': email},
      );
    } catch (_) {
      // Le même message est affiché quelle que soit l'issue.
    } finally {
      if (mounted) {
        setState(() => _isResendingVerification = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Si cette adresse existe et reste à vérifier, un email sera envoyé.',
            ),
          ),
        );
      }
    }
  }

  Future<String> _getInviteMessage() async {
    try {
      final token = await _storage.read(key: 'auth_token');
      final response = await ApiConfig.createDio(authToken: token)
          .get<dynamic>('/friends/invite');
      final dynamic envelope = response.data;
      final dynamic data = envelope is Map ? envelope['data'] : null;
      final dynamic message = data is Map ? data['message'] : null;
      if (message is String && message.trim().isNotEmpty) return message;
      debugPrint('Réponse /friends/invite sans message utilisable.');
    } catch (error) {
      debugPrint('Invitation API indisponible, partage de secours : $error');
    }

    final friendCode = _user?['friend_code']?.toString().trim();
    final player = playerDisplayName(_user, fallback: 'Un joueur');
    final code =
        friendCode == null || friendCode.isEmpty || friendCode == '------'
            ? ''
            : '\nMon code ami : $friendCode';
    return 'Rejoins-moi sur IvoireQuiz, le quiz de culture ivoirienne !'
        '\nJe suis $player.$code';
  }

  Future<void> _shareInviteMessage() async {
    String? message;
    try {
      message = await _getInviteMessage();
      await SharePlus.instance.share(
        ShareParams(text: message, title: 'Découvre IvoireQuiz'),
      );
    } catch (_) {
      if (!mounted) return;
      final text = message ??
          'Rejoins-moi sur IvoireQuiz, le quiz de culture ivoirienne !';
      await Clipboard.setData(ClipboardData(text: text));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
              'Le menu de partage est indisponible. Message copié : colle-le dans WhatsApp.'),
        ),
      );
    }
  }

  Future<void> _editPseudo() async {
    final saved = await showDialog<String>(
      context: context,
      builder: (_) => _PseudoDialog(
        initial: _user?['pseudo']?.toString().trim() ?? '',
        onSave: _savePseudo,
      ),
    );
    if (saved == null || !mounted) return;

    savedPseudoNotifier.value = saved;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Pseudo mis à jour : $saved')),
    );
  }

  /// Enregistre le pseudo via l'API. Renvoie `null` si tout va bien,
  /// sinon le message d'erreur à afficher sous le champ.
  Future<String?> _savePseudo(String pseudo) async {
    try {
      final token = await _storage.read(key: 'auth_token');
      final response = await ApiConfig.createDio(authToken: token)
          .put<dynamic>('/v1/me', data: {'pseudo': pseudo});
      final dynamic envelope = response.data;
      final dynamic data = envelope is Map ? envelope['data'] : null;
      final dynamic rawUser =
          data is Map && data['user'] is Map ? data['user'] : data;
      if (mounted) {
        setState(() {
          _user = {
            ...?_user,
            if (rawUser is Map) ...Map<String, dynamic>.from(rawUser),
            'pseudo': rawUser is Map && rawUser['pseudo'] != null
                ? rawUser['pseudo'].toString()
                : pseudo,
          };
        });
      }
      return null;
    } on DioException catch (e) {
      final dynamic body = e.response?.data;
      if (body is Map) {
        final dynamic errors = body['errors'];
        if (errors is Map && errors['pseudo'] is List) {
          final List<dynamic> messages = errors['pseudo'] as List;
          if (messages.isNotEmpty) return messages.first.toString();
        }
        final dynamic message = body['message'];
        if (message is String && message.trim().isNotEmpty) return message;
      }
      return 'Impossible d’enregistrer le pseudo. Vérifie ta connexion.';
    }
  }

  String _getInitials(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return 'J';

    final parts =
        trimmed.split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.length >= 2) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }

    return trimmed.substring(0, trimmed.length >= 2 ? 2 : 1).toUpperCase();
  }

  double _number(dynamic value, {double fallback = 0}) {
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value.trim()) ?? fallback;
    return fallback;
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        backgroundColor: Colors.white,
        body: Center(
          child: CircularProgressIndicator(color: _orange),
        ),
      );
    }

    final name = playerDisplayName(_user);
    final email =
        (_user?['email'] ?? 'Adresse e-mail non renseignée').toString();
    final friendCode = (_user?['friend_code'] ?? '------').toString();
    final level = _number(_user?['level']).toInt();
    final gamesPlayed = _number(_user?['games_played']).toInt();
    final totalScore = _number(_user?['total_score']).toInt();

    final bestScore = _number(_stats?['best_score']).toInt();
    final successRate = _number(_stats?['success_rate']);
    final categoryStats = _stats?['by_category'] as List? ?? const [];

    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: RefreshIndicator(
          color: _orange,
          onRefresh: _loadData,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildPageHeading(name, email, friendCode),
                if (_user?['email_verified_at'] == null)
                  _buildUnverifiedEmailBanner(),
                _buildHeader(name, friendCode, level),
                _buildStatsSection(
                    gamesPlayed, bestScore, successRate, totalScore),
                _buildProgressGroup(categoryStats),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Réglages, aide, infos légales et déconnexion : rangés derrière la roue
  /// pour garder le profil léger.
  void _openSettings(String name, String email, String friendCode) {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBar(
          backgroundColor: Colors.white,
          elevation: 0,
          title: Text(
            'Réglages',
            style: GoogleFonts.nunito(
              fontWeight: FontWeight.w900,
              color: _textDark,
            ),
          ),
        ),
        body: ListView(
          padding: const EdgeInsets.only(bottom: 32),
          children: <Widget>[
            _buildSettingsGroup(name, email, friendCode),
            _buildHelpGroup(),
            const SizedBox(height: 24),
            _buildLogoutButton(),
          ],
        ),
      ),
    ));
  }

  Widget _buildPageHeading(String name, String email, String friendCode) =>
      Padding(
        padding: const EdgeInsets.fromLTRB(22, 20, 10, 4),
        child: Row(
          children: [
            Expanded(
              child: Text('Mon profil',
                  style: GoogleFonts.nunito(
                      fontSize: 23,
                      fontWeight: FontWeight.w900,
                      color: _textDark)),
            ),
            IconButton(
              key: const Key('profile-settings'),
              tooltip: 'Réglages',
              onPressed: () => _openSettings(name, email, friendCode),
              icon: const Icon(Icons.settings_outlined, color: _orange),
            ),
          ],
        ),
      );

  Widget _buildUnverifiedEmailBanner() => Container(
        key: const Key('email-unverified-banner'),
        margin: const EdgeInsets.fromLTRB(20, 8, 20, 12),
        padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
        decoration: BoxDecoration(
          color: const Color(0xFFFFF3E8),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _orange),
        ),
        child: Row(
          children: <Widget>[
            const Icon(Icons.mark_email_unread_outlined, color: _orange),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Votre adresse email n’est pas encore vérifiée.',
                style: GoogleFonts.nunito(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: _textDark,
                  height: 1.3,
                ),
              ),
            ),
            const SizedBox(width: 4),
            TextButton(
              onPressed: _isResendingVerification ? null : _resendVerification,
              style: TextButton.styleFrom(
                foregroundColor: _orange,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                textStyle: GoogleFonts.nunito(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              ),
              child: Text(_isResendingVerification ? 'Envoi…' : 'Renvoyer'),
            ),
          ],
        ),
      );

  static String _historySubtitle(int count) => switch (count) {
        0 => 'Aucune partie pour l’instant',
        1 => '1 partie récente',
        _ => '$count parties récentes',
      };

  // ── Groupes de la page principale ─────────────────────────────
  // La page reste courte : chaque ligne ouvre une petite vue (feuille du
  // bas) ou un écran dédié.

  Widget _buildProgressGroup(List categoryStats) => ProfileMenuGroup(
        title: 'Ma progression',
        children: [
          ProfileMenuTile(
            icon: Icons.history_rounded,
            title: 'Historique des parties',
            subtitle: _historySubtitle(_gameHistory.length),
            onTap: () => context.push('/history', extra: _gameHistory),
          ),
          if (_collection != null || AppFeatures.leagueEnabled.value)
            ProfileMenuTile(
              key: const Key('profile-collection'),
              icon: Icons.style_rounded,
              title: 'Ma collection',
              subtitle: _collection == null
                  ? 'Gagne des cartes en Ligue'
                  : '${_collection!.unlockedCount}/${_collection!.total} '
                      'cartes',
              onTap: () => context.push('/collection'),
            ),
          ProfileMenuTile(
            icon: Icons.emoji_events_outlined,
            title: 'Badges et objectifs',
            subtitle: _achievementsSummary(),
            onTap: () => showProfileSheet<void>(
              context,
              title: 'Badges et objectifs',
              child: _buildAchievements(),
            ),
          ),
          ProfileMenuTile(
            icon: Icons.insights_rounded,
            title: 'Réussite par catégorie',
            subtitle: categoryStats.isEmpty
                ? 'Disponible après tes premières parties'
                : '${categoryStats.length} catégories jouées',
            onTap: () => showProfileSheet<void>(
              context,
              title: 'Réussite par catégorie',
              subtitle: 'Part de bonnes réponses dans chaque thème',
              child: _buildCategoryProgress(categoryStats),
            ),
          ),
        ],
      );

  String _achievementsSummary() {
    if (_badges.isEmpty && _objectives.isEmpty) {
      return 'Débloque-les en jouant';
    }
    final unlocked = _badges.where((b) => b['unlocked'] == true).length;
    return '$unlocked/${_badges.length} badges · '
        '${_objectives.length} objectifs';
  }

  Widget _buildSettingsGroup(String name, String email, String friendCode) =>
      ProfileMenuGroup(
        title: 'Réglages',
        children: [
          ProfileMenuTile(
            icon: Icons.volume_up_rounded,
            title: 'Son',
            subtitle: 'Musique et effets sonores',
            onTap: () => showProfileSheet<void>(
              context,
              title: 'Son',
              child: const AudioSettingsPanel(),
            ),
          ),
          ProfileMenuTile(
            icon: Icons.accessibility_new_rounded,
            title: 'Accessibilité',
            subtitle: 'Taille du texte, contraste, animations',
            onTap: () => showProfileSheet<void>(
              context,
              title: 'Accessibilité',
              subtitle: 'Réglages d’affichage',
              child: const AccessibilitySettingsPanel(),
            ),
          ),
          ProfileMenuTile(
            icon: Icons.manage_accounts_outlined,
            title: 'Mon compte',
            subtitle: 'E-mail, pseudo, code ami, suppression',
            onTap: () => showProfileSheet<void>(
              context,
              title: 'Mon compte',
              child: _AccountPanel(
                email: email,
                pseudo: name,
                friendCode: friendCode,
                onEditPseudo: _editPseudo,
                onDeleteAccount: _isLoggingOut
                    ? null
                    : () => context.push('/account/delete'),
              ),
            ),
          ),
        ],
      );

  Widget _buildHelpGroup() => ProfileMenuGroup(
        title: 'Aide et informations',
        children: [
          ProfileMenuTile(
            icon: Icons.menu_book_rounded,
            title: 'Aide du jeu',
            subtitle: 'Règles, modes, pièces, Campagne, questions fréquentes',
            onTap: () => context.push('/help'),
          ),
          ProfileMenuTile(
            icon: Icons.gavel_rounded,
            title: 'Informations légales',
            subtitle: 'Confidentialité, conditions, mentions légales',
            onTap: () => showProfileSheet<void>(
              context,
              title: 'Informations légales',
              child: const LegalLinksPanel(),
            ),
          ),
        ],
      );

  Future<void> _copyFriendCode(String friendCode) async {
    await Clipboard.setData(ClipboardData(text: friendCode));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Code ami copié.')),
    );
  }

  /// Icône d'un badge débloqué : le serveur peut nommer une icône Material,
  /// les badges inconnus gardent la coupe.
  static IconData _badgeIcon(Map<String, dynamic> badge) {
    if (badge['id'] == 'collector' || badge['icon'] == 'collections_bookmark') {
      return Icons.collections_bookmark_rounded;
    }
    return Icons.emoji_events;
  }

  Widget _buildAchievements() {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (_badges.isEmpty)
        const Text('Tes badges apparaîtront après tes premières parties.')
      else
        Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _badges.map((badge) {
              final unlocked = badge['unlocked'] == true;
              final progress = (badge['progress'] ?? 0).toString();
              final target = (badge['target'] ?? 1).toString();
              return Chip(
                avatar: Icon(unlocked ? _badgeIcon(badge) : Icons.lock_outline,
                    size: 18, color: unlocked ? _orange : _textGray),
                label: Text('${badge['name'] ?? 'Badge'} $progress/$target'),
                backgroundColor: unlocked ? const Color(0xFFFFF3E8) : _cardBg,
              );
            }).toList()),
      if (_objectives.isNotEmpty) ...[
        const SizedBox(height: 16),
        Text('Objectifs',
            style: GoogleFonts.nunito(
                fontSize: 15, fontWeight: FontWeight.w900, color: _textDark)),
        ..._objectives.map((item) {
          final progress = _number(item['progress']);
          final target = _number(item['target'], fallback: 1).clamp(1, 1000);
          return ListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: Text(item['name']?.toString() ?? 'Objectif'),
            subtitle: LinearProgressIndicator(
                value: (progress / target).clamp(0, 1),
                color: _orange,
                backgroundColor: _neutral),
            trailing: Text('${progress.toInt()}/${target.toInt()}'),
          );
        }),
      ],
    ]);
  }

  Widget _buildHeader(String name, String friendCode, int level) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          CircleAvatar(
            radius: 39,
            backgroundColor: const Color(0xFFFFF3E8),
            child: Text(
              _getInitials(name),
              style: GoogleFonts.nunito(
                  fontSize: 25, fontWeight: FontWeight.w900, color: _orange),
            ),
          ),
          const SizedBox(height: 8),
          ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: MediaQuery.sizeOf(context).width - 72,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // Équilibre le crayon pour garder le pseudo centré.
                const SizedBox(width: 32),
                Flexible(
                  child: Text(name,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.nunito(
                          fontSize: 21,
                          fontWeight: FontWeight.w900,
                          color: _textDark)),
                ),
                IconButton(
                  tooltip: 'Modifier mon pseudo',
                  visualDensity: VisualDensity.compact,
                  constraints:
                      const BoxConstraints.tightFor(width: 32, height: 32),
                  padding: EdgeInsets.zero,
                  onPressed: _editPseudo,
                  icon:
                      const Icon(Icons.edit_outlined, size: 18, color: _orange),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.workspace_premium_outlined,
                  size: 16, color: _orange),
              const SizedBox(width: 4),
              Text('Niveau $level',
                  style: GoogleFonts.nunito(
                      color: _orange, fontWeight: FontWeight.w800)),
              const SizedBox(width: 10),
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => _copyFriendCode(friendCode),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                  child: Row(
                    children: [
                      const Icon(Icons.copy_rounded,
                          size: 13, color: _textGray),
                      const SizedBox(width: 4),
                      Text('Code $friendCode',
                          style: GoogleFonts.nunito(
                              fontSize: 12,
                              color: _textGray,
                              fontWeight: FontWeight.w700)),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 6),
              InkWell(
                key: const Key('profile-invite'),
                borderRadius: BorderRadius.circular(12),
                onTap: _shareInviteMessage,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF3E8),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.share_rounded, size: 13, color: _orange),
                      const SizedBox(width: 4),
                      Text('Inviter',
                          style: GoogleFonts.nunito(
                              fontSize: 12,
                              color: _orange,
                              fontWeight: FontWeight.w800)),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    ).animate().fadeIn(duration: 400.ms).slideY(begin: .05);
  }

  Widget _buildStatsSection(
    int gamesPlayed,
    int bestScore,
    double successRate,
    int totalScore,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: _neutral),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Statistiques de jeu',
                style: GoogleFonts.nunito(
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                    color: _textDark)),
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (context, constraints) {
                final columns = constraints.maxWidth < 390 ? 2 : 4;
                final width =
                    (constraints.maxWidth - (columns - 1) * 8) / columns;
                return Wrap(
                  spacing: 8,
                  runSpacing: 12,
                  children: [
                    SizedBox(
                      width: width,
                      child: _buildCompactStat('Parties', '$gamesPlayed'),
                    ),
                    SizedBox(
                      width: width,
                      child: _buildCompactStat('Meilleur score', '$bestScore'),
                    ),
                    SizedBox(
                      width: width,
                      child: _buildCompactStat(
                        'Réussite',
                        '${successRate.toStringAsFixed(0)}%',
                      ),
                    ),
                    SizedBox(
                      width: width,
                      child: _buildCompactStat('Score total', '$totalScore'),
                    ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    ).animate().fadeIn(duration: 350.ms, delay: 100.ms);
  }

  Widget _buildCompactStat(String label, String value) => Padding(
        padding: const EdgeInsets.only(right: 5),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.nunito(
                    fontSize: 18, fontWeight: FontWeight.w900, color: _orange)),
            Text(label,
                maxLines: 2,
                style: GoogleFonts.nunito(fontSize: 10, color: _textGray)),
          ],
        ),
      );

  Widget _buildCategoryProgress(List categoryStats) {
    if (categoryStats.isEmpty) {
      return const Text(
          'Joue quelques parties pour voir ta réussite dans chaque thème.');
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ...categoryStats.asMap().entries.map((entry) {
          final i = entry.key;
          final stat = entry.value as Map<String, dynamic>;
          final categoryName =
              (stat['category_name'] ?? stat['name'] ?? '').toString();
          final rate = _number(stat['success_rate'] ?? stat['rate']);
          final normalizedRate = (rate > 1 ? rate / 100 : rate).clamp(0.0, 1.0);
          final percent = (normalizedRate * 100).toStringAsFixed(0);

          return Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      categoryName,
                      style: GoogleFonts.nunito(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: _textDark,
                      ),
                    ),
                    Text(
                      '$percent%',
                      style: GoogleFonts.nunito(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: _orange,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: normalizedRate,
                    backgroundColor: _neutral,
                    valueColor: const AlwaysStoppedAnimation(_orange),
                    minHeight: 8,
                  ),
                ),
              ],
            )
                .animate()
                .fadeIn(
                    duration: 400.ms, delay: Duration(milliseconds: 100 * i))
                .slideX(begin: 0.1, delay: Duration(milliseconds: 100 * i)),
          );
        }),
      ],
    );
  }

  Widget _buildLogoutButton() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: SizedBox(
        width: double.infinity,
        height: 56,
        child: OutlinedButton(
          onPressed: _isLoggingOut ? null : _logout,
          style: OutlinedButton.styleFrom(
            side: const BorderSide(color: _incorrect, width: 1.5),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          ),
          child: _isLoggingOut
              ? const SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(
                    color: _incorrect,
                    strokeWidth: 2,
                  ),
                )
              : Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.logout_rounded,
                        color: _incorrect, size: 20),
                    const SizedBox(width: 8),
                    Text(
                      'Se déconnecter',
                      style: GoogleFonts.nunito(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: _incorrect,
                      ),
                    ),
                  ],
                ),
        ),
      ),
    ).animate().fadeIn(duration: 400.ms, delay: 500.ms);
  }
}

/// `ab••••@exemple.ci` : garde les deux premiers caractères avant l'arobase.
String _maskedEmail(String email) {
  final parts = email.split('@');
  if (parts.length != 2 || parts.first.isEmpty) return email;
  final local = parts.first;
  final visibleLength = local.length < 2 ? 1 : 2;
  final hidden = List<String>.filled(local.length - visibleLength, '•').join();
  return '${local.substring(0, visibleLength)}$hidden@${parts.last}';
}

/// Petite vue « Mon compte » : informations personnelles masquées par défaut
/// et suppression du compte, à l'écart de la page principale.
class _AccountPanel extends StatefulWidget {
  const _AccountPanel({
    required this.email,
    required this.pseudo,
    required this.friendCode,
    required this.onEditPseudo,
    required this.onDeleteAccount,
  });

  final String email;
  final String pseudo;
  final String friendCode;
  final VoidCallback onEditPseudo;
  final VoidCallback? onDeleteAccount;

  @override
  State<_AccountPanel> createState() => _AccountPanelState();
}

class _AccountPanelState extends State<_AccountPanel> {
  bool _showEmail = false;
  bool _codeCopied = false;

  Future<void> _copyCode() async {
    await Clipboard.setData(ClipboardData(text: widget.friendCode));
    if (!mounted) return;
    // La feuille masque les SnackBar : la confirmation s'affiche sur la ligne.
    setState(() => _codeCopied = true);
  }

  /// Ferme la feuille avant d'ouvrir la fenêtre ou l'écran suivant.
  void _closeThen(VoidCallback action) {
    Navigator.of(context).pop();
    action();
  }

  @override
  Widget build(BuildContext context) {
    final bool hasCode = widget.friendCode != '------';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.alternate_email_rounded),
          title: const Text('Adresse e-mail'),
          subtitle: Text(
            _showEmail ? widget.email : _maskedEmail(widget.email),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          trailing: IconButton(
            tooltip: _showEmail
                ? 'Masquer l’adresse e-mail'
                : 'Afficher l’adresse e-mail',
            onPressed: () => setState(() => _showEmail = !_showEmail),
            icon: Icon(
              _showEmail
                  ? Icons.visibility_off_outlined
                  : Icons.visibility_outlined,
              color: _textGray,
            ),
          ),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.badge_outlined),
          title: const Text('Pseudo'),
          subtitle:
              Text(widget.pseudo, maxLines: 1, overflow: TextOverflow.ellipsis),
          trailing: const Icon(Icons.edit_outlined, color: _orange),
          onTap: () => _closeThen(widget.onEditPseudo),
        ),
        if (hasCode)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.qr_code_rounded),
            title: const Text('Code ami'),
            subtitle: Text(_codeCopied
                ? '${widget.friendCode} · copié'
                : '${widget.friendCode} · touche pour copier'),
            trailing: Icon(
              _codeCopied ? Icons.check_rounded : Icons.copy_rounded,
              color: _codeCopied ? Colors.green : _textGray,
            ),
            onTap: _copyCode,
          ),
        const Divider(height: 24),
        ListTile(
          contentPadding: EdgeInsets.zero,
          enabled: widget.onDeleteAccount != null,
          leading: const Icon(Icons.delete_forever_outlined, color: _incorrect),
          title: Text(
            'Supprimer mon compte',
            style: GoogleFonts.nunito(
              fontWeight: FontWeight.w800,
              color: _incorrect,
            ),
          ),
          subtitle: const Text('Action immédiate et définitive'),
          onTap: widget.onDeleteAccount == null
              ? null
              : () => _closeThen(widget.onDeleteAccount!),
        ),
      ],
    );
  }
}

/// Fenêtre « Modifier mon pseudo » : vérifie les règles localement, puis
/// affiche sous le champ l'éventuelle erreur renvoyée par l'API.
class _PseudoDialog extends StatefulWidget {
  const _PseudoDialog({required this.initial, required this.onSave});

  final String initial;
  final Future<String?> Function(String pseudo) onSave;

  @override
  State<_PseudoDialog> createState() => _PseudoDialogState();
}

class _PseudoDialogState extends State<_PseudoDialog> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.initial);
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final pseudo = _controller.text.trim();
    final localError = validatePseudo(pseudo);
    if (localError != null) {
      setState(() => _error = localError);
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    final serverError = await widget.onSave(pseudo);
    if (!mounted) return;
    if (serverError == null) {
      Navigator.of(context).pop(pseudo);
      return;
    }
    setState(() {
      _saving = false;
      _error = serverError;
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Modifier mon pseudo',
          style: GoogleFonts.nunito(
              fontWeight: FontWeight.w900, color: _textDark)),
      content: TextField(
        controller: _controller,
        autofocus: true,
        enabled: !_saving,
        maxLength: pseudoMaxLength,
        inputFormatters: [FilteringTextInputFormatter.deny(RegExp(r'\s'))],
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _submit(),
        style: GoogleFonts.nunito(fontSize: 16, color: _textDark),
        decoration: InputDecoration(
          hintText: 'Ex. : Aya225',
          helperText: '3 à 15 caractères : lettres, chiffres, _ ou -',
          helperMaxLines: 2,
          errorText: _error,
          errorMaxLines: 3,
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: _saving ? null : _submit,
          style: FilledButton.styleFrom(backgroundColor: _orange),
          child: _saving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                      color: Colors.white, strokeWidth: 2),
                )
              : const Text('Enregistrer'),
        ),
      ],
    );
  }
}
