import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Demande un code défi. Renvoie le code en majuscules, ou `null` si le
/// joueur annule.
Future<String?> showJoinChallengeDialog(BuildContext context) =>
    showDialog<String>(
      context: context,
      builder: (_) => const JoinChallengeDialog(),
    );

/// Saisie du code défi.
///
/// Le contrôleur appartient au dialogue et n'est libéré qu'à la fin de
/// l'animation de fermeture. Le libérer juste après `showDialog` provoquait
/// un écran d'erreur rouge (« TextEditingController was used after being
/// disposed ») au moment de lancer le défi.
class JoinChallengeDialog extends StatefulWidget {
  const JoinChallengeDialog({super.key});

  @override
  State<JoinChallengeDialog> createState() => _JoinChallengeDialogState();
}

class _JoinChallengeDialogState extends State<JoinChallengeDialog> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final String code = _controller.text.trim().toUpperCase();
    if (code.isEmpty) return;
    Navigator.pop(context, code);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Rejoindre un défi'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        textCapitalization: TextCapitalization.characters,
        maxLength: 8,
        inputFormatters: <TextInputFormatter>[
          FilteringTextInputFormatter.deny(RegExp(r'\s')),
        ],
        textInputAction: TextInputAction.go,
        onSubmitted: (_) => _submit(),
        decoration: const InputDecoration(labelText: 'Code du défi'),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Annuler'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Jouer')),
      ],
    );
  }
}
