import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/config/api_config.dart';

const forgotPasswordNeutralMessage =
    'Si cette adresse existe, un lien de réinitialisation sera envoyé.';

typedef ForgotPasswordRequest = Future<void> Function(String email);

class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key, this.request});

  final ForgotPasswordRequest? request;

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _email = TextEditingController();
  bool _loading = false;
  String? _message;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final email = _email.text.trim();
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      setState(() => _error = 'Saisissez une adresse email valide.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
      _message = null;
    });
    try {
      if (widget.request != null) {
        await widget.request!(email);
      } else {
        await ApiConfig.createDio().post<void>(
          '/v1/auth/forgot-password',
          data: <String, String>{'email': email},
        );
      }
    } catch (_) {
      // La réponse reste volontairement identique pour ne pas révéler
      // l'existence d'un compte, y compris lors d'une erreur réseau.
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
          _message = forgotPasswordNeutralMessage;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Mot de passe oublié')),
        body: ListView(
          padding: const EdgeInsets.all(24),
          children: <Widget>[
            const Icon(Icons.mark_email_read_outlined,
                size: 72, color: Color(0xFFF77F00)),
            const SizedBox(height: 24),
            const Text(
              'Indiquez votre adresse email pour recevoir un lien sécurisé.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            TextField(
              key: const Key('forgot-email'),
              controller: _email,
              enabled: !_loading,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const <String>[AutofillHints.email],
              decoration: InputDecoration(
                labelText: 'Adresse email',
                prefixIcon: const Icon(Icons.email_outlined),
                errorText: _error,
              ),
              onSubmitted: (_) => _loading ? null : _submit(),
            ),
            const SizedBox(height: 20),
            if (_message != null)
              Semantics(
                liveRegion: true,
                child: Text(_message!, key: const Key('forgot-message')),
              ),
            const SizedBox(height: 20),
            FilledButton(
              key: const Key('forgot-submit'),
              onPressed: _loading ? null : _submit,
              child: _loading
                  ? const SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Envoyer le lien'),
            ),
            TextButton(
              onPressed: () => context.go('/auth'),
              child: const Text('Revenir à la connexion'),
            ),
          ],
        ),
      );
}
