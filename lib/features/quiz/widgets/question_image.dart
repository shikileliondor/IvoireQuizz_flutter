import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';

enum QuestionImageStatus { loading, ready, failed }

/// Image d'une question, sur une carte claire. Le fond reste blanc même en
/// thème sombre : les logos ont un fond transparent, un logo noir
/// disparaîtrait sur un fond sombre.
///
/// L'image n'est jamais recadrée, étirée ni teintée ([BoxFit.contain], sans
/// `color`). L'écran de quiz la charge lui-même ([loadQuestionImage]) pour ne
/// lancer le chrono qu'une fois l'image affichée.
class QuestionImage extends StatelessWidget {
  const QuestionImage({
    super.key,
    required this.url,
    required this.status,
    this.localPath,
    this.onRetry,
    this.isLogo = false,
    this.isCompact = false,
  });

  static const Color background = Colors.white;

  static const double _borderWidth = 1;
  static const double _minLogoSize = 100;
  static const double _minPhotoHeight = 90;

  /// Hauteur (cadre compris) en dessous de laquelle l'image ne descend pas
  /// quand l'écran manque de place.
  static double minHeight({required bool isLogo}) =>
      isLogo ? _minLogoSize : _minPhotoHeight;

  final String? url;

  /// Fichier gardé sur le téléphone : affiché à la place de [url].
  final String? localPath;
  final QuestionImageStatus status;

  /// `null` masque le bouton « Réessayer ».
  final VoidCallback? onRetry;
  final bool isLogo;
  final bool isCompact;

  @override
  Widget build(BuildContext context) {
    final BoxDecoration decoration = BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: AppColors.neutral, width: _borderWidth),
    );
    // Taille normale, réduite si le parent donne moins de hauteur (écran de
    // quiz trop court pour tout afficher sans défiler).
    return LayoutBuilder(builder: (context, constraints) {
      final double available = constraints.maxHeight;
      if (!isLogo) {
        // Photos : cadre sur toute la largeur, 140 dp de haut au plus.
        final double preferred = isCompact ? 110 : 140;
        return Container(
          height: math.max(_minPhotoHeight, math.min(preferred, available)),
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: decoration,
          child: _content(context),
        );
      }
      // Logos : le cadre entoure seulement le logo (carré centré de 160 dp
      // au plus, 130 sur petit écran), sans grand cadre blanc autour.
      final double preferred = isCompact ? 130 : 160;
      final double size =
          math.max(_minLogoSize, math.min(preferred, available));
      return Center(
        heightFactor: 1,
        child: Container(
          width: size,
          height: size,
          clipBehavior: Clip.antiAlias,
          decoration: decoration,
          child: CustomPaint(
            painter: const _CheckerboardPainter(),
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: _content(context),
            ),
          ),
        ),
      );
    });
  }

  Widget _content(BuildContext context) {
    switch (status) {
      case QuestionImageStatus.loading:
        return const Center(
          child: SizedBox(
            width: 28,
            height: 28,
            child: CircularProgressIndicator(
              strokeWidth: 3,
              color: AppColors.orange,
              semanticsLabel: "Chargement de l'image",
            ),
          ),
        );
      case QuestionImageStatus.failed:
        return _unavailable(context);
      case QuestionImageStatus.ready:
        final String label =
            isLogo ? 'Logo à identifier' : 'Image de la question';
        if (localPath != null) {
          return Image.file(
            File(localPath!),
            fit: BoxFit.contain,
            filterQuality: FilterQuality.medium,
            gaplessPlayback: true,
            semanticLabel: label,
            errorBuilder: (context, error, stack) => _unavailable(context),
          );
        }
        if (url == null) return _unavailable(context);
        return Image.network(
          url!,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.medium,
          gaplessPlayback: true,
          semanticLabel: label,
          errorBuilder: (context, error, stack) => _unavailable(context),
        );
    }
  }

  Widget _unavailable(BuildContext context) {
    // Se réduit dans une petite image au lieu de déborder.
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: _unavailableContent(context),
    );
  }

  Widget _unavailableContent(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        const Icon(
          Icons.image_not_supported_outlined,
          color: AppColors.textGray,
          size: 32,
        ),
        const SizedBox(height: 6),
        Text(
          'Image indisponible',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: AppColors.textGray,
              ),
        ),
        if (onRetry != null)
          TextButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Réessayer'),
          ),
      ],
    );
  }
}

class _CheckerboardPainter extends CustomPainter {
  const _CheckerboardPainter();

  @override
  void paint(Canvas canvas, Size size) {
    const double cell = 12;
    final Paint paint = Paint();
    for (double y = 0; y < size.height; y += cell) {
      for (double x = 0; x < size.width; x += cell) {
        paint.color = ((x / cell).floor() + (y / cell).floor()).isEven
            ? const Color(0xFFFFFFFF)
            : const Color(0xFFF3F4F6);
        canvas.drawRect(Rect.fromLTWH(x, y, cell, cell), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_CheckerboardPainter oldDelegate) => false;
}

/// Charge [image] dans le cache d'images de l'app (mémoire seulement, rien
/// n'est gardé sur l'appareil). `false` si le chargement échoue ou dépasse
/// [timeout].
Future<bool> loadQuestionImage(
  ImageProvider image,
  BuildContext context, {
  Duration timeout = const Duration(seconds: 15),
}) async {
  bool failed = false;
  try {
    await precacheImage(image, context, onError: (_, __) => failed = true)
        .timeout(timeout);
  } on TimeoutException {
    return false;
  }
  return !failed;
}
