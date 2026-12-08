import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../core/celebrations/celebrations.dart';
import '../../../core/user/player_name.dart';
import '../../account/guest_account.dart';
import '../data/guest_auth_service.dart';
import '../google_id_token.dart';
import '../welcome_gift.dart';
import '../widgets/password_field.dart';

const Color _orange = Color(0xFFF77F00);
const Color _textDark = Color(0xFF1A1A2E);
const Color _textGray = Color(0xFF6B7280);

/// Pourquoi l'écran s'ouvre : il en adapte le titre.
const String saveReasonFriends = 'friends';

const String saveFriendsMessage =
    'Sauvegarde ton compte pour jouer avec tes amis';
const String saveLeagueMessage = 'Sauvegarde ton compte pour jouer en Ligue';
const String saveProgressMessage =
    'Sauvegarde ta progression et reçois 300 pièces';
const String accountExistsMessage = 'Ce compte existe déjà. Te connecter ? '
    'Ta progression invitée ne sera pas gardée.';

/// Sauvegarde du compte invité : Google d'abord, sinon e-mail et mot de passe.
class SaveAccountScreen extends StatefulWidget {
  const SaveAccountScreen({
    super.key,
    this.reason,
    this.service,
    this.googleIdToken = requestGoogleIdToken,
    this.embedded = false,
    this.footer,
  });

  final String? reason;

  /// Affiché dans un onglet (Amis, Profil) : pas de croix, la barre du bas
  /// reste visible, et l'onglet change seul une fois le compte sauvegardé.
  final bool embedded;

  /// Sous le bouton de sauvegarde (lien « Réglages et aide » du Profil).
  final Widget? footer;
  final GuestAuthService? service;
  final Future<String?> Function() googleIdToken;

  /// Un seul écran ouvert par-dessus l'app à la fois (plusieurs refus `403`
  /// d'affilée). Les onglets ne comptent pas.
  static bool isOpen = false;

  @override
  State<SaveAccountScreen> createState() => _SaveAccountScreenState();
}

class _SaveAccountScreenState extends State<SaveAccountScreen> {
  late final GuestAuthService _service = widget.service ?? GuestAuthService();
  final TextEditingController _email = TextEditingController();
  final TextEditingController _password = TextEditingController();
  final TextEditingController _pseudo = TextEditingController();
  bool _loading = false;
  bool _showEmailForm = false;
  String? _error;
  Map<String, String> _fieldErrors = const <String, String>{};

  @override
  void initState() {
    super.initState();
    if (!widget.embedded) SaveAccountScreen.isOpen = true;
    _prefillPseudo();
  }

  @override
  void dispose() {
    if (!widget.embedded) SaveAccountScreen.isOpen = false;
    _email.dispose();
    _password.dispose();
    _pseudo.dispose();
    super.dispose();
  }

  Future<void> _prefillPseudo() async {
    final Map<String, dynamic>? user = await _service.reloadMe();
    final dynamic pseudo = user?['pseudo'];
    if (!mounted || pseudo is! String || _pseudo.text.isNotEmpty) return;
    _pseudo.text = pseudo;
  }

  void _close() {
    // Dans un onglet, le vrai contenu remplace cet écran tout seul.
    if (widget.embedded) return;
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/home');
    }
  }

  Future<void> _saveWithGoogle() async {
    setState(() {
      _error = null;
      _fieldErrors = const <String, String>{};
    });
    final String? idToken;
    try {
      idToken = await widget.googleIdToken();
    } on PlatformException {
      setState(() => _error = 'Connexion Google impossible, réessaie.');
      return;
    } on GoogleIdTokenMissing {
      setState(() => _error = 'Connexion Google impossible, réessaie.');
      return;
    }
    if (idToken == null || !mounted) return;
    setState(() => _loading = true);
    final SaveAccountResult result = await _service.saveWithGoogle(idToken);
    await _handle(result, googleIdToken: idToken);
  }

  Future<void> _saveWithEmail() async {
    final String email = _email.text.trim();
    final Map<String, String> local = <String, String>{
      if (email.isEmpty) 'email': 'Entre ton adresse e-mail',
      if (validatePassword(_password.text) != null)
        'password': passwordTooShortMessage,
      if (_pseudo.text.trim().isNotEmpty &&
          validatePseudo(_pseudo.text) != null)
        'pseudo': validatePseudo(_pseudo.text)!,
    };
    setState(() {
      _error = null;
      _fieldErrors = local;
    });
    if (local.isNotEmpty) return;
    setState(() => _loading = true);
    final SaveAccountResult result = await _service.saveWithEmail(
      email: email,
      password: _password.text,
      pseudo: _pseudo.text.trim(),
    );
    await _handle(result);
  }

  Future<void> _handle(SaveAccountResult result,
      {String? googleIdToken}) async {
    if (!mounted) return;
    setState(() => _loading = false);
    switch (result.status) {
      case SaveAccountStatus.saved:
        if (result.welcomeCoins > 0) {
          await showWelcomeGiftDialog(
            context,
            result.welcomeCoins,
            title: 'Compte sauvegardé !',
            message: result.welcomeCoins > 1 ? 'pièces' : 'pièce',
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Compte sauvegardé !')),
          );
        }
        if (mounted) _close();
      case SaveAccountStatus.alreadySaved:
        _close();
      case SaveAccountStatus.accountExists:
        await _offerLogin(googleIdToken);
      case SaveAccountStatus.invalid:
        setState(() {
          _fieldErrors = result.fieldErrors;
          if (result.fieldErrors.isEmpty) {
            _error = result.message ?? 'Vérifie les informations saisies.';
          }
        });
      case SaveAccountStatus.googleUnauthorized:
        setState(() => _error = 'Connexion Google impossible, réessaie.');
      case SaveAccountStatus.googleUnavailable:
        setState(() => _error = 'Google est momentanément indisponible.');
      case SaveAccountStatus.offline:
        setState(
            () => _error = 'Connexion requise pour sauvegarder ton compte.');
      case SaveAccountStatus.failed:
        setState(() =>
            _error = result.message ?? 'La sauvegarde a échoué. Réessaie.');
    }
  }

  Future<void> _offerLogin(String? googleIdToken) async {
    final bool? accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        content: const Text(accountExistsMessage),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Annuler'),
          ),
          TextButton(
            key: const Key('account-exists-login'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Me connecter'),
          ),
        ],
      ),
    );
    if (accepted != true || !mounted) return;

    if (googleIdToken == null) {
      final String email = Uri.encodeQueryComponent(_email.text.trim());
      context.go('/auth?mode=login&email=$email');
      return;
    }
    setState(() => _loading = true);
    bool connected = false;
    try {
      connected = await _service.loginWithGoogle(googleIdToken);
    } catch (_) {
      connected = false;
    }
    if (!mounted) return;
    if (connected) {
      context.go('/home');
    } else {
      setState(() {
        _loading = false;
        _error = 'Connexion Google impossible, réessaie.';
      });
    }
  }

  InputDecoration _decoration(String label, IconData icon, {String? error}) =>
      InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon),
        errorText: error,
        filled: true,
        fillColor: const Color(0xFFF8F9FA),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
      );

  @override
  Widget build(BuildContext context) {
    final String headline = switch (widget.reason) {
      saveReasonFriends => saveFriendsMessage,
      'league' => saveLeagueMessage,
      _ => saveProgressMessage,
    };
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: widget.embedded
          ? null
          : AppBar(
              backgroundColor: Colors.white,
              elevation: 0,
              leading: IconButton(
                tooltip: 'Fermer',
                icon: const Icon(Icons.close_rounded),
                onPressed: _loading ? null : _close,
              ),
            ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(24, widget.embedded ? 24 : 0, 24, 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  const Icon(Icons.cloud_done_rounded,
                      color: _orange, size: 44),
                  const SizedBox(height: 8),
                  Text(
                    headline,
                    textAlign: TextAlign.center,
                    style: GoogleFonts.nunito(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: _textDark,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Garde tes pièces, même si tu changes de téléphone.',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.nunito(fontSize: 14, color: _textGray),
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    height: 52,
                    child: ElevatedButton.icon(
                      key: const Key('save-google'),
                      onPressed: _loading ? null : _saveWithGoogle,
                      icon: const Icon(Icons.g_mobiledata,
                          size: 30, color: Colors.white),
                      label: Text(
                        'Continuer avec Google',
                        style: GoogleFonts.nunito(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _orange,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                    ),
                  ),
                  // Le formulaire e-mail reste replié tant qu'on ne le
                  // demande pas : l'écran reste léger.
                  if (!_showEmailForm)
                    TextButton(
                      key: const Key('save-with-email'),
                      onPressed: _loading
                          ? null
                          : () => setState(() => _showEmailForm = true),
                      style: TextButton.styleFrom(foregroundColor: _textGray),
                      child: const Text('Continuer avec mon e-mail'),
                    )
                  else ...<Widget>[
                    const SizedBox(height: 20),
                    TextField(
                      key: const Key('save-email'),
                      controller: _email,
                      enabled: !_loading,
                      keyboardType: TextInputType.emailAddress,
                      autofillHints: const <String>[AutofillHints.email],
                      decoration: _decoration('E-mail', Icons.email_outlined,
                          error: _fieldErrors['email']),
                    ),
                    const SizedBox(height: 12),
                    PasswordField(
                      key: const Key('save-password'),
                      controller: _password,
                      enabled: !_loading,
                      errorText: _fieldErrors['password'],
                      decoration:
                          _decoration('Mot de passe', Icons.lock_outline),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      key: const Key('save-pseudo'),
                      controller: _pseudo,
                      enabled: !_loading,
                      inputFormatters: <TextInputFormatter>[
                        FilteringTextInputFormatter.deny(RegExp(r'\s')),
                        LengthLimitingTextInputFormatter(pseudoMaxLength),
                      ],
                      decoration: _decoration(
                        'Pseudo (facultatif)',
                        Icons.person_outline,
                        error: _fieldErrors['pseudo'],
                      ),
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      height: 52,
                      child: OutlinedButton(
                        key: const Key('save-submit'),
                        onPressed: _loading ? null : _saveWithEmail,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: _orange,
                          side: const BorderSide(color: _orange, width: 1.5),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        child: Text(
                          'Sauvegarder avec mon e-mail',
                          style: GoogleFonts.nunito(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                  if (_loading) ...<Widget>[
                    const SizedBox(height: 16),
                    const Center(
                      child: CircularProgressIndicator(color: _orange),
                    ),
                  ],
                  if (_error != null) ...<Widget>[
                    const SizedBox(height: 12),
                    Text(
                      _error!,
                      key: const Key('save-error'),
                      textAlign: TextAlign.center,
                      style: GoogleFonts.nunito(
                        color: const Color(0xFFEF4444),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                  if (widget.footer != null) ...<Widget>[
                    const SizedBox(height: 16),
                    widget.footer!,
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Rappel discret après une partie : jamais bloquant, « Plus tard » le ferme.
Future<void> showSaveReminderSheet(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                saveProgressMessage,
                textAlign: TextAlign.center,
                style: GoogleFonts.nunito(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: _textDark,
                ),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                key: const Key('reminder-save'),
                onPressed: () {
                  Navigator.of(sheetContext).pop();
                  context.push('/save-account');
                },
                style: ElevatedButton.styleFrom(backgroundColor: _orange),
                child: const Text(
                  'Sauvegarder',
                  style: TextStyle(color: Colors.white),
                ),
              ),
              TextButton(
                onPressed: () => Navigator.of(sheetContext).pop(),
                child: const Text('Plus tard'),
              ),
            ],
          ),
        ),
      ),
    );

/// Fin de partie : compte la partie et propose la sauvegarde si un rappel
/// est dû (voir [SaveReminder]).
class GuestSaveReminderTrigger extends StatefulWidget {
  const GuestSaveReminderTrigger({
    super.key,
    required this.campaignWon,
    required this.child,
  });

  final bool campaignWon;
  final Widget child;

  @override
  State<GuestSaveReminderTrigger> createState() =>
      _GuestSaveReminderTriggerState();
}

class _GuestSaveReminderTriggerState extends State<GuestSaveReminderTrigger> {
  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    final bool show =
        await SaveReminder.onGameFinished(campaignWon: widget.campaignWon);
    if (!show || !mounted) return;
    // Laisse le temps de voir le score avant le rappel.
    await Future<void>.delayed(const Duration(seconds: 2));
    // Les félicitations passent d'abord.
    await Celebrations.idle();
    if (mounted) await showSaveReminderSheet(context);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Onglet réservé aux comptes sauvegardés : tant que le joueur est invité,
/// l'écran de sauvegarde remplace le contenu de l'onglet.
class GuestTabGate extends StatelessWidget {
  const GuestTabGate({
    super.key,
    required this.child,
    this.reason,
    this.footer,
    this.service,
  });

  final Widget child;
  final String? reason;
  final Widget? footer;
  final GuestAuthService? service;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
        valueListenable: GuestAccount.isGuest,
        builder: (context, isGuest, _) => isGuest
            ? SaveAccountScreen(
                embedded: true,
                reason: reason,
                footer: footer,
                service: service,
              )
            : child,
      );
}
