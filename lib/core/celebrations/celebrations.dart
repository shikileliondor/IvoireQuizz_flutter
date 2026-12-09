import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/result/widgets/result_celebration.dart';
import '../audio/app_audio_controller.dart';
import '../theme/app_theme.dart';

/// Grand moment (niveau, promotion, badge, ville) : plein écran.
/// Petit moment (série, zone de montée) : fenêtre au centre.
enum CelebrationSize { big, small }

class Celebration {
  const Celebration({
    required this.title,
    this.message,
    this.icon = Icons.emoji_events_rounded,
    this.color = AppColors.orange,
    this.size = CelebrationSize.small,
    this.priority = 0,
    this.button = 'Continuer',
    this.badge,
  });

  final String title;
  final String? message;
  final IconData icon;
  final Color color;
  final CelebrationSize size;

  /// Le plus important passe en premier.
  final int priority;
  final String button;

  /// Remplace l'icône (médaille de Ligue…).
  final Widget? badge;
}

class Celebrations {
  Celebrations._();

  /// Au plus deux fenêtres à la suite : au-delà, le joueur ne lit plus.
  static const int maxInARow = 2;

  /// Vrai pendant qu'une félicitation est affichée : les autres fenêtres
  /// (rappel de sauvegarde…) attendent.
  static final ValueNotifier<bool> busy = ValueNotifier<bool>(false);

  /// Rend la main quand aucune félicitation n'est affichée.
  static Future<void> idle() async {
    while (busy.value) {
      final Completer<void> done = Completer<void>();
      void listener() {
        if (!busy.value && !done.isCompleted) done.complete();
      }

      busy.addListener(listener);
      await done.future;
      busy.removeListener(listener);
    }
  }

  static Future<void> show(
    BuildContext context,
    List<Celebration> items,
  ) async {
    if (items.isEmpty) return;
    // Pas d'attente entre le dernier test et la prise du verrou : deux
    // appels simultanés ne peuvent pas s'afficher l'un sur l'autre.
    while (busy.value) {
      await idle();
    }
    final List<Celebration> queue = List<Celebration>.of(items)
      ..sort((a, b) => b.priority.compareTo(a.priority));
    busy.value = true;
    try {
      for (final Celebration item in queue.take(maxInARow)) {
        if (!context.mounted) return;
        unawaited(AppAudioController.instance.playEffect(GameSound.victory));
        if (item.size == CelebrationSize.big) {
          await showGeneralDialog<void>(
            context: context,
            barrierDismissible: false,
            barrierColor: Colors.black87,
            pageBuilder: (_, __, ___) => _BigCelebration(item: item),
          );
        } else {
          await showDialog<void>(
            context: context,
            builder: (_) => _SmallCelebration(item: item),
          );
        }
      }
    } finally {
      busy.value = false;
    }
  }
}

/// Passage de niveau depuis la dernière visite (niveau lu sur /auth/me).
/// Le premier relevé, ou un autre compte sur le téléphone, ne félicite pas.
Future<Celebration?> levelUpCelebration({
  required Object? userId,
  required Object? level,
}) async {
  final int? current = level is num ? level.toInt() : int.tryParse('$level');
  if (userId == null || current == null || current < 1) return null;
  final SharedPreferences prefs = await SharedPreferences.getInstance();
  final String key = 'last_seen_level_$userId';
  final int? last = prefs.getInt(key);
  if (last != current) await prefs.setInt(key, current);
  if (last == null || current <= last) return null;
  return Celebration(
    title: 'Niveau $current !',
    message: 'Tu passes au niveau supérieur. Continue comme ça !',
    icon: Icons.trending_up_rounded,
    size: CelebrationSize.big,
    priority: 90,
  );
}

/// Félicitations renvoyées par le serveur en fin de partie : badges gagnés,
/// série de jours prolongée, ville de Campagne terminée.
List<Celebration> celebrationsFromResult(Map<String, dynamic> data) {
  final List<Celebration> items = <Celebration>[];
  final Object? city = data['city_completed'];
  if (city is Map && city['name'] != null) {
    final Object? next = city['next_city_name'];
    items.add(Celebration(
      title: '${city['name']} terminée !',
      message: next == null
          ? 'Tu as fini tous les niveaux de cette ville.'
          : 'Nouvelle ville débloquée : $next',
      icon: Icons.location_city_rounded,
      size: CelebrationSize.big,
      priority: 80,
    ));
  }
  final Object? badges = data['unlocked_badges'];
  if (badges is List) {
    for (final Object? badge in badges) {
      if (badge is! Map || badge['name'] == null) continue;
      items.add(Celebration(
        title: 'Nouveau badge !',
        message: '${badge['name']}'
            '${badge['description'] == null ? '' : '\n${badge['description']}'}',
        // Badge « Collectionneur » : icône d'album.
        icon: badge['id'] == 'collector' ||
                badge['icon'] == 'collections_bookmark'
            ? Icons.collections_bookmark_rounded
            : Icons.workspace_premium_rounded,
        color: AppColors.coin,
        size: CelebrationSize.big,
        priority: 70,
      ));
    }
  }
  final Object? streak = data['streak'];
  if (streak is Map && streak['extended_today'] == true) {
    final Object? current = streak['current'];
    if (current is num && current >= 2) {
      items.add(Celebration(
        title: '${current.toInt()} jours d’affilée !',
        message: 'Reviens demain pour continuer ta série.',
        icon: Icons.local_fire_department_rounded,
        color: AppColors.incorrect,
        priority: 40,
      ));
    }
  }
  return items;
}

Widget _icon(Celebration item, double size, bool animate) {
  final Widget icon = item.badge ??
      Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: item.color.withValues(alpha: 0.15),
          shape: BoxShape.circle,
        ),
        child: Icon(item.icon, color: item.color, size: size * 0.6),
      );
  return animate
      ? icon.animate().scale(duration: 600.ms, curve: Curves.elasticOut)
      : icon;
}

class _SmallCelebration extends StatelessWidget {
  const _SmallCelebration({required this.item});

  final Celebration item;

  @override
  Widget build(BuildContext context) {
    final bool animate = !MediaQuery.of(context).disableAnimations;
    return Stack(
      children: <Widget>[
        AlertDialog(
          scrollable: true,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          contentPadding: const EdgeInsets.fromLTRB(24, 28, 24, 8),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              _icon(item, 72, animate),
              const SizedBox(height: 16),
              Text(
                item.title,
                textAlign: TextAlign.center,
                style: GoogleFonts.nunito(
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                ),
              ),
              if (item.message != null) ...<Widget>[
                const SizedBox(height: 8),
                Text(
                  item.message!,
                  textAlign: TextAlign.center,
                  style: GoogleFonts.nunito(fontSize: 15),
                ),
              ],
            ],
          ),
          actionsAlignment: MainAxisAlignment.center,
          actions: <Widget>[
            FilledButton(
              key: const Key('celebration-continue'),
              style: FilledButton.styleFrom(backgroundColor: AppColors.orange),
              onPressed: () => Navigator.of(context).pop(),
              child: Text(item.button),
            ),
          ],
        ),
        if (animate)
          const Positioned.fill(
            child: IgnorePointer(child: ConfettiBurst(pieces: 40)),
          ),
      ],
    );
  }
}

class _BigCelebration extends StatelessWidget {
  const _BigCelebration({required this.item});

  final Celebration item;

  @override
  Widget build(BuildContext context) {
    final bool animate = !MediaQuery.of(context).disableAnimations;
    return Material(
      color: Colors.transparent,
      child: Stack(
        children: <Widget>[
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: <Color>[item.color, AppColors.textDark],
              ),
            ),
          ),
          if (animate)
            const Positioned.fill(
              child: IgnorePointer(child: ConfettiBurst(pieces: 90)),
            ),
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    _icon(item, 120, animate),
                    const SizedBox(height: 28),
                    Text(
                      item.title,
                      textAlign: TextAlign.center,
                      style: GoogleFonts.nunito(
                        fontSize: 30,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                      ),
                    ),
                    if (item.message != null) ...<Widget>[
                      const SizedBox(height: 12),
                      Text(
                        item.message!,
                        textAlign: TextAlign.center,
                        style: GoogleFonts.nunito(
                          fontSize: 17,
                          color: Colors.white70,
                        ),
                      ),
                    ],
                    const SizedBox(height: 40),
                    SizedBox(
                      width: double.infinity,
                      height: 56,
                      child: ElevatedButton(
                        key: const Key('celebration-continue'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        onPressed: () => Navigator.of(context).pop(),
                        child: Text(
                          item.button,
                          style: GoogleFonts.nunito(
                            fontSize: 17,
                            fontWeight: FontWeight.w900,
                            color: AppColors.textDark,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Fin de partie : affiche les félicitations renvoyées par le serveur.
class ResultCelebrationsTrigger extends StatefulWidget {
  const ResultCelebrationsTrigger({
    super.key,
    required this.resultData,
    required this.child,
  });

  final Map<String, dynamic> resultData;
  final Widget child;

  @override
  State<ResultCelebrationsTrigger> createState() =>
      _ResultCelebrationsTriggerState();
}

class _ResultCelebrationsTriggerState extends State<ResultCelebrationsTrigger> {
  @override
  void initState() {
    super.initState();
    final List<Celebration> items = celebrationsFromResult(widget.resultData);
    if (items.isEmpty) return;
    // Laisse voir le score avant.
    Future<void>.delayed(const Duration(milliseconds: 900), () {
      if (mounted) Celebrations.show(context, items);
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
