import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:go_router/go_router.dart';

import '../../../core/config/api_config.dart';

const verificationResendNeutralMessage =
    'Si cette adresse existe et reste à vérifier, un email sera envoyé.';

typedef VerifyEmailRequest = Future<void> Function(Uri url);
typedef ResendVerificationRequest = Future<void> Function(String email);

class VerifyEmailScreen extends StatefulWidget {
  const VerifyEmailScreen({
    required this.url,
    super.key,
    this.verify,
    this.resend,
    this.storage = const FlutterSecureStorage(),
  });

  final Uri url;
  final VerifyEmailRequest? verify;
  final ResendVerificationRequest? resend;
  final FlutterSecureStorage storage;

  @override
  State<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends State<VerifyEmailScreen> {
  bool _loading = true;
  bool _success = false;
  bool _resending = false;
  String? _message;
  final _email = TextEditingController();

  @override
  void initState() {
    super.initState();
    _verify();
  }

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    setState(() {
      _loading = true;
      _message = null;
    });
    try {
      if (widget.verify != null) {
        await widget.verify!(widget.url);
      } else {
        // L'URL signée doit être appelée telle quelle, sans reconstruction.
        await Dio().getUri<dynamic>(
          widget.url,
          options: Options(
            responseType: ResponseType.plain,
            headers: const <String, String>{
              'Accept': 'application/json, text/html',
            },
            validateStatus: (status) => status != null && status < 400,
          ),
        );
      }
      if (!mounted) return;
      setState(() {
        _success = true;
        _message = 'Adresse email confirmée.';
      });
      if (widget.verify == null) {
        await _refreshProfileIfAuthenticated();
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _success = false;
          _message = 'Ce lien de vérification est invalide ou expiré.';
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _refreshProfileIfAuthenticated() async {
    final token = await widget.storage.read(key: 'auth_token');
    if (token == null || token.isEmpty) return;
    try {
      await ApiConfig.createDio(authToken: token).get<dynamic>('/v1/me');
    } catch (_) {
      // La confirmation reste acquise même si le rafraîchissement échoue.
    }
  }

  Future<void> _resend() async {
    final email = _email.text.trim();
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      setState(() => _message = 'Saisissez une adresse email valide.');
      return;
    }
    setState(() => _resending = true);
    try {
      if (widget.resend != null) {
        await widget.resend!(email);
      } else {
        await ApiConfig.createDio().post<void>(
          '/v1/auth/email/verification-notification',
          data: <String, String>{'email': email},
        );
      }
    } catch (_) {
      // Message identique pour toute issue afin d'éviter l'énumération.
    } finally {
      if (mounted) {
        setState(() {
          _resending = false;
          _message = verificationResendNeutralMessage;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Vérification de l’email')),
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                if (_loading)
                  const CircularProgressIndicator(key: Key('verify-loading'))
                else
                  Icon(
                    _success ? Icons.verified_rounded : Icons.link_off_rounded,
                    key: Key(_success ? 'verify-success' : 'verify-error'),
                    size: 80,
                    color: _success ? Colors.green : Colors.red,
                  ),
                const SizedBox(height: 20),
                if (_message != null)
                  Text(_message!,
                      key: const Key('verify-message'),
                      textAlign: TextAlign.center),
                if (!_loading && !_success) ...<Widget>[
                  const SizedBox(height: 20),
                  TextField(
                    key: const Key('verify-email'),
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    decoration:
                        const InputDecoration(labelText: 'Adresse email'),
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    key: const Key('verify-resend'),
                    onPressed: _resending ? null : _resend,
                    child: Text(_resending ? 'Envoi…' : 'Renvoyer l’email'),
                  ),
                ],
                if (!_loading && _success) ...<Widget>[
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: () => context.go('/home'),
                    child: const Text('Revenir à l’accueil'),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
}
