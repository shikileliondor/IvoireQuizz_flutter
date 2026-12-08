import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/audio/app_audio_controller.dart';
import 'core/config/app_features.dart';
import 'core/notifications/push_notifications.dart';
import 'core/links/auth_app_links.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'features/account/guest_account.dart';
import 'features/offline/offline_coordinator.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Aucun journal en release : l'app y écrirait les questions avec leurs
  // bonnes réponses et les réponses du serveur, lisibles via adb logcat.
  if (kReleaseMode) debugPrint = (String? message, {int? wrapWidth}) {};
  final preferences = await SharedPreferences.getInstance();
  final scale = preferences.getDouble('accessibility_text_scale') ?? 1.0;
  final highContrast =
      preferences.getBool('accessibility_high_contrast') ?? false;
  final reduceMotion =
      preferences.getBool('accessibility_reduce_motion') ?? false;
  appTextScale.value = scale;
  appHighContrast.value = highContrast;
  appReduceMotion.value = reduceMotion;
  await AppAudioController.instance.initialize();
  await GuestAccount.load();
  await AppFeatures.load();
  runApp(const ProviderScope(child: IvoireQuizApp()));
  unawaited(OfflineCoordinator.instance.start());
  unawaited(AppFeatures.refresh());
  // Après l'affichage : n'allonge pas le démarrage et la demande
  // d'autorisation de notifications apparaît par-dessus l'app.
  unawaited(PushNotifications.init());
}

final ValueNotifier<double> appTextScale = ValueNotifier<double>(1.0);
final ValueNotifier<bool> appHighContrast = ValueNotifier<bool>(false);
final ValueNotifier<bool> appReduceMotion = ValueNotifier<bool>(false);

class IvoireQuizApp extends ConsumerStatefulWidget {
  const IvoireQuizApp({super.key});

  @override
  ConsumerState<IvoireQuizApp> createState() => _IvoireQuizAppState();
}

class _IvoireQuizAppState extends ConsumerState<IvoireQuizApp> {
  bool _linksStarted = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_linksStarted) {
      _linksStarted = true;
      unawaited(authAppLinks.start(ref.read(routerProvider)));
    }
  }

  @override
  void dispose() {
    unawaited(authAppLinks.dispose());
    unawaited(OfflineCoordinator.instance.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<double>(
      valueListenable: appTextScale,
      builder: (context, scale, _) => ValueListenableBuilder<bool>(
        valueListenable: appHighContrast,
        builder: (context, highContrast, _) => ValueListenableBuilder<bool>(
          valueListenable: appReduceMotion,
          builder: (context, reduceMotion, _) => MaterialApp.router(
            title: 'IvoireQuiz',
            debugShowCheckedModeBanner: false,
            theme: AppTheme.light.copyWith(
              colorScheme: AppTheme.light.colorScheme.copyWith(
                primary: highContrast ? const Color(0xFF9C3F00) : null,
                onSurface: highContrast ? const Color(0xFF000000) : null,
              ),
            ),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(scale),
                disableAnimations: reduceMotion,
              ),
              child: child ?? const SizedBox.shrink(),
            ),
            routerConfig: ref.watch(routerProvider),
          ),
        ),
      ),
    );
  }
}
