import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../../core/legal/legal_links.dart';
import '../../../core/theme/app_theme.dart';

/// Acceptation des conditions, sans case à cocher : continuer vaut accord.
class LegalConsentText extends StatefulWidget {
  const LegalConsentText({super.key});

  @override
  State<LegalConsentText> createState() => _LegalConsentTextState();
}

class _LegalConsentTextState extends State<LegalConsentText> {
  late final TapGestureRecognizer _termsTap = TapGestureRecognizer()
    ..onTap = () => openExternalLink(context, LegalLinks.termsOfUse);
  late final TapGestureRecognizer _privacyTap = TapGestureRecognizer()
    ..onTap = () => openExternalLink(context, LegalLinks.privacyPolicy);

  @override
  void dispose() {
    _termsTap.dispose();
    _privacyTap.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const TextStyle link = TextStyle(
      color: AppColors.orange,
      fontWeight: FontWeight.w700,
      decoration: TextDecoration.underline,
      decorationColor: AppColors.orange,
    );
    return Text.rich(
      TextSpan(
        children: <InlineSpan>[
          const TextSpan(text: 'En continuant, vous acceptez les '),
          TextSpan(
            text: "Conditions d'utilisation",
            style: link,
            recognizer: _termsTap,
          ),
          const TextSpan(text: ' et la '),
          TextSpan(
            text: 'Politique de confidentialité',
            style: link,
            recognizer: _privacyTap,
          ),
          const TextSpan(text: '.'),
        ],
      ),
      textAlign: TextAlign.center,
      style: Theme.of(context)
          .textTheme
          .bodySmall
          ?.copyWith(color: AppColors.textGray, height: 1.5),
    );
  }
}
