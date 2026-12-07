import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../../../core/config/api_config.dart';
import '../../../core/notifications/push_notifications.dart';
import '../../../core/user/player_name.dart';
import '../../account/account_session.dart';
import '../welcome_gift.dart';
import '../widgets/legal_consent_text.dart';

class AuthScreen extends StatefulWidget {
  final bool showLogin;
  const AuthScreen({super.key, this.showLogin = true});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  static const _storage = FlutterSecureStorage();
  bool _isLoading = false;
  String? _errorMessage;

  // Register controllers
  final _nameController = TextEditingController();
  final _registerEmailController = TextEditingController();
  final _registerPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  bool _registerPasswordVisible = false;
  bool _confirmPasswordVisible = false;

  // Login controllers
  final _loginEmailController = TextEditingController();
  final _loginPasswordController = TextEditingController();
  bool _loginPasswordVisible = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 2,
      vsync: this,
      initialIndex: widget.showLogin ? 1 : 0,
    );
    _tabController.addListener(() {
      setState(() => _errorMessage = null);
    });
  }

  @override
  void didUpdateWidget(AuthScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.showLogin != widget.showLogin) {
      _tabController.index = widget.showLogin ? 1 : 0;
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    _nameController.dispose();
    _registerEmailController.dispose();
    _registerPasswordController.dispose();
    _confirmPasswordController.dispose();
    _loginEmailController.dispose();
    _loginPasswordController.dispose();
    super.dispose();
  }

  Dio _createDio() => ApiConfig.createDio();

  static const String _configuredGoogleWebClientId = String.fromEnvironment(
    'GOOGLE_WEB_CLIENT_ID',
    defaultValue:
        '121288560456-jj4rih1vl48d655tklm6n30o0g17d5f7.apps.googleusercontent.com',
  );

  static String? get _googleWebClientId =>
      _configuredGoogleWebClientId.trim().isEmpty
          ? null
          : _configuredGoogleWebClientId.trim();

  static const String _missingGoogleIdTokenMessage =
      'Impossible de récupérer le token Google. '
      'Configurez GOOGLE_WEB_CLIENT_ID avec l’ID client Web OAuth Google.';

  String _googlePlatformErrorMessage(PlatformException error) {
    // Le message contient le code Google (« ApiException: 10 » = package ou
    // SHA-1 non déclaré, 12500 = écran de consentement…). Muet en release.
    debugPrint('[GoogleSignIn] ${error.code} : ${error.message}');
    if (error.code == 'sign_in_failed') {
      return 'Google Sign In a échoué. Vérifiez l’ID client Web OAuth, '
          'le nom du package Android et le SHA-1/SHA-256 configurés '
          'dans Google Cloud.';
    }

    if (error.code == 'network_error') {
      return 'Connexion Google impossible. Vérifiez votre connexion internet '
          'puis réessayez.';
    }

    return error.message?.isNotEmpty == true
        ? 'Erreur Google Sign In : ${error.message}'
        : 'Erreur Google Sign In (${error.code})';
  }

  Future<void> _register() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final String? pseudoError = validatePseudo(_nameController.text);
    if (pseudoError != null) {
      setState(() {
        _errorMessage = pseudoError;
        _isLoading = false;
      });
      return;
    }
    if (_registerEmailController.text.trim().isEmpty) {
      setState(() {
        _errorMessage = 'Veuillez entrer votre email';
        _isLoading = false;
      });
      return;
    }
    if (_registerPasswordController.text.length < 8) {
      setState(() {
        _errorMessage = 'Le mot de passe doit contenir au moins 8 caractères';
        _isLoading = false;
      });
      return;
    }
    if (_registerPasswordController.text != _confirmPasswordController.text) {
      setState(() {
        _errorMessage = 'Les mots de passe ne correspondent pas';
        _isLoading = false;
      });
      return;
    }

    try {
      final dio = _createDio();
      final response = await dio.post(
        '/auth/register',
        data: {
          'pseudo': _nameController.text.trim(),
          'name': _nameController.text.trim(),
          'email': _registerEmailController.text.trim(),
          'password': _registerPasswordController.text,
          'password_confirmation': _confirmPasswordController.text,
        },
      );

      if (response.statusCode == 201) {
        final token = response.data['data']['token'];
        await _storage.write(key: 'auth_token', value: token);
        await AccountSession.saveAuthMethod(AuthMethod.password);
        WelcomeGift.offerFromRegister(response.data);
        unawaited(PushNotifications.registerDevice());
        if (mounted) context.go('/home');
      }
    } on DioException catch (e) {
      String message = 'Une erreur est survenue';
      if (e.response?.data?['message'] != null) {
        message = e.response!.data['message'];
      }
      if (e.response?.data?['errors'] != null) {
        final errors = e.response!.data['errors'] as Map<String, dynamic>;
        message = (errors.values.first as List).first;
      }
      setState(() => _errorMessage = message);
    } finally {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _login() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    if (_loginEmailController.text.trim().isEmpty) {
      setState(() {
        _errorMessage = 'Veuillez entrer votre email';
        _isLoading = false;
      });
      return;
    }
    if (_loginPasswordController.text.isEmpty) {
      setState(() {
        _errorMessage = 'Veuillez entrer votre mot de passe';
        _isLoading = false;
      });
      return;
    }

    try {
      final dio = _createDio();
      final response = await dio.post(
        '/auth/login',
        data: {
          'email': _loginEmailController.text.trim(),
          'password': _loginPasswordController.text,
        },
      );

      if (response.statusCode == 200) {
        final token = response.data['data']['token'];
        await _storage.write(key: 'auth_token', value: token);
        await AccountSession.saveAuthMethod(AuthMethod.password);
        unawaited(PushNotifications.registerDevice());
        if (mounted) context.go('/home');
      }
    } on DioException catch (e) {
      String message = 'Email ou mot de passe incorrect';
      if (e.response?.data?['message'] != null) {
        message = e.response!.data['message'];
      }
      setState(() => _errorMessage = message);
    } finally {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _signInWithGoogle() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final String? webClientId = _googleWebClientId;
      if (webClientId == null) {
        setState(() {
          _errorMessage = 'Google Sign-In n’est pas configuré. Relancez '
              'l’application avec GOOGLE_WEB_CLIENT_ID défini sur votre ID '
              'client Web OAuth.';
        });
        return;
      }

      final googleSignIn = GoogleSignIn(
        scopes: const <String>['email', 'profile'],
        serverClientId: webClientId,
      );
      // Clear the cached Google account so the user can choose an account
      // instead of silently reusing the previously selected one.
      await googleSignIn.signOut();
      final account = await googleSignIn.signIn();
      if (account == null) return;

      final auth = await account.authentication;
      final String? idToken = auth.idToken;
      if (idToken == null || idToken.isEmpty) {
        setState(() => _errorMessage = _missingGoogleIdTokenMessage);
        return;
      }

      final response = await _createDio().post<dynamic>(
        '${ApiConfig.baseUrl.replaceFirst(RegExp(r"/+$"), '')}/api/v1/auth/google',
        data: <String, String>{'id_token': idToken},
        options: Options(
          headers: const <String, String>{
            'Accept': 'application/json',
            'Content-Type': 'application/json',
          },
        ),
      );

      final dynamic responseData = response.data;
      final dynamic data = responseData is Map ? responseData['data'] : null;
      final dynamic token = data is Map ? data['token'] : null;
      final dynamic tokenType = data is Map ? data['token_type'] : null;
      if (response.statusCode != 200 ||
          responseData is! Map ||
          responseData['success'] != true ||
          token is! String ||
          token.isEmpty ||
          tokenType is! String ||
          tokenType.toLowerCase() != 'bearer') {
        setState(() => _errorMessage =
            'La réponse du serveur est invalide. Réessayez plus tard.');
        return;
      }

      await _storage.write(key: 'auth_token', value: token);
      await AccountSession.saveAuthMethod(AuthMethod.google);
      WelcomeGift.offerFromGoogle(responseData);
      unawaited(PushNotifications.registerDevice());
      if (mounted) context.go('/home');
    } on DioException catch (e) {
      setState(() => _errorMessage = _googleApiErrorMessage(e));
    } on PlatformException catch (e) {
      setState(() => _errorMessage = _googlePlatformErrorMessage(e));
    } catch (_) {
      setState(() => _errorMessage = 'Erreur Google Sign-In inattendue.');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  String _googleApiErrorMessage(DioException error) {
    final int? statusCode = error.response?.statusCode;
    final dynamic responseData = error.response?.data;
    final dynamic serverMessage =
        responseData is Map ? responseData['message'] : null;

    if (serverMessage is String && serverMessage.trim().isNotEmpty) {
      return serverMessage;
    }
    if (statusCode == 401 || statusCode == 422) {
      return 'Google n’a pas pu authentifier ce compte. Vérifiez la '
          'configuration OAuth puis réessayez.';
    }
    if (statusCode == 403) {
      return 'Ce compte Google n’est pas autorisé à se connecter.';
    }
    if (statusCode != null && statusCode >= 500) {
      return 'Le service de connexion est temporairement indisponible.';
    }
    if (error.type == DioExceptionType.connectionTimeout ||
        error.type == DioExceptionType.receiveTimeout ||
        error.type == DioExceptionType.sendTimeout ||
        error.type == DioExceptionType.connectionError) {
      return 'Impossible de joindre le serveur. Vérifiez votre connexion '
          'internet puis réessayez.';
    }
    return 'La connexion à IvoireQuizz a échoué. Réessayez.';
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, _) {
        final size = MediaQuery.sizeOf(context);
        final compact = size.height < 700 || size.width < 360;
        final horizontalPadding = size.width < 360 ? 16.0 : 24.0;
        final logoSize = compact ? 64.0 : 80.0;
        return Scaffold(
          backgroundColor: Colors.white,
          body: Stack(
            children: [
              CustomPaint(
                painter: const _KentePatternPainter(),
                child: const SizedBox.expand(),
              ),
              SafeArea(
                child: LayoutBuilder(
                  builder: (context, constraints) => SingleChildScrollView(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: EdgeInsets.fromLTRB(
                      horizontalPadding,
                      compact ? 16 : 32,
                      horizontalPadding,
                      24,
                    ),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: 480,
                          minHeight:
                              (constraints.maxHeight - (compact ? 40 : 56))
                                  .clamp(0, double.infinity)
                                  .toDouble(),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Wrap(
                              alignment: WrapAlignment.center,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 12,
                              runSpacing: 8,
                              children: [
                                Container(
                                  width: logoSize,
                                  height: logoSize,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFF77F00),
                                    borderRadius: const BorderRadius.all(
                                      Radius.circular(14),
                                    ),
                                  ),
                                  child: ClipRRect(
                                    borderRadius: const BorderRadius.all(
                                      Radius.circular(14),
                                    ),
                                    child: Image.asset(
                                      'assets/avecfodn.jpeg',
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, __, ___) => const Icon(
                                        Icons.pets,
                                        color: Colors.white,
                                        size: 44,
                                      ),
                                    ),
                                  ),
                                ),
                                Text(
                                  'IvoireQuiz',
                                  style: GoogleFonts.nunito(
                                    fontSize: compact ? 24 : 28,
                                    fontWeight: FontWeight.w800,
                                    color: const Color(0xFFF77F00),
                                  ),
                                ),
                              ],
                            )
                                .animate()
                                .fadeIn(duration: 600.ms)
                                .slideY(begin: 0.3),
                            const SizedBox(height: 8),
                            Text(
                              'Connais-tu vraiment la Côte d\'Ivoire ?',
                              style: GoogleFonts.nunito(
                                fontSize: 14,
                                color: const Color(0xFF6B7280),
                              ),
                              textAlign: TextAlign.center,
                            ).animate().fadeIn(
                                  duration: 400.ms,
                                  delay: 200.ms,
                                ),
                            SizedBox(height: compact ? 20 : 32),
                            Container(
                              constraints: const BoxConstraints(minHeight: 48),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF8F9FA),
                                borderRadius: const BorderRadius.all(
                                  Radius.circular(14),
                                ),
                              ),
                              child: TabBar(
                                controller: _tabController,
                                indicator: BoxDecoration(
                                  color: const Color(0xFFF77F00),
                                  borderRadius: const BorderRadius.all(
                                    Radius.circular(12),
                                  ),
                                ),
                                indicatorSize: TabBarIndicatorSize.tab,
                                dividerColor: Colors.transparent,
                                labelColor: Colors.white,
                                unselectedLabelColor: const Color(0xFF6B7280),
                                labelStyle: GoogleFonts.nunito(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                ),
                                unselectedLabelStyle: GoogleFonts.nunito(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                                tabs: const [
                                  Tab(text: 'Inscription'),
                                  Tab(text: 'Connexion'),
                                ],
                              ),
                            ).animate().fadeIn(
                                  duration: 400.ms,
                                  delay: 300.ms,
                                ),
                            SizedBox(height: compact ? 18 : 24),
                            AnimatedBuilder(
                              animation: _tabController,
                              builder: (context, _) => _tabController.index == 0
                                  ? _buildRegisterForm()
                                  : _buildLoginForm(),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildGoogleButton() {
    return SizedBox(
      width: double.infinity,
      height: 52,
      child: OutlinedButton(
        onPressed: _isLoading ? null : _signInWithGoogle,
        style: OutlinedButton.styleFrom(
          side: const BorderSide(color: Color(0xFFE5E7EB), width: 1.5),
          shape: RoundedRectangleBorder(
            borderRadius: const BorderRadius.all(Radius.circular(14)),
          ),
          backgroundColor: Colors.white,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Image.network(
              'https://www.google.com/favicon.ico',
              height: 20,
              width: 20,
              errorBuilder: (_, __, ___) => const Icon(
                Icons.g_mobiledata,
                size: 24,
                color: Color(0xFF6B7280),
              ),
            ),
            const SizedBox(width: 12),
            Flexible(
              child: Text(
                'Continuer avec Google',
                maxLines: 2,
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.nunito(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF1A1A2E),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDivider() {
    return Row(
      children: [
        const Expanded(child: Divider(color: Color(0xFFE5E7EB))),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Text(
            'ou',
            style: GoogleFonts.nunito(
              fontSize: 13,
              color: const Color(0xFF6B7280),
            ),
          ),
        ),
        const Expanded(child: Divider(color: Color(0xFFE5E7EB))),
      ],
    );
  }

  Widget _buildInputField({
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
    TextInputType keyboardType = TextInputType.text,
    bool isPassword = false,
    bool isVisible = false,
    VoidCallback? onToggleVisibility,
    List<TextInputFormatter>? inputFormatters,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: GoogleFonts.nunito(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: const Color(0xFF1A1A2E),
          ),
        ),
        const SizedBox(height: 6),
        TextFormField(
          controller: controller,
          keyboardType: keyboardType,
          inputFormatters: inputFormatters,
          obscureText: isPassword && !isVisible,
          style: GoogleFonts.nunito(
            fontSize: 15,
            color: const Color(0xFF1A1A2E),
          ),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: GoogleFonts.nunito(
              color: const Color(0xFF6B7280),
              fontSize: 14,
            ),
            prefixIcon: Icon(
              icon,
              color: const Color(0xFF6B7280),
              size: 20,
            ),
            suffixIcon: isPassword
                ? IconButton(
                    icon: Icon(
                      isVisible
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                      color: const Color(0xFF6B7280),
                      size: 20,
                    ),
                    onPressed: onToggleVisibility,
                  )
                : null,
            filled: true,
            fillColor: const Color(0xFFF8F9FA),
            border: OutlineInputBorder(
              borderRadius: const BorderRadius.all(Radius.circular(14)),
              borderSide: const BorderSide(
                color: Color(0xFFE5E7EB),
              ),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: const BorderRadius.all(Radius.circular(14)),
              borderSide: const BorderSide(
                color: Color(0xFFE5E7EB),
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: const BorderRadius.all(Radius.circular(14)),
              borderSide: const BorderSide(
                color: Color(0xFFF77F00),
                width: 2,
              ),
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 16,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildErrorMessage() {
    if (_errorMessage == null) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFEBEB),
        borderRadius: const BorderRadius.all(Radius.circular(10)),
        border: Border.all(color: const Color(0xFFEF4444)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.error_outline,
            color: Color(0xFFEF4444),
            size: 18,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _errorMessage!,
              style: GoogleFonts.nunito(
                fontSize: 13,
                color: const Color(0xFFEF4444),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRegisterForm() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildGoogleButton(),
        const SizedBox(height: 16),
        _buildDivider(),
        const SizedBox(height: 16),
        _buildInputField(
          controller: _nameController,
          label: 'Pseudo (visible par les autres joueurs)',
          hint: 'Ex. : Aya225',
          icon: Icons.person_outline,
          inputFormatters: <TextInputFormatter>[
            FilteringTextInputFormatter.deny(RegExp(r'\s')),
            LengthLimitingTextInputFormatter(pseudoMaxLength),
          ],
        ),
        const SizedBox(height: 12),
        _buildInputField(
          controller: _registerEmailController,
          label: 'Email',
          hint: 'kouassi@example.com',
          icon: Icons.email_outlined,
          keyboardType: TextInputType.emailAddress,
        ),
        const SizedBox(height: 12),
        _buildInputField(
          controller: _registerPasswordController,
          label: 'Mot de passe',
          hint: '8 caractères minimum',
          icon: Icons.lock_outline,
          isPassword: true,
          isVisible: _registerPasswordVisible,
          onToggleVisibility: () => setState(
            () => _registerPasswordVisible = !_registerPasswordVisible,
          ),
        ),
        const SizedBox(height: 12),
        _buildInputField(
          controller: _confirmPasswordController,
          label: 'Confirmer le mot de passe',
          hint: 'Répétez votre mot de passe',
          icon: Icons.lock_outline,
          isPassword: true,
          isVisible: _confirmPasswordVisible,
          onToggleVisibility: () => setState(
            () => _confirmPasswordVisible = !_confirmPasswordVisible,
          ),
        ),
        const SizedBox(height: 16),
        _buildErrorMessage(),
        SizedBox(
          width: double.infinity,
          height: 56,
          child: ElevatedButton(
            onPressed: _isLoading ? null : _register,
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFF77F00),
              shape: RoundedRectangleBorder(
                borderRadius: const BorderRadius.all(Radius.circular(16)),
              ),
              elevation: 0,
            ),
            child: _isLoading
                ? const CircularProgressIndicator(
                    color: Colors.white,
                    strokeWidth: 2,
                  )
                : Text(
                    'Créer mon compte',
                    style: GoogleFonts.nunito(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
          ),
        ),
        const SizedBox(height: 16),
        const LegalConsentText(),
      ],
    );
  }

  Widget _buildLoginForm() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildGoogleButton(),
        const SizedBox(height: 16),
        _buildDivider(),
        const SizedBox(height: 16),
        _buildInputField(
          controller: _loginEmailController,
          label: 'Email',
          hint: 'kouassi@example.com',
          icon: Icons.email_outlined,
          keyboardType: TextInputType.emailAddress,
        ),
        const SizedBox(height: 12),
        _buildInputField(
          controller: _loginPasswordController,
          label: 'Mot de passe',
          hint: 'Votre mot de passe',
          icon: Icons.lock_outline,
          isPassword: true,
          isVisible: _loginPasswordVisible,
          onToggleVisibility: () => setState(
            () => _loginPasswordVisible = !_loginPasswordVisible,
          ),
        ),
        const SizedBox(height: 4),
        SizedBox(
          width: double.infinity,
          child: Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              key: const Key('forgot-password-link'),
              onPressed:
                  _isLoading ? null : () => context.push('/forgot-password'),
              style: TextButton.styleFrom(
                foregroundColor: const Color(0xFFF77F00),
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                minimumSize: const Size(0, 40),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                textStyle: GoogleFonts.nunito(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
              child: const Text('Mot de passe oublié ?'),
            ),
          ),
        ),
        const SizedBox(height: 12),
        _buildErrorMessage(),
        SizedBox(
          width: double.infinity,
          height: 56,
          child: ElevatedButton(
            onPressed: _isLoading ? null : _login,
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFF77F00),
              shape: RoundedRectangleBorder(
                borderRadius: const BorderRadius.all(Radius.circular(16)),
              ),
              elevation: 0,
            ),
            child: _isLoading
                ? const CircularProgressIndicator(
                    color: Colors.white,
                    strokeWidth: 2,
                  )
                : Text(
                    'Se connecter',
                    style: GoogleFonts.nunito(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
          ),
        ),
        const SizedBox(height: 16),
        const LegalConsentText(),
      ],
    );
  }
}

class _KentePatternPainter extends CustomPainter {
  const _KentePatternPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFFF77F00).withValues(alpha: 0.04)
      ..style = PaintingStyle.fill;
    const double diamondSize = 16;
    const double spacing = 10;
    const double step = diamondSize + spacing;
    for (double x = 0; x < size.width + step; x += step) {
      for (double y = 0; y < size.height + step; y += step) {
        final path = Path()
          ..moveTo(x, y - diamondSize / 2)
          ..lineTo(x + diamondSize / 2, y)
          ..lineTo(x, y + diamondSize / 2)
          ..lineTo(x - diamondSize / 2, y)
          ..close();
        canvas.drawPath(path, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}
