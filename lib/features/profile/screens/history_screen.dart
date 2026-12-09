import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../utils/game_history.dart';

/// Parties classiques et parties de Ligue, déjà fusionnées et triées par
/// date. Aucune ligne n'ouvre de détail.
class HistoryScreen extends StatelessWidget {
  const HistoryScreen({required this.sessions, super.key});

  final List<Map<String, dynamic>> sessions;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: Text('Historique des parties',
            style: GoogleFonts.nunito(fontWeight: FontWeight.w800)),
      ),
      body: sessions.isEmpty
          ? const Center(
              child: Text('Aucune partie enregistrée pour le moment.'))
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: sessions.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final session = sessions[index];
                final bool league = isLeagueHistoryEntry(session);
                final category = session['category'];
                final name =
                    category is Map ? category['name']?.toString() : null;
                final mode = session['mode']?.toString();
                final title = league
                    ? 'Ligue'
                    : name ??
                        (mode == 'daily_challenge'
                            ? 'Questions du jour'
                            : 'Quiz mixte');
                final correct = session['correct_answers'] ?? 0;
                final total = session['total_questions'] ?? 10;
                final points = historyPoints(session);
                final date = historyDate(session);
                return Card(
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: const Color(0xFFFFF3E8),
                      child: Icon(
                          league
                              ? Icons.emoji_events_outlined
                              : Icons.quiz_outlined,
                          color: const Color(0xFFF77F00)),
                    ),
                    title: Text(title,
                        style: GoogleFonts.nunito(fontWeight: FontWeight.w800)),
                    subtitle: Text(
                        '$correct/$total bonnes réponses${date == null ? '' : ' · ${date.substring(0, date.length >= 10 ? 10 : date.length)}'}'),
                    trailing: Text('$points pts',
                        style: GoogleFonts.nunito(
                            fontWeight: FontWeight.w800,
                            color: const Color(0xFFF77F00))),
                  ),
                );
              },
            ),
    );
  }
}
