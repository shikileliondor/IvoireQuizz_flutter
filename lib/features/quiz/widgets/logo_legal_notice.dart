import 'package:flutter/material.dart';

import '../../../core/legal/legal_links.dart';
import '../../../core/theme/app_theme.dart';
import '../utils/logo_mode.dart';

/// Mention légale sur les marques, affichée à chaque entrée dans les Logos.
class LogoLegalNotice extends StatelessWidget {
  const LogoLegalNotice({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
      decoration: BoxDecoration(
        color: logoCategoryStyle.bgColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: logoCategoryStyle.iconColor.withValues(alpha: 0.25),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Icon(
                Icons.info_outline_rounded,
                size: 20,
                color: logoCategoryStyle.iconColor,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  logoLegalNotice,
                  style: Theme.of(context)
                      .textTheme
                      .bodyMedium
                      ?.copyWith(color: AppColors.textDark, height: 1.45),
                ),
              ),
            ],
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => openExternalLink(context, LegalLinks.brands),
              child: const Text('En savoir plus'),
            ),
          ),
        ],
      ),
    );
  }
}

/// Mention légale avant une partie qui n'a pas d'écran de présentation
/// propre aux Logos : défi accepté dans cette catégorie, partie reprise.
Future<void> showLogoLegalNoticeDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) => AlertDialog(
      icon: Icon(logoCategoryStyle.icon, color: logoCategoryStyle.iconColor),
      title: const Text('Logos'),
      content: const LogoLegalNotice(),
      actions: <Widget>[
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext),
          style: FilledButton.styleFrom(backgroundColor: AppColors.orange),
          child: const Text('Commencer'),
        ),
      ],
    ),
  );
}
