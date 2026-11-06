import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:go_router/go_router.dart';

import '../../../core/config/api_config.dart';

typedef ResetPasswordRequest = Future<void> Function({
  required String email,
  required String token,
  required String password,
});

String? validateResetPasswords(String password, String confirmation) {
  if (password.length < 8) {
    return 'Le mot de passe doit contenir au moins 8 caractères.';
  }
  if (password != confirmation) {
    return 'Les mots de passe ne correspondent pas.';
  }
  return null;
}

class ResetPasswordScreen extends StatefulWidget {
  const ResetPasswordScreen({
    required this.email,
    required this.token,
    super.key,
    this.request,
    this.storage = const FlutterSecureStorage(),
  });

  final String email;
  final String token;
  final ResetPasswordRequest? request;
  final FlutterSecureStorage storage;

  @override
  State<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends State<ResetPasswordScreen> {
  final _password = TextEditingController();
  final _confirmation = TextEditingController();
  bool _passwordVisible = false;
  bool _confirmationVisible = false;
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final validation =
        validateResetPasswords(_password.text, _confirmation.text);
    if (validation != null) {
      setState(() => _error = validation);
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      if (widget.request != null) {
        await widget.request!(
          email: widget.email,
          token: widget.token,
          password: _password.text,
        );
      } else {
        await ApiConfig.createDio().post<void>(
          '/v1/auth/reset-password',
          data: <String, String>{
            'email': widget.email,
            'token': widget.token,
            'password': _password.text,
            'password_confirmation': _confirmation.text,
          },
        );
      }
      await widget.storage.delete(key: 'auth_token');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Mot de passe réinitialisé')),
      );
      context.go('/auth');
    } on DioException {
      if (mounted) {
        setState(() => _error =
            'Ce lien est invalide ou expiré. Demandez un nouveau lien.');
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error =
            'Ce lien est invalide ou expiré. Demandez un nouveau lien.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Widget _passwordField({
    required Key key,
    required TextEditingController controller,
    required String label,
    required bool visible,
    required VoidCallback toggle,
  }) =>
      TextField(
        key: key,
        controller: controller,
        enabled: !_loading,
        obscureText: !visible,
        autofillHints: const <String>[AutofillHints.newPassword],
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: const Icon(Icons.lock_outline),
          suffixIcon: IconButton(
            onPressed: toggle,
            icon: Icon(visible ? Icons.visibility_off : Icons.visibility),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Nouveau mot de passe')),
        body: ListView(
          padding: const EdgeInsets.all(24),
          children: <Widget>[
            TextFormField(
              initialValue: widget.email,
              readOnly: true,
              decoration: const InputDecoration(
                labelText: 'Adresse email',
                prefixIcon: Icon(Icons.email_outlined),
              ),
            ),
            const SizedBox(height: 16),
            _passwordField(
              key: const Key('reset-password'),
              controller: _password,
              label: 'Nouveau mot de passe',
              visible: _passwordVisible,
              toggle: () =>
                  setState(() => _passwordVisible = !_passwordVisible),
            ),
            const SizedBox(height: 16),
            _passwordField(
              key: const Key('reset-confirmation'),
              controller: _confirmation,
              label: 'Confirmer le mot de passe',
              visible: _confirmationVisible,
              toggle: () => setState(
                () => _confirmationVisible = !_confirmationVisible,
              ),
            ),
            if (_error != null) ...<Widget>[
              const SizedBox(height: 12),
              Text(_error!,
                  key: const Key('reset-error'),
                  style: const TextStyle(color: Colors.red)),
            ],
            const SizedBox(height: 24),
            FilledButton(
              key: const Key('reset-submit'),
              onPressed: _loading ? null : _submit,
              child: _loading
                  ? const SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Réinitialiser le mot de passe'),
            ),
            TextButton(
              onPressed: _loading ? null : () => context.go('/forgot-password'),
              child: const Text('Demander un nouveau lien'),
            ),
          ],
        ),
      );
}
