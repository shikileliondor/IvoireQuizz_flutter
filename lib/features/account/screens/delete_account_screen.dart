import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:go_router/go_router.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../../../core/config/api_config.dart';
import '../../../core/legal/legal_links.dart';
import '../../../core/notifications/push_notifications.dart';
import '../../../core/theme/app_theme.dart';
import '../account_session.dart';

/// Mot à taper pour confirmer, comparé tel quel, majuscules comprises.
const String deletionConfirmationWord = 'SUPPRIMER';

const String _genericError =
    'La suppression a échoué. Vérifiez votre connexion puis réessayez.';

/// Suppression définitive du compte (`DELETE /v1/account`), exigée par
/// Google Play. Les comptes Google n'ont pas de mot de passe connu du joueur :
/// ils passent par le support.
class DeleteAccountScreen extends StatefulWidget {
  const DeleteAccountScreen({super.key, this.createDio = ApiConfig.createDio});

  /// Client de l'API, remplacé dans les tests.
  final Dio Function({String? authToken}) createDio;

  @override
  State<DeleteAccountScreen> createState() => _DeleteAccountScreenState();
}

class _DeleteAccountScreenState extends State<DeleteAccountScreen> {
  static const FlutterSecureStorage _storage = FlutterSecureStorage();

  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _confirmationController = TextEditingController();
  bool _passwordVisible = false;
  bool _loadingMethod = true;
  AuthMethod? _method;
  // Session ouverte avant l'enregistrement de la méthode : le joueur indique
  // lui-même qu'il se connecte avec Google.
  bool _showGoogleHelp = false;
  bool _submitting = false;
  String? _passwordError;
  String? _confirmationError;
  String? _generalError;

  @override
  void initState() {
    super.initState();
    _passwordController.addListener(() => setState(() {
          _passwordError = null;
        }));
    _confirmationController.addListener(() => setState(() {
          _confirmationError = null;
        }));
    _loadMethod();
  }

  @override
  void dispose() {
    _passwordController.dispose();
    _confirmationController.dispose();
    super.dispose();
  }

  Future<void> _loadMethod() async {
    final AuthMethod? method = await AccountSession.readAuthMethod();
    if (!mounted) return;
    setState(() {
      _method = method;
      _loadingMethod = false;
    });
  }

  bool get _usesGoogle => _method == AuthMethod.google || _showGoogleHelp;

  bool get _canSubmit =>
      !_submitting &&
      _passwordController.text.isNotEmpty &&
      _confirmationController.text == deletionConfirmationWord;

  Future<void> _deleteAccount() async {
    final GoRouter router = GoRouter.of(context);
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    setState(() {
      _submitting = true;
      _passwordError = null;
      _confirmationError = null;
      _generalError = null;
    });

    try {
      final String? token = await _storage.read(key: 'auth_token');
      if (token == null || token.isEmpty) {
        await _onSessionExpired(router, messenger);
        return;
      }
      // Dio envoie le corps d'une requête DELETE quand il est passé dans `data`.
      final Response<dynamic> response =
          await widget.createDio(authToken: token).delete<dynamic>(
        '/v1/account',
        data: <String, String>{
          'current_password': _passwordController.text,
          'confirmation': _confirmationController.text,
        },
      );
      final dynamic body = response.data;
      if (body is Map && body['success'] == false) {
        _showError(_messageOf(body) ?? _genericError);
        return;
      }
      await _onAccountDeleted(router, messenger);
    } on DioException catch (error) {
      final dynamic body = error.response?.data;
      switch (error.response?.statusCode) {
        case 401:
          await _onSessionExpired(router, messenger);
        case 422:
          _showValidationErrors(body);
        case 429:
          _showError(_messageOf(body) ??
              'Trop de tentatives. Réessayez dans une minute.');
        default:
          _showError(_genericError);
      }
    } catch (error) {
      debugPrint('[Compte] suppression impossible : $error');
      _showError(_genericError);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  /// Le serveur a révoqué le jeton et retiré les appareils : ni
  /// `/auth/logout` ni `DELETE /v1/devices`, qui répondraient 401.
  Future<void> _onAccountDeleted(
    GoRouter router,
    ScaffoldMessengerState messenger,
  ) async {
    final AuthMethod? method = _method;
    await AccountSession.clearLocalData();
    await PushNotifications.forgetDevice();
    if (method != AuthMethod.password) {
      try {
        await GoogleSignIn().signOut();
      } catch (error) {
        debugPrint('[Compte] déconnexion Google impossible : $error');
      }
    }
    router.go('/auth');
    messenger.showSnackBar(
      const SnackBar(content: Text('Votre compte a été supprimé.')),
    );
  }

  Future<void> _onSessionExpired(
    GoRouter router,
    ScaffoldMessengerState messenger,
  ) async {
    await AccountSession.clearCredentials();
    router.go('/auth');
    messenger.showSnackBar(
      const SnackBar(
        content: Text('Votre session a expiré. Reconnectez-vous.'),
      ),
    );
  }

  /// Réponse 422 de Laravel : premier message de chaque champ, sous ce champ.
  void _showValidationErrors(dynamic body) {
    final dynamic errors = body is Map ? body['errors'] : null;
    String? firstError(String field) {
      final dynamic messages = errors is Map ? errors[field] : null;
      if (messages is List && messages.isNotEmpty) {
        return messages.first.toString();
      }
      return messages is String ? messages : null;
    }

    if (!mounted) return;
    setState(() {
      _passwordError = firstError('current_password');
      _confirmationError = firstError('confirmation');
      if (_passwordError == null && _confirmationError == null) {
        _generalError = _messageOf(body) ?? _genericError;
      }
    });
  }

  void _showError(String message) {
    if (mounted) setState(() => _generalError = message);
  }

  String? _messageOf(dynamic body) {
    final dynamic message = body is Map ? body['message'] : null;
    return message is String && message.trim().isNotEmpty ? message : null;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(title: const Text('Supprimer mon compte')),
      body: SafeArea(
        child: _loadingMethod
            ? const Center(
                child: CircularProgressIndicator(color: AppColors.orange),
              )
            : SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    _buildExplanation(context),
                    const SizedBox(height: 24),
                    if (_usesGoogle)
                      _buildGoogleHelp(context)
                    else
                      _buildPasswordForm(context),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _buildExplanation(BuildContext context) {
    final TextStyle? body = Theme.of(context)
        .textTheme
        .bodyMedium
        ?.copyWith(color: AppColors.textDark, height: 1.5);
    const TextStyle bold = TextStyle(fontWeight: FontWeight.w800);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFFFEBEB),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: AppColors.incorrect.withValues(alpha: 0.35),
        ),
      ),
      child: Text.rich(
        const TextSpan(
          children: <InlineSpan>[
            TextSpan(text: 'Ce qui est supprimé : ', style: bold),
            TextSpan(
              text: 'nom, pseudo, e-mail, téléphone, mot de passe, avatar, '
                  'ville, biographie, connexions sur tous vos appareils et '
                  'notifications.\n\n',
            ),
            TextSpan(
              text: 'Ce qui est conservé, sous forme anonyme : ',
              style: bold,
            ),
            TextSpan(
              text: "l'historique des parties et les scores, détachés de "
                  'votre identité.\n\n',
            ),
            TextSpan(
              text: 'Cette action est immédiate et définitive.',
              style: bold,
            ),
          ],
        ),
        style: body,
      ),
    );
  }

  Widget _buildPasswordForm(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        TextField(
          key: const Key('delete-password'),
          controller: _passwordController,
          enabled: !_submitting,
          obscureText: !_passwordVisible,
          autofillHints: const <String>[AutofillHints.password],
          decoration: InputDecoration(
            labelText: 'Mot de passe',
            errorText: _passwordError,
            errorMaxLines: 3,
            suffixIcon: IconButton(
              tooltip: _passwordVisible
                  ? 'Masquer le mot de passe'
                  : 'Afficher le mot de passe',
              icon: Icon(
                _passwordVisible
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
              ),
              onPressed: () =>
                  setState(() => _passwordVisible = !_passwordVisible),
            ),
          ),
        ),
        const SizedBox(height: 16),
        TextField(
          key: const Key('delete-confirmation'),
          controller: _confirmationController,
          enabled: !_submitting,
          autocorrect: false,
          enableSuggestions: false,
          textCapitalization: TextCapitalization.characters,
          decoration: InputDecoration(
            labelText: 'Tapez $deletionConfirmationWord pour confirmer',
            errorText: _confirmationError,
            errorMaxLines: 3,
          ),
        ),
        if (_generalError != null) ...<Widget>[
          const SizedBox(height: 16),
          _ErrorBox(message: _generalError!),
        ],
        const SizedBox(height: 24),
        SizedBox(
          height: 56,
          child: FilledButton(
            onPressed: _canSubmit ? _deleteAccount : null,
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.incorrect,
              foregroundColor: Colors.white,
              disabledBackgroundColor:
                  AppColors.incorrect.withValues(alpha: 0.35),
              disabledForegroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            child: _submitting
                ? const SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(
                      color: Colors.white,
                      strokeWidth: 2.5,
                    ),
                  )
                : const Text(
                    'Supprimer définitivement mon compte',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
          ),
        ),
        if (_method == null) ...<Widget>[
          const SizedBox(height: 8),
          TextButton(
            onPressed: _submitting
                ? null
                : () => setState(() => _showGoogleHelp = true),
            child: const Text('Mon compte utilise la connexion Google'),
          ),
        ],
      ],
    );
  }

  Widget _buildGoogleHelp(BuildContext context) {
    const String email = LegalLinks.supportEmail;
    final String message = email.isEmpty
        ? 'Votre compte utilise la connexion Google. Pour le supprimer, '
            'suivez la procédure officielle disponible sur notre site.'
        : 'Votre compte utilise la connexion Google. Pour le supprimer, '
            "écrivez-nous à $email depuis l'adresse e-mail de votre compte.";
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(
          message,
          style: Theme.of(context)
              .textTheme
              .bodyLarge
              ?.copyWith(color: AppColors.textDark, height: 1.5),
        ),
        const SizedBox(height: 20),
        if (email.isNotEmpty) ...<Widget>[
          SizedBox(
            height: 52,
            child: FilledButton.icon(
              onPressed: () => openExternalLink(
                context,
                LegalLinks.supportMail('Suppression de mon compte'),
              ),
              icon: const Icon(Icons.mail_outline_rounded),
              label: const Text('Écrire au support'),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.orange,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],
        OutlinedButton.icon(
          onPressed: () =>
              openExternalLink(context, LegalLinks.accountDeletion),
          icon: const Icon(Icons.open_in_new_rounded),
          label: const Text('Voir la procédure sur le site'),
        ),
        if (_method == null) ...<Widget>[
          const SizedBox(height: 8),
          TextButton(
            onPressed: () => setState(() => _showGoogleHelp = false),
            child: const Text('Mon compte utilise un mot de passe'),
          ),
        ],
      ],
    );
  }
}

class _ErrorBox extends StatelessWidget {
  const _ErrorBox({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFEBEB),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.incorrect),
      ),
      child: Row(
        children: <Widget>[
          const Icon(Icons.error_outline, color: AppColors.incorrect, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: Theme.of(context)
                  .textTheme
                  .bodyMedium
                  ?.copyWith(color: AppColors.incorrect),
            ),
          ),
        ],
      ),
    );
  }
}
