import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Vibrant 3D Toy / Pixar-inspired color palette for Word Quest 3D.
class AppColors {
  AppColors._();

  // Sky & Atmosphere
  static const Color skyTop = Color(0xFF38BDF8);
  static const Color skyMid = Color(0xFF7DD3FC);
  static const Color skyBottom = Color(0xFFE0F2FE);

  // Warm Wooden Table (Game 5 & Plaques)
  static const Color woodHighlight = Color(0xFFE6A15C);
  static const Color woodBase = Color(0xFFC2783B);
  static const Color woodMid = Color(0xFF9A5524);
  static const Color woodDark = Color(0xFF6E3814);
  static const Color woodTableLight = Color(0xFFF3D5B5);
  static const Color woodTableMid = Color(0xFFE7BC91);

  // Cozy Cream / Parchment
  static const Color cream = Color(0xFFFFFBEB);
  static const Color creamDark = Color(0xFFFEF3C7);
  static const Color cardSurface = Color(0xFFFFFFFF);

  // Tactile 3D Button Palettes (Top / Base / Depth)
  static const Color emerald = Color(0xFF22C55E);
  static const Color emeraldDark = Color(0xFF15803D);

  static const Color ocean = Color(0xFF3B82F6);
  static const Color oceanDark = Color(0xFF1D4ED8);

  static const Color sunny = Color(0xFFFBBF24);
  static const Color sunnyDark = Color(0xFFD97706);

  static const Color coral = Color(0xFFF43F5E);
  static const Color coralDark = Color(0xFFBE123C);

  static const Color royal = Color(0xFFA855F7);
  static const Color royalDark = Color(0xFF7E22CE);

  static const Color teal = Color(0xFF14B8A6);
  static const Color tealDark = Color(0xFF0F766E);

  static const Color orange = Color(0xFFF97316);
  static const Color orangeDark = Color(0xFFC2410C);

  static const Color slate = Color(0xFF64748B);
  static const Color slateDark = Color(0xFF334155);

  // Text
  static const Color textDark = Color(0xFF1E293B);
  static const Color textMuted = Color(0xFF64748B);
  static const Color textOnWood = Color(0xFFFFFBEB);

  // Mastery / SRS status colors
  static const Color srsNew = Color(0xFF94A3B8);
  static const Color srsLearning = Color(0xFFF59E0B);
  static const Color srsMastered = Color(0xFF22C55E);

  /// Safely parses a hex color string like `#2563EB`.
  static Color fromHex(String hex, {Color fallback = ocean}) {
    final cleaned = hex.replaceAll('#', '').trim();
    if (cleaned.length == 6) {
      final value = int.tryParse('FF$cleaned', radix: 16);
      if (value != null) return Color(value);
    } else if (cleaned.length == 8) {
      final value = int.tryParse(cleaned, radix: 16);
      if (value != null) return Color(value);
    }
    return fallback;
  }

  /// Darkens a color for 3D extruded depth lips.
  static Color darken(Color color, [double amount = 0.22]) {
    final hsl = HSLColor.fromColor(color);
    return hsl
        .withLightness((hsl.lightness - amount).clamp(0.0, 1.0))
        .toColor();
  }

  /// Lightens a color for top glossy highlights.
  static Color lighten(Color color, [double amount = 0.16]) {
    final hsl = HSLColor.fromColor(color);
    return hsl
        .withLightness((hsl.lightness + amount).clamp(0.0, 1.0))
        .toColor();
  }
}

class AppTheme {
  AppTheme._();

  /// Set to `true` in headless widget tests to avoid GoogleFonts asset/HTTP
  /// loading failures while keeping production typography unchanged.
  static bool useSystemFonts = false;

  static TextStyle arabicText({
    double fontSize = 16,
    FontWeight fontWeight = FontWeight.w700,
    Color color = AppColors.textDark,
    double? height,
  }) {
    if (useSystemFonts) {
      return TextStyle(
        fontSize: fontSize,
        fontWeight: fontWeight,
        color: color,
        height: height,
      );
    }
    return GoogleFonts.cairo(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      height: height,
    );
  }

  static TextStyle englishText({
    double fontSize = 20,
    FontWeight fontWeight = FontWeight.w700,
    Color color = AppColors.textDark,
    double letterSpacing = 0.4,
    double? height,
  }) {
    if (useSystemFonts) {
      return TextStyle(
        fontSize: fontSize,
        fontWeight: fontWeight,
        color: color,
        letterSpacing: letterSpacing,
        height: height,
      );
    }
    return GoogleFonts.fredoka(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      letterSpacing: letterSpacing,
      height: height,
    );
  }

  static ThemeData buildTheme() {
    final baseTextTheme = GoogleFonts.cairoTextTheme();
    return ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.ocean,
        brightness: Brightness.light,
        surface: AppColors.cream,
      ),
      scaffoldBackgroundColor: AppColors.skyBottom,
      textTheme: baseTextTheme.apply(
        bodyColor: AppColors.textDark,
        displayColor: AppColors.textDark,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        titleTextStyle: arabicText(
          fontSize: 22,
          fontWeight: FontWeight.w800,
          color: Colors.white,
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        backgroundColor: AppColors.textDark,
        contentTextStyle: arabicText(
          fontSize: 15,
          fontWeight: FontWeight.w700,
          color: Colors.white,
        ),
      ),
    );
  }
}

/// Ensures English vocabulary text always renders Left-to-Right inside an RTL app.
class EnText extends StatelessWidget {
  const EnText(
    this.text, {
    super.key,
    this.style,
    this.textAlign,
    this.maxLines,
    this.overflow,
  });

  final String text;
  final TextStyle? style;
  final TextAlign? textAlign;
  final int? maxLines;
  final TextOverflow? overflow;

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Text(
        text,
        style: style ?? AppTheme.englishText(),
        textAlign: textAlign,
        maxLines: maxLines,
        overflow: overflow,
      ),
    );
  }
}
