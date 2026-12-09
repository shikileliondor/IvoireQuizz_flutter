import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:go_router/go_router.dart';

import '../../features/account/account_session.dart';
import '../../features/account/guest_account.dart';
import '../../features/account/screens/delete_account_screen.dart';
import '../../features/auth/screens/auth_screen.dart';
import '../../features/auth/screens/forgot_password_screen.dart';
import '../../features/auth/screens/reset_password_screen.dart';
import '../../features/auth/screens/save_account_screen.dart';
import '../../features/auth/screens/welcome_screen.dart';
import '../../features/auth/screens/verify_email_screen.dart';
import '../../features/campaign/screens/campaign_map_screen.dart';
import '../../features/collection/screens/collection_screen.dart';
import '../../features/friends/screens/friends_screen.dart';
import '../../features/help/screens/help_screen.dart';
import '../../features/home/screens/all_categories_screen.dart';
import '../../features/home/screens/home_screen.dart';
import '../../features/leaderboard/screens/leaderboard_screen.dart';
import '../../features/league/screens/league_game_screen.dart';
import '../../features/league/screens/league_screen.dart';
import '../../features/onboarding/screens/ivoire_quiz_splash_screen.dart';
import '../../features/onboarding/screens/onboarding_screen.dart';
import '../../features/profile/screens/profile_screen.dart';
import '../../features/profile/screens/history_screen.dart';
import '../../features/profile/widgets/guest_settings.dart';
import '../../features/quiz/screens/quiz_screen.dart';
import '../../features/result/screens/result_screen.dart';
import '../../features/offline/offline_coordinator.dart';
import '../config/api_config.dart';
import '../config/app_features.dart';
import '../notifications/push_notifications.dart';
import '../links/auth_app_links.dart';
import '../theme/app_theme.dart';

final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();

/// Les Défis sont réservés aux comptes sauvegardés. Les onglets Amis et
/// Profil affichent eux-mêmes l'écran de sauvegarde ([GuestTabGate]).
bool isGuestOnlyBlocked(String location) => location.startsWith('/challenge/');

const String _saveForFriendsLocation = '/save-account?reason=friends';

/// Page Ligue, dans l'onglet Accueil.
const String leagueLocation = '/home/league';

bool isLeaguePath(String path) =>
    path.startsWith('/league') || path.startsWith(leagueLocation);

/// Campagne ou Ligue masquée depuis l'admin : plus accessible (lien,
/// notification, « Rejouer »). Une partie de Campagne commencée peut se
/// terminer.
String? campaignRedirect(String path) {
  if (!AppFeatures.campaignEnabled.value && path == '/campaign') return '/home';
  if (!AppFeatures.leagueEnabled.value && isLeaguePath(path)) {
    return '/home';
  }
  return null;
}

/// Redirection du routeur : un invité qui ouvre un Défi arrive sur l'écran
/// de sauvegarde.
String? guestRedirect(String path) {
  if (!GuestAccount.isGuest.value) return null;
  // La Ligue demande un compte sauvegardé.
  if (isLeaguePath(path)) return '/save-account?reason=league';
  return isGuestOnlyBlocked(path) ? _saveForFriendsLocation : null;
}

/// Ouvre l'écran de sauvegarde (refus `403 guest_account` du serveur).
void openSaveAccountForFriends() {
  unawaited(GuestAccount.set(true));
  final BuildContext? context = appNavigatorKey.currentContext;
  if (context == null || SaveAccountScreen.isOpen) return;
  GoRouter.of(context).push(_saveForFriendsLocation);
}

final Provider<GoRouter> routerProvider = Provider<GoRouter>((Ref ref) {
  ApiConfig.onGuestAccountRequired = openSaveAccountForFriends;
  return GoRouter(
    navigatorKey: appNavigatorKey,
    initialLocation: '/splash',
    redirect: (BuildContext context, GoRouterState state) =>
        campaignRedirect(state.uri.path) ?? guestRedirect(state.uri.path),
    routes: <RouteBase>[
      GoRoute(
        path: '/welcome',
        builder: (BuildContext context, GoRouterState state) =>
            const WelcomeScreen(),
      ),
      GoRoute(
        path: '/save-account',
        builder: (BuildContext context, GoRouterState state) =>
            SaveAccountScreen(reason: state.uri.queryParameters['reason']),
      ),
      GoRoute(
        path: '/splash',
        builder: (BuildContext context, GoRouterState state) =>
            const SplashScreen(),
      ),
      GoRoute(
        path: '/onboarding',
        builder: (BuildContext context, GoRouterState state) =>
            const OnboardingScreen(),
      ),
      GoRoute(
        path: '/auth',
        // `/auth?mode=register` ouvre l'onglet Inscription ; sinon Connexion
        // (déconnexion, session expirée, « J'ai déjà un compte »).
        builder: (BuildContext context, GoRouterState state) => AuthScreen(
          showLogin: state.uri.queryParameters['mode'] != 'register',
          initialEmail: state.uri.queryParameters['email'],
        ),
      ),
      GoRoute(
        path: '/forgot-password',
        builder: (BuildContext context, GoRouterState state) =>
            const ForgotPasswordScreen(),
      ),
      GoRoute(
        path: '/reset-password',
        builder: (BuildContext context, GoRouterState state) =>
            ResetPasswordScreen(
          email: state.uri.queryParameters['email'] ?? '',
          token: state.uri.queryParameters['token'] ?? '',
        ),
      ),
      GoRoute(
        path: '/verify-email',
        builder: (BuildContext context, GoRouterState state) {
          final rawUrl = state.uri.queryParameters['url'];
          final url = rawUrl == null ? null : Uri.tryParse(rawUrl);
          return VerifyEmailScreen(
            url: url ?? Uri.parse('https://laravelquizz.studiobeyam.net/'),
          );
        },
      ),
      StatefulShellRoute.indexedStack(
        builder: (
          BuildContext context,
          GoRouterState state,
          StatefulNavigationShell navigationShell,
        ) {
          return MainScreen(navigationShell: navigationShell);
        },
        branches: <StatefulShellBranch>[
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: '/home',
                builder: (BuildContext context, GoRouterState state) =>
                    const HomeScreen(),
                routes: <RouteBase>[
                  GoRoute(
                    path: 'categories',
                    builder: (BuildContext context, GoRouterState state) {
                      final dynamic extra = state.extra;
                      final List<Map<String, dynamic>> categories;
                      final String selectedMode;

                      if (extra is Map) {
                        final dynamic rawCategories = extra['categories'];
                        categories = rawCategories is List
                            ? rawCategories
                                .whereType<Map>()
                                .map((dynamic e) =>
                                    Map<String, dynamic>.from(e as Map))
                                .toList()
                            : <Map<String, dynamic>>[];
                        final dynamic rawMode = extra['selected_mode'];
                        selectedMode = rawMode is String ? rawMode : 'category';
                      } else {
                        categories = <Map<String, dynamic>>[];
                        selectedMode = 'category';
                      }

                      return AllCategoriesScreen(
                        categories: categories,
                        selectedMode: selectedMode,
                      );
                    },
                  ),
                  // Dans l'onglet Accueil : la barre du bas reste visible.
                  GoRoute(
                    path: 'league',
                    builder: (BuildContext context, GoRouterState state) =>
                        const LeagueScreen(),
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: '/leaderboard',
                builder: (BuildContext context, GoRouterState state) =>
                    const LeaderboardScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: '/friends',
                builder: (BuildContext context, GoRouterState state) =>
                    const GuestTabGate(
                  reason: saveReasonFriends,
                  child: FriendsScreen(),
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: '/profile',
                builder: (BuildContext context, GoRouterState state) =>
                    const GuestTabGate(
                  footer: GuestSettingsLink(),
                  child: ProfileScreen(),
                ),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/history',
        builder: (BuildContext context, GoRouterState state) {
          final extra = state.extra;
          final sessions = extra is List
              ? extra
                  .whereType<Map>()
                  .map((item) => Map<String, dynamic>.from(item))
                  .toList()
              : <Map<String, dynamic>>[];
          return HistoryScreen(sessions: sessions);
        },
      ),
      GoRoute(
        path: '/help',
        builder: (BuildContext context, GoRouterState state) =>
            const HelpScreen(),
      ),
      GoRoute(
        path: '/account/delete',
        builder: (BuildContext context, GoRouterState state) =>
            const DeleteAccountScreen(),
      ),
      // Album des cartes gagnées en Ligue.
      GoRoute(
        path: '/collection',
        builder: (BuildContext context, GoRouterState state) =>
            const CollectionScreen(),
      ),
      GoRoute(
        path: '/campaign',
        builder: (BuildContext context, GoRouterState state) =>
            const CampaignMapScreen(),
      ),
      GoRoute(
        path: '/campaign/quiz',
        builder: (BuildContext context, GoRouterState state) {
          final dynamic extra = state.extra;
          final Map<String, dynamic> payload = extra is Map
              ? Map<String, dynamic>.from(extra)
              : <String, dynamic>{};
          final dynamic rawQuestions = payload['questions'];
          final questions = rawQuestions is List
              ? rawQuestions
                  .whereType<Map>()
                  .map((Map item) => Map<String, dynamic>.from(item))
                  .toList()
              : <Map<String, dynamic>>[];
          final dynamic rawLevel = payload['level'];
          final dynamic rawRuntime = payload['runtime'];
          return QuizScreen(
            mode: 'campaign',
            offlineCampaign: payload['offline'] == true,
            campaignSessionId: int.tryParse(
              payload['session_id']?.toString() ?? '',
            ),
            campaignLevel:
                rawLevel is Map ? Map<String, dynamic>.from(rawLevel) : null,
            campaignRuntime: rawRuntime is Map
                ? Map<String, dynamic>.from(rawRuntime)
                : null,
            campaignQuestions: questions,
          );
        },
      ),
      GoRoute(
        path: '/league',
        redirect: (BuildContext context, GoRouterState state) => leagueLocation,
      ),
      GoRoute(
        path: '/league/play',
        builder: (BuildContext context, GoRouterState state) =>
            const LeagueGameScreen(),
      ),
      GoRoute(
        path: '/challenge/:code',
        builder: (BuildContext context, GoRouterState state) => QuizScreen(
          mode: 'challenge',
          challengeCode: state.pathParameters['code'],
        ),
      ),
      GoRoute(
        path: '/quiz/:categoryId/:mode',
        builder: (BuildContext context, GoRouterState state) {
          final String? categoryIdParam = state.pathParameters['categoryId'];
          final int? categoryId =
              categoryIdParam == 'null' || categoryIdParam == null
                  ? null
                  : int.tryParse(categoryIdParam);
          final String mode = state.pathParameters['mode'] ?? '';
          final dynamic extra = state.extra;
          return QuizScreen(
            categoryId: categoryId,
            categorySlug: state.uri.queryParameters['slug'],
            mode: mode,
            resumeData: extra is Map ? Map<String, dynamic>.from(extra) : null,
          );
        },
      ),
      GoRoute(
        path: '/result',
        builder: (BuildContext context, GoRouterState state) {
          final dynamic extra = state.extra;
          final Map<String, dynamic> resultData;

          if (extra is Map<String, dynamic>) {
            resultData = extra;
          } else if (extra is Map) {
            resultData = Map<String, dynamic>.from(extra);
          } else if (extra is List && extra.isNotEmpty && extra.first is Map) {
            resultData = Map<String, dynamic>.from(extra.first as Map);
          } else {
            resultData = <String, dynamic>{};
          }

          return ResultScreen(resultData: resultData);
        },
      ),
    ],
  );
});

// ══════════════════════════════════════════════
//  SPLASH SCREEN
// ══════════════════════════════════════════════
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  Future<void> _navigateAfterSplash(BuildContext context) async {
    const FlutterSecureStorage storage = FlutterSecureStorage();
    final String? token = await storage.read(key: 'auth_token');
    final String? onboardingDone = await storage.read(key: 'onboarding_done');
    await PushNotifications.waitUntilInitialMessageChecked();

    if (!context.mounted) return;

    if (token != null) {
      context.go(
        authAppLinks.takeInitialRoute() ??
            PushNotifications.takeInitialLocation() ??
            '/home',
      );
    } else if (onboardingDone == null) {
      context.go(authAppLinks.takeInitialRoute() ?? '/onboarding');
    } else {
      context.go(authAppLinks.takeInitialRoute() ?? '/welcome');
    }
  }

  @override
  Widget build(BuildContext context) {
    return IvoireQuizSplashScreen(
      autoNavigate: true,
      onAnimationComplete: () => _navigateAfterSplash(context),
    );
  }
}

// ══════════════════════════════════════════════
//  MAIN SCREEN  (structure identique)
// ══════════════════════════════════════════════
class MainScreen extends StatefulWidget {
  const MainScreen({required this.navigationShell, super.key});

  final StatefulNavigationShell navigationShell;

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  late final OfflineCoordinator _offline;

  @override
  void initState() {
    super.initState();
    _offline = OfflineCoordinator.instance;
    _offline.messages.addListener(_showSyncMessages);
    // Après une connexion : reprend l'envoi des parties en attente.
    unawaited(_offline.resume());
    _showSyncMessages();
  }

  @override
  void dispose() {
    _offline.messages.removeListener(_showSyncMessages);
    super.dispose();
  }

  void _showSyncMessages() {
    if (!mounted || _offline.messages.value.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      for (final message in _offline.takeMessages()) {
        messenger.showSnackBar(SnackBar(content: Text(message)));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: AnimatedBuilder(
        animation: Listenable.merge(
          <Listenable>[
            _offline.isOffline,
            _offline.pendingCount,
            _offline.sessionExpired,
          ],
        ),
        child: widget.navigationShell,
        builder: (context, shell) {
          final bool offline = _offline.isOffline.value;
          final int pending = _offline.pendingCount.value;
          final bool expired = _offline.sessionExpired.value && pending > 0;
          final bool showStrip = offline || pending > 0;
          // Structure fixe : seul le bandeau apparaît ou disparaît, les
          // onglets gardent leur état.
          return Column(
            children: <Widget>[
              if (showStrip)
                _ConnectionStrip(
                  offline: offline,
                  pending: pending,
                  sessionExpired: expired,
                ),
              Expanded(
                // Le bandeau occupe déjà la barre d'état : sans cela, chaque
                // onglet ajoutait encore sa propre marge du haut (grand vide).
                child: MediaQuery.removePadding(
                  context: context,
                  removeTop: showStrip,
                  child: shell!,
                ),
              ),
            ],
          );
        },
      ),
      bottomNavigationBar: _AnimatedNavBar(
        selectedIndex: widget.navigationShell.currentIndex,
        onTap: (int index) {
          if (_offline.isOffline.value && (index == 1 || index == 2)) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Connexion requise')),
            );
            return;
          }
          widget.navigationShell.goBranch(
            index,
            initialLocation: index == widget.navigationShell.currentIndex,
          );
        },
      ),
    );
  }
}

// ── Bandeau réseau : hors ligne et parties en attente d'envoi ─
class _ConnectionStrip extends StatelessWidget {
  const _ConnectionStrip({
    required this.offline,
    required this.pending,
    this.sessionExpired = false,
  });

  final bool offline;
  final int pending;

  /// Le serveur a refusé le jeton : toucher le bandeau mène à la connexion.
  final bool sessionExpired;

  @override
  Widget build(BuildContext context) {
    final String parties = '$pending partie${pending > 1 ? 's' : ''}';
    final String label = sessionExpired && !offline
        ? 'Session expirée · touche ici pour te reconnecter et envoyer $parties'
        : offline
            ? pending > 0
                ? 'Hors ligne · $parties en attente d’envoi'
                : 'Hors ligne · tu peux continuer à jouer'
            : '$parties en attente d’envoi';
    final Color background =
        offline ? AppColors.textDark : const Color(0xFFFFF3E8);
    final Color foreground = offline ? Colors.white : AppColors.textDark;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: offline ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Semantics(
        liveRegion: true,
        button: sessionExpired && !offline,
        child: GestureDetector(
          onTap: sessionExpired && !offline
              ? () async {
                  final router = GoRouter.of(context);
                  await AccountSession.clearCredentials();
                  router.go('/auth');
                }
              : null,
          child: Container(
            width: double.infinity,
            color: background,
            padding: EdgeInsets.fromLTRB(
              16,
              MediaQuery.paddingOf(context).top + 8,
              16,
              8,
            ),
            child: Row(
              children: <Widget>[
                Icon(
                  offline
                      ? Icons.cloud_off_rounded
                      : Icons.cloud_upload_outlined,
                  size: 18,
                  color: offline ? Colors.white : AppColors.orange,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: foreground,
                        ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ── NavigationBar avec bounce sur l'icône active ─
class _AnimatedNavBar extends StatelessWidget {
  const _AnimatedNavBar({
    required this.selectedIndex,
    required this.onTap,
  });

  final int selectedIndex;
  final ValueChanged<int> onTap;

  static const List<({IconData icon, String label})> _destinations = [
    (icon: Icons.home_outlined, label: 'Accueil'),
    (icon: Icons.emoji_events_outlined, label: 'Classement'),
    (icon: Icons.group_outlined, label: 'Amis'),
    (icon: Icons.person_outline, label: 'Profil'),
  ];

  @override
  Widget build(BuildContext context) {
    return NavigationBar(
      selectedIndex: selectedIndex,
      onDestinationSelected: onTap,
      // Garde le style Material 3 existant, juste une couleur d'indication
      indicatorColor: AppColors.orange.withValues(alpha: 0.18),
      destinations: List.generate(_destinations.length, (i) {
        final bool active = i == selectedIndex;
        return NavigationDestination(
          icon: _BounceIcon(
            icon: _destinations[i].icon,
            active: active,
          ),
          label: _destinations[i].label,
        );
      }),
    );
  }
}

// ── Icône qui rebondit à la sélection ───────────
class _BounceIcon extends StatefulWidget {
  const _BounceIcon({required this.icon, required this.active});

  final IconData icon;
  final bool active;

  @override
  State<_BounceIcon> createState() => _BounceIconState();
}

class _BounceIconState extends State<_BounceIcon>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    );
    _scale = CurvedAnimation(parent: _ctrl, curve: Curves.elasticOut)
        .drive(Tween<double>(begin: 1.0, end: 1.3));
  }

  @override
  void didUpdateWidget(_BounceIcon old) {
    super.didUpdateWidget(old);
    if (widget.active && !old.active) {
      _ctrl.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (_, __) => Transform.scale(
        scale: widget.active ? _scale.value : 1.0,
        child: Icon(
          widget.icon,
          color: widget.active ? AppColors.orange : null,
        ),
      ),
    );
  }
}
