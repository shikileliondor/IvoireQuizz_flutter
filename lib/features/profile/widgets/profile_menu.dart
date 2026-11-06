import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/audio/app_audio_controller.dart';
import '../../../core/legal/legal_links.dart';
import '../../../core/theme/app_theme.dart';
import '../../../main.dart' show appTextScale, appHighContrast, appReduceMotion;

/// Groupe de lignes du profil : un intitulé, puis une carte qui réunit les
/// lignes séparées par un trait.
class ProfileMenuGroup extends StatelessWidget {
  const ProfileMenuGroup({
    required this.title,
    required this.children,
    super.key,
  });

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: Text(
              title.toUpperCase(),
              style: GoogleFonts.nunito(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                letterSpacing: .6,
                color: AppColors.textGray,
              ),
            ),
          ),
          // Material plutôt que Container coloré : garde l'effet de toucher
          // des lignes.
          Material(
            color: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: const BorderSide(color: AppColors.neutral),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: <Widget>[
                for (int i = 0; i < children.length; i++) ...<Widget>[
                  if (i > 0)
                    const Divider(height: 1, indent: 66, endIndent: 14),
                  children[i],
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Ligne du profil qui ouvre une sous-vue.
class ProfileMenuTile extends StatelessWidget {
  const ProfileMenuTile({
    required this.icon,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.trailing,
    this.color = AppColors.orange,
    super.key,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;
  final Widget? trailing;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: onTap,
      contentPadding: const EdgeInsets.fromLTRB(14, 2, 10, 2),
      leading: CircleAvatar(
        radius: 18,
        backgroundColor: color.withValues(alpha: .12),
        child: Icon(icon, size: 19, color: color),
      ),
      title: Text(
        title,
        style: GoogleFonts.nunito(
          fontWeight: FontWeight.w800,
          color: color == AppColors.orange ? AppColors.textDark : color,
        ),
      ),
      subtitle: subtitle == null
          ? null
          : Text(
              subtitle!,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style:
                  GoogleFonts.nunito(fontSize: 12, color: AppColors.textGray),
            ),
      trailing: trailing ??
          const Icon(Icons.chevron_right_rounded, color: AppColors.textGray),
    );
  }
}

/// Ouvre une petite vue du profil en feuille glissée depuis le bas.
Future<T?> showProfileSheet<T>(
  BuildContext context, {
  required String title,
  required Widget child,
  String? subtitle,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (BuildContext context) => ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * .85,
      ),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Center(
                child: Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.neutral,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                title,
                style: GoogleFonts.nunito(
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                  color: AppColors.textDark,
                ),
              ),
              if (subtitle != null) ...<Widget>[
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: GoogleFonts.nunito(
                    fontSize: 13,
                    color: AppColors.textGray,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              child,
            ],
          ),
        ),
      ),
    ),
  );
}

/// Musique et effets sonores.
class AudioSettingsPanel extends StatelessWidget {
  const AudioSettingsPanel({super.key});

  @override
  Widget build(BuildContext context) {
    final AppAudioController audio = AppAudioController.instance;
    return AnimatedBuilder(
      animation: audio,
      builder: (BuildContext context, _) => Column(
        children: <Widget>[
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            secondary: const Icon(Icons.music_note_rounded),
            title: const Text('Musique'),
            subtitle: const Text('Ambiance musicale dans toute l’app'),
            value: audio.musicEnabled,
            onChanged: audio.setMusicEnabled,
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            secondary: const Icon(Icons.sports_esports_rounded),
            title: const Text('Effets sonores'),
            subtitle: const Text('Réponses, victoire et défaite'),
            value: audio.effectsEnabled,
            onChanged: audio.setEffectsEnabled,
          ),
        ],
      ),
    );
  }
}

/// Taille du texte, contraste renforcé et animations réduites.
class AccessibilitySettingsPanel extends StatelessWidget {
  const AccessibilitySettingsPanel({super.key});

  static String scaleLabel(double scale) =>
      '×${scale.toStringAsFixed(1).replaceAll('.', ',')}';

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<double>(
      valueListenable: appTextScale,
      builder: (BuildContext context, double scale, _) =>
          ValueListenableBuilder<bool>(
        valueListenable: appHighContrast,
        builder: (BuildContext context, bool contrast, _) =>
            ValueListenableBuilder<bool>(
          valueListenable: appReduceMotion,
          builder: (BuildContext context, bool reduceMotion, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  const Icon(Icons.text_fields),
                  const SizedBox(width: 16),
                  const Expanded(child: Text('Taille du texte')),
                  Text(
                    scaleLabel(scale),
                    style: GoogleFonts.nunito(
                      fontWeight: FontWeight.w800,
                      color: AppColors.orange,
                    ),
                  ),
                ],
              ),
              Slider(
                semanticFormatterCallback: (double v) =>
                    'Taille du texte ${scaleLabel(v)}',
                min: 1,
                max: 1.4,
                divisions: 4,
                value: scale.clamp(1.0, 1.4),
                onChanged: (double v) async {
                  appTextScale.value = v;
                  final SharedPreferences p =
                      await SharedPreferences.getInstance();
                  await p.setDouble('accessibility_text_scale', v);
                },
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                secondary: const Icon(Icons.contrast),
                title: const Text('Contraste renforcé'),
                value: contrast,
                onChanged: (bool v) async {
                  appHighContrast.value = v;
                  final SharedPreferences p =
                      await SharedPreferences.getInstance();
                  await p.setBool('accessibility_high_contrast', v);
                },
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                secondary: const Icon(Icons.motion_photos_off_outlined),
                title: const Text('Réduire les animations'),
                subtitle: const Text('Sans confettis ni mouvements'),
                value: reduceMotion,
                onChanged: (bool v) async {
                  appReduceMotion.value = v;
                  final SharedPreferences p =
                      await SharedPreferences.getInstance();
                  await p.setBool('accessibility_reduce_motion', v);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Liens vers les pages légales du site.
class LegalLinksPanel extends StatelessWidget {
  const LegalLinksPanel({super.key});

  @override
  Widget build(BuildContext context) {
    Widget link(IconData icon, String title, String url) => ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(icon),
          title: Text(title),
          trailing: const Icon(Icons.open_in_new_rounded, size: 18),
          onTap: () => openExternalLink(context, url),
        );

    return Column(
      children: <Widget>[
        link(Icons.privacy_tip_outlined, 'Politique de confidentialité',
            LegalLinks.privacyPolicy),
        link(Icons.description_outlined, 'Conditions d’utilisation',
            LegalLinks.termsOfUse),
        link(Icons.info_outline_rounded, 'Mentions légales',
            LegalLinks.legalNotice),
      ],
    );
  }
}
