import 'package:flutter/material.dart';

import '../../../core/legal/legal_links.dart';
import '../../../core/theme/app_theme.dart';
import '../models/help_content.dart';

const Color _softOrange = Color(0xFFFFF3E8);

// Les cartes sont des Material : un Container coloré masquerait l'effet de
// toucher des lignes qu'elles contiennent.
final ShapeBorder _cardShape = RoundedRectangleBorder(
  borderRadius: BorderRadius.circular(16),
  side: const BorderSide(color: AppColors.neutral),
);

/// Aide complète du jeu : l'essentiel en tête, puis chaque rubrique repliée
/// et les questions fréquentes.
class HelpScreen extends StatelessWidget {
  const HelpScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final TextTheme text = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        foregroundColor: AppColors.textDark,
        title: Text(
          'Aide du jeu',
          style: text.titleLarge?.copyWith(
            fontWeight: FontWeight.w900,
            color: AppColors.textDark,
          ),
        ),
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
          children: <Widget>[
            const _QuickStartCard(),
            const SizedBox(height: 22),
            _sectionLabel(context, 'Toutes les règles'),
            for (final HelpSection section in helpSections)
              _HelpSectionCard(section: section),
            const SizedBox(height: 18),
            _sectionLabel(context, 'Questions fréquentes'),
            _FaqCard(items: helpFaq),
            const SizedBox(height: 18),
            const _MoreHelpCard(),
          ],
        ),
      ),
    );
  }

  Widget _sectionLabel(BuildContext context, String label) => Padding(
        padding: const EdgeInsets.only(left: 4, bottom: 8),
        child: Text(
          label.toUpperCase(),
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: AppColors.textGray,
                fontWeight: FontWeight.w800,
                letterSpacing: .6,
              ),
        ),
      );
}

class _QuickStartCard extends StatelessWidget {
  const _QuickStartCard();

  @override
  Widget build(BuildContext context) {
    final TextTheme text = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 8),
      decoration: BoxDecoration(
        color: _softOrange,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            'L’essentiel en 4 étapes',
            style: text.titleMedium?.copyWith(
              fontWeight: FontWeight.w900,
              color: AppColors.textDark,
            ),
          ),
          const SizedBox(height: 12),
          for (int i = 0; i < helpQuickStart.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  CircleAvatar(
                    radius: 12,
                    backgroundColor: AppColors.orange,
                    child: Text(
                      '${i + 1}',
                      style: text.labelMedium?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        helpQuickStart[i],
                        style: text.bodyMedium?.copyWith(
                          color: AppColors.textDark,
                          height: 1.35,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _HelpSectionCard extends StatelessWidget {
  const _HelpSectionCard({required this.section});

  final HelpSection section;

  @override
  Widget build(BuildContext context) {
    final TextTheme text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: Colors.white,
        shape: _cardShape,
        clipBehavior: Clip.antiAlias,
        child: Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            tilePadding: const EdgeInsets.fromLTRB(14, 4, 12, 4),
            childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
            expandedCrossAxisAlignment: CrossAxisAlignment.start,
            iconColor: AppColors.orange,
            collapsedIconColor: AppColors.textGray,
            leading: CircleAvatar(
              radius: 18,
              backgroundColor: _softOrange,
              child: Icon(section.icon, size: 19, color: AppColors.orange),
            ),
            title: Text(
              section.title,
              style: text.titleSmall?.copyWith(
                fontWeight: FontWeight.w800,
                color: AppColors.textDark,
              ),
            ),
            subtitle: Text(
              section.summary,
              style: text.bodySmall?.copyWith(color: AppColors.textGray),
            ),
            children: <Widget>[
              for (final HelpItem item in section.items)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        item.title,
                        style: text.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: AppColors.textDark,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        item.text,
                        style: text.bodyMedium?.copyWith(
                          color: AppColors.textGray,
                          height: 1.45,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FaqCard extends StatelessWidget {
  const _FaqCard({required this.items});

  final List<HelpItem> items;

  @override
  Widget build(BuildContext context) {
    final TextTheme text = Theme.of(context).textTheme;
    return Material(
      color: Colors.white,
      shape: _cardShape,
      clipBehavior: Clip.antiAlias,
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: Column(
          children: <Widget>[
            for (int i = 0; i < items.length; i++) ...<Widget>[
              if (i > 0) const Divider(height: 1, indent: 16, endIndent: 16),
              ExpansionTile(
                tilePadding: const EdgeInsets.symmetric(horizontal: 16),
                childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                expandedAlignment: Alignment.centerLeft,
                iconColor: AppColors.orange,
                collapsedIconColor: AppColors.textGray,
                title: Text(
                  items[i].title,
                  style: text.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: AppColors.textDark,
                  ),
                ),
                children: <Widget>[
                  Text(
                    items[i].text,
                    style: text.bodyMedium?.copyWith(
                      color: AppColors.textGray,
                      height: 1.45,
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _MoreHelpCard extends StatelessWidget {
  const _MoreHelpCard();

  @override
  Widget build(BuildContext context) {
    final bool hasSupport = LegalLinks.supportEmail.isNotEmpty;
    return Material(
      color: AppColors.cardBg,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: <Widget>[
          if (hasSupport)
            ListTile(
              leading: const Icon(Icons.mail_outline_rounded,
                  color: AppColors.orange),
              title: const Text('Contacter le support'),
              subtitle:
                  const Text('Une question sans réponse ici ? Écris-nous.'),
              trailing: const Icon(Icons.open_in_new_rounded, size: 18),
              onTap: () => openExternalLink(
                context,
                LegalLinks.supportMail('Aide IvoireQuizz'),
              ),
            ),
          ListTile(
            leading:
                const Icon(Icons.description_outlined, color: AppColors.orange),
            title: const Text('Conditions d’utilisation'),
            trailing: const Icon(Icons.open_in_new_rounded, size: 18),
            onTap: () => openExternalLink(context, LegalLinks.termsOfUse),
          ),
        ],
      ),
    );
  }
}
