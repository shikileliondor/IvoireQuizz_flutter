import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class AppColors {
  static const Color orange = Color(0xFFF77F00);
  static const Color gold = Color(0xFFFFD700);
  static const Color point = Color(0xFF2563EB);
  static const Color pointBackground = Color(0xFFEFF6FF);
  static const Color pointBorder = Color(0xFFBFDBFE);
  static const Color coin = Color(0xFFF59E0B);
  static const Color coinBackground = Color(0xFFFFF3E0);
  static const Color coinBorder = Color(0xFFF8D7A0);
  static const Color star = Color(0xFFFFD54F);
  static const Color starBackground = Color(0xFFFFF9DB);
  static const Color starBorder = Color(0xFFF4E6A2);
  static const Color white = Color(0xFFFFFFFF);
  static const Color background = Color(0xFFFFFFFF);
  static const Color cardBg = Color(0xFFF8F9FA);
  static const Color textDark = Color(0xFF1A1A2E);
  static const Color textGray = Color(0xFF6B7280);
  static const Color correct = Color(0xFF22C55E);
  static const Color incorrect = Color(0xFFEF4444);
  static const Color neutral = Color(0xFFE5E7EB);
}

class AppTheme {
  static ThemeData get light {
    final TextTheme nunitoTextTheme = GoogleFonts.nunitoTextTheme();

    return ThemeData(
      useMaterial3: true,
      textTheme: nunitoTextTheme,
      scaffoldBackgroundColor: AppColors.background,
      colorScheme: const ColorScheme.light(
        primary: AppColors.orange,
        secondary: AppColors.gold,
        surface: AppColors.cardBg,
        // Sans ces deux couleurs, Material 3 prend le noir : séparateurs,
        // bordures de boutons et de puces devenaient des traits noirs épais.
        outline: Color(0xFFD1D5DB),
        outlineVariant: AppColors.neutral,
      ),
      dividerTheme: const DividerThemeData(color: AppColors.neutral),
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.white,
        elevation: 0,
        centerTitle: true,
        titleTextStyle: GoogleFonts.nunito(
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: AppColors.textDark,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.orange,
          foregroundColor: AppColors.white,
          fixedSize: const Size(double.infinity, 56),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          textStyle: GoogleFonts.nunito(
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.cardBg,
        hintStyle: GoogleFonts.nunito(
          fontSize: 14,
          color: AppColors.textGray,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(
            color: AppColors.orange,
            width: 2,
          ),
        ),
      ),
      cardTheme: CardThemeData(
        color: AppColors.white,
        elevation: 2,
        shadowColor: const Color(0x14000000),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
      ),
    );
  }
}
