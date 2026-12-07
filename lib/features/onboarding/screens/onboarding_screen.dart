import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  static const Color _orange = Color(0xFFF77F00);
  static const Color _textDark = Color(0xFF1A1A2E);
  static const Color _textGray = Color(0xFF6B7280);
  static const Color _cardBg = Color(0xFFF8F9FA);

  late final PageController _pageController;
  int _currentPage = 0;
  final FlutterSecureStorage _storage = const FlutterSecureStorage();

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
    _pageController.addListener(_onPageScroll);
  }

  void _onPageScroll() {
    final page = _pageController.page;
    if (page == null) return;
    final roundedPage = page.round();
    if (roundedPage != _currentPage && mounted) {
      setState(() => _currentPage = roundedPage);
    }
  }

  @override
  void dispose() {
    _pageController.removeListener(_onPageScroll);
    _pageController.dispose();
    super.dispose();
  }

  /// « Créer mon compte » et « Passer » : nouveau joueur, onglet Inscription.
  Future<void> _finishOnboarding() async {
    await _storage.write(key: 'onboarding_done', value: 'true');
    if (mounted) {
      context.go('/auth?mode=register');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: Stack(
        children: [
          CustomPaint(
            painter: const KentePatternPainter(),
            size: Size.infinite,
          ),
          SafeArea(
            child: Column(
              children: [
                _buildTopBar(),
                Expanded(
                  child: PageView(
                    controller: _pageController,
                    onPageChanged: (i) => setState(() => _currentPage = i),
                    children: [
                      _buildSlide1(),
                      _buildSlide2(),
                      _buildSlide3(),
                    ],
                  ),
                ),
                _buildBottomBar(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTopBar() {
    return SizedBox(
      height: 48,
      child: _currentPage == 1
          ? Align(
              alignment: Alignment.centerRight,
              child: Padding(
                padding: const EdgeInsets.only(right: 16),
                child: TextButton(
                  onPressed: _finishOnboarding,
                  child: Text(
                    'Passer',
                    style: GoogleFonts.nunito(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: _textGray,
                    ),
                  ),
                ),
              ),
            )
          : const SizedBox.shrink(),
    );
  }

  Widget _buildSlide1() {
    return LayoutBuilder(
      builder: (context, constraints) {
        // Sur un écran court, illustrations et marges rétrécissent pour que
        // tout le texte reste visible au-dessus des points de pagination.
        final bool compact = constraints.maxHeight < 500;
        return SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Image.asset(
                    'assets/morel1.png',
                    height: compact ? 150 : 220,
                    fit: BoxFit.contain,
                    errorBuilder: (context, error, stack) {
                      return Container(
                        color: const Color(0xFFFFF3E8),
                        child: const Icon(
                          Icons.pets,
                          color: Color(0xFFF77F00),
                          size: 40,
                        ),
                      );
                    },
                  )
                      .animate()
                      .fadeIn(duration: 600.ms)
                      .slideY(begin: 0.3, duration: 600.ms),
                  SizedBox(height: compact ? 20 : 32),
                  Text(
                    'Bienvenue sur IvoireQuiz !',
                    style: GoogleFonts.nunito(
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                      color: _textDark,
                    ),
                    textAlign: TextAlign.center,
                  )
                      .animate()
                      .fadeIn(duration: 400.ms, delay: 200.ms)
                      .slideY(begin: 0.2, duration: 400.ms, delay: 200.ms),
                  const SizedBox(height: 12),
                  Text(
                    'Le quiz qui célèbre la culture\net l\'histoire de la Côte d\'Ivoire',
                    style: GoogleFonts.nunito(
                      fontSize: 15,
                      color: _textGray,
                      height: 1.6,
                    ),
                    textAlign: TextAlign.center,
                  ).animate().fadeIn(duration: 400.ms, delay: 300.ms),
                  SizedBox(height: compact ? 16 : 40),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildSlide2() {
    return LayoutBuilder(
      builder: (context, constraints) {
        // Sur un écran court, illustrations et marges rétrécissent pour que
        // tout le texte reste visible au-dessus des points de pagination.
        final bool compact = constraints.maxHeight < 500;
        return SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SizedBox(
                    height: compact ? 150 : 200,
                    width: double.infinity,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Image.asset(
                          'assets/avecfodn.jpeg',
                          height: compact ? 130 : 180,
                          fit: BoxFit.contain,
                          errorBuilder: (context, error, stack) {
                            return Container(
                              color: const Color(0xFFFFF3E8),
                              child: const Icon(
                                Icons.pets,
                                color: Color(0xFFF77F00),
                                size: 40,
                              ),
                            );
                          },
                        )
                            .animate()
                            .fadeIn(duration: 600.ms)
                            .slideY(begin: 0.3, duration: 600.ms),
                        Positioned(
                          left: 20,
                          top: 20,
                          child: _buildFloatingIcon(
                            icon: Icons.menu_book_rounded,
                            color: _orange,
                            bgColor: const Color(0xFFFFF3E8),
                          )
                              .animate()
                              .fadeIn(delay: 300.ms)
                              .slideX(begin: -0.3, delay: 300.ms),
                        ),
                        Positioned(
                          left: 10,
                          bottom: 20,
                          child: _buildFloatingIcon(
                            icon: Icons.restaurant,
                            color: _orange,
                            bgColor: const Color(0xFFFFF3E8),
                          )
                              .animate()
                              .fadeIn(delay: 400.ms)
                              .slideX(begin: -0.3, delay: 400.ms),
                        ),
                        Positioned(
                          right: 20,
                          top: 40,
                          child: _buildFloatingIcon(
                            icon: Icons.location_on,
                            color: const Color(0xFF22C55E),
                            bgColor: const Color(0xFFE8F5E9),
                          )
                              .animate()
                              .fadeIn(delay: 350.ms)
                              .slideX(begin: 0.3, delay: 350.ms),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(height: compact ? 16 : 28),
                  Text(
                    'Teste tes connaissances',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.nunito(
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                      color: _textDark,
                    ),
                  )
                      .animate()
                      .fadeIn(duration: 400.ms, delay: 200.ms)
                      .slideY(begin: 0.2, duration: 400.ms, delay: 200.ms),
                  const SizedBox(height: 12),
                  Text(
                    '10 questions par session — Histoire,\nGéographie, Gastronomie. Réponds vite\npour gagner plus de points !',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.nunito(
                      fontSize: 15,
                      color: _textGray,
                      height: 1.6,
                    ),
                  ).animate().fadeIn(duration: 400.ms, delay: 300.ms),
                  SizedBox(height: compact ? 16 : 24),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      _buildPill('10', 'questions'),
                      _buildPill('20 sec /', 'question'),
                      _buildPill('Bonus', 'rapidité'),
                    ],
                  )
                      .animate()
                      .fadeIn(duration: 300.ms, delay: 400.ms)
                      .slideY(begin: 0.2, delay: 400.ms),
                  SizedBox(height: compact ? 16 : 40),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildSlide3() {
    return LayoutBuilder(
      builder: (context, constraints) {
        // Sur un écran court, illustrations et marges rétrécissent pour que
        // tout le texte reste visible au-dessus des points de pagination.
        final bool compact = constraints.maxHeight < 500;
        return SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Image.asset(
                    'assets/morel1.png',
                    height: compact ? 110 : 160,
                    fit: BoxFit.contain,
                    errorBuilder: (context, error, stack) {
                      return Container(
                        color: const Color(0xFFFFF3E8),
                        child: const Icon(
                          Icons.pets,
                          color: Color(0xFFF77F00),
                          size: 40,
                        ),
                      );
                    },
                  )
                      .animate()
                      .fadeIn(duration: 600.ms)
                      .slideY(begin: 0.3, duration: 600.ms),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      _buildPodiumColumn(
                        rank: 2,
                        height: compact ? 56 : 80,
                        color: const Color(0xFFD3D1C7),
                        textColor: Colors.white,
                      ),
                      const SizedBox(width: 8),
                      _buildPodiumColumn(
                        rank: 1,
                        height: compact ? 76 : 110,
                        color: _orange,
                        isWinner: true,
                      ),
                      const SizedBox(width: 8),
                      _buildPodiumColumn(
                        rank: 3,
                        height: compact ? 44 : 65,
                        color: const Color(0xFF8B6914),
                        textColor: Colors.white,
                      ),
                    ],
                  )
                      .animate()
                      .fadeIn(duration: 500.ms, delay: 200.ms)
                      .scale(begin: const Offset(0.8, 0.8), delay: 200.ms),
                  const SizedBox(height: 24),
                  Text(
                    'Défie tes amis',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.nunito(
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                      color: _textDark,
                    ),
                  )
                      .animate()
                      .fadeIn(duration: 400.ms, delay: 300.ms)
                      .slideY(begin: 0.2, delay: 300.ms),
                  const SizedBox(height: 12),
                  Text(
                    'Ajoute tes amis via leur code unique\net monte dans le classement ivoirien !',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.nunito(
                      fontSize: 15,
                      color: _textGray,
                    ),
                  ).animate().fadeIn(duration: 400.ms, delay: 400.ms),
                  SizedBox(height: compact ? 16 : 40),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildBottomBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildPageIndicator(),
          const SizedBox(height: 20),
          if (_currentPage < 2)
            SizedBox(
              width: double.infinity,
              height: 56,
              child: ElevatedButton(
                onPressed: () => _pageController.nextPage(
                  duration: const Duration(milliseconds: 300),
                  curve: Curves.easeInOut,
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _orange,
                  shape: RoundedRectangleBorder(
                    borderRadius: const BorderRadius.all(Radius.circular(16)),
                  ),
                ),
                child: Text(
                  _currentPage == 0 ? 'Commencer' : 'Commencer',
                  style: GoogleFonts.nunito(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          if (_currentPage == 2)
            Column(
              children: [
                SizedBox(
                  width: double.infinity,
                  height: 56,
                  child: ElevatedButton(
                    onPressed: _finishOnboarding,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _orange,
                      shape: RoundedRectangleBorder(
                        borderRadius:
                            const BorderRadius.all(Radius.circular(16)),
                      ),
                    ),
                    child: Text(
                      'Créer mon compte',
                      style: GoogleFonts.nunito(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                GestureDetector(
                  onTap: () async {
                    await _storage.write(key: 'onboarding_done', value: 'true');
                    if (mounted) context.go('/auth?mode=login');
                  },
                  child: RichText(
                    text: TextSpan(
                      children: [
                        TextSpan(
                          text: 'J\'ai déjà un compte — ',
                          style: GoogleFonts.nunito(
                            fontSize: 14,
                            color: _textGray,
                          ),
                        ),
                        TextSpan(
                          text: 'Connexion',
                          style: GoogleFonts.nunito(
                            fontSize: 14,
                            color: _orange,
                            decoration: TextDecoration.underline,
                            decorationColor: _orange,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildPageIndicator() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(
        3,
        (i) => AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          margin: const EdgeInsets.symmetric(horizontal: 3),
          width: _currentPage == i ? 24 : 8,
          height: 8,
          decoration: BoxDecoration(
            color: _currentPage == i ? _orange : const Color(0xFFE5E7EB),
            borderRadius: const BorderRadius.all(Radius.circular(4)),
          ),
        ),
      ),
    );
  }

  Widget _buildFloatingIcon({
    required IconData icon,
    required Color color,
    required Color bgColor,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: const BorderRadius.all(Radius.circular(12)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Icon(icon, color: color, size: 22),
    );
  }

  Widget _buildPill(String line1, String line2) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: _cardBg,
        borderRadius: const BorderRadius.all(Radius.circular(12)),
        border: Border.all(
          color: const Color(0xFFE5E7EB),
          width: 1,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            line1,
            style: GoogleFonts.nunito(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: _textDark,
            ),
          ),
          Text(
            line2,
            style: GoogleFonts.nunito(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: _textDark,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPodiumColumn({
    required int rank,
    required double height,
    required Color color,
    Color textColor = Colors.white,
    bool isWinner = false,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: isWinner ? 44 : 36,
          height: isWinner ? 44 : 36,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 2),
          ),
          child: isWinner
              ? ClipOval(
                  child: Image.asset(
                    'assets/avecfodn.jpeg',
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stack) {
                      return Container(
                        color: const Color(0xFFFFF3E8),
                        child: const Icon(
                          Icons.pets,
                          color: Color(0xFFF77F00),
                          size: 40,
                        ),
                      );
                    },
                  ),
                )
              : Center(
                  child: Text(
                    rank.toString(),
                    style: GoogleFonts.nunito(
                      color: textColor,
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                    ),
                  ),
                ),
        ),
        const SizedBox(height: 4),
        Container(
          width: 60,
          height: height,
          decoration: BoxDecoration(
            color: color,
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(8),
              topRight: Radius.circular(8),
            ),
          ),
        ),
      ],
    );
  }
}

class KentePatternPainter extends CustomPainter {
  const KentePatternPainter();

  @override
  void paint(Canvas canvas, Size size) {
    const diamondWidth = 16.0;
    const diamondHeight = 16.0;
    const spacing = 10.0;
    const stepX = diamondWidth + spacing;
    const stepY = diamondHeight + spacing;

    final paint = Paint()
      ..color = const Color(0xFFF77F00).withValues(alpha: 0.04);

    for (double y = -stepY; y <= size.height + stepY; y += stepY) {
      for (double x = -stepX; x <= size.width + stepX; x += stepX) {
        final path = Path()
          ..moveTo(x, y - (diamondHeight / 2))
          ..lineTo(x + (diamondWidth / 2), y)
          ..lineTo(x, y + (diamondHeight / 2))
          ..lineTo(x - (diamondWidth / 2), y)
          ..close();

        canvas.drawPath(path, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
