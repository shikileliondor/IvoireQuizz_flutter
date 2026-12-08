import 'package:flutter/material.dart';

/// Longueur minimale du mot de passe, partout dans l'app.
const int passwordMinLength = 6;
const String passwordTooShortMessage = '6 caractères minimum';

/// `null` si le mot de passe est accepté.
String? validatePassword(String password) =>
    password.length < passwordMinLength ? passwordTooShortMessage : null;

/// Champ unique de mot de passe avec l'œil pour l'afficher. Pas de champ de
/// confirmation.
class PasswordField extends StatefulWidget {
  const PasswordField({
    super.key,
    required this.controller,
    this.label = 'Mot de passe',
    this.errorText,
    this.enabled = true,
    this.decoration,
  });

  final TextEditingController controller;
  final String label;
  final String? errorText;
  final bool enabled;

  /// Décoration de base (couleurs, bordures) ; l'œil et le texte d'aide
  /// sont ajoutés ici.
  final InputDecoration? decoration;

  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool _visible = false;

  @override
  Widget build(BuildContext context) {
    final InputDecoration base = widget.decoration ??
        InputDecoration(
          labelText: widget.label,
          prefixIcon: const Icon(Icons.lock_outline),
        );
    return TextField(
      controller: widget.controller,
      enabled: widget.enabled,
      obscureText: !_visible,
      autofillHints: const <String>[AutofillHints.newPassword],
      decoration: base.copyWith(
        hintText: base.hintText ?? passwordTooShortMessage,
        errorText: widget.errorText,
        suffixIcon: IconButton(
          tooltip: _visible ? 'Masquer' : 'Afficher',
          onPressed: () => setState(() => _visible = !_visible),
          icon: Icon(
            _visible
                ? Icons.visibility_off_outlined
                : Icons.visibility_outlined,
          ),
        ),
      ),
    );
  }
}
