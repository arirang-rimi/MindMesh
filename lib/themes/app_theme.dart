import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Named color roles used by hand-styled widgets throughout the app
/// (screens that set explicit colors instead of relying on
/// ThemeData). Each role has a dark-academia value and a light
/// "academia" counterpart, so screens can look up
/// `AppColors.of(isDark)` once per build and stay consistent when
/// the user toggles Settings > Appearance.
class AppColors {
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color accentSoft;
  final Color cardBackground;
  final Color border;
  final Color accentPrimary;
  final Color danger;
  final Color highlightCard;
  final Color successCard;
  final Color successAccent;
  final Color cardFaceBackground;
  final Color cardFaceBorder;
  final Color chipBackground;
  final Color hintText;
  final Color pageBackground;

  const AppColors({
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.accentSoft,
    required this.cardBackground,
    required this.border,
    required this.accentPrimary,
    required this.danger,
    required this.highlightCard,
    required this.successCard,
    required this.successAccent,
    required this.cardFaceBackground,
    required this.cardFaceBorder,
    required this.chipBackground,
    required this.hintText,
    required this.pageBackground,
  });

  static const dark = AppColors(
    textPrimary: Color(0xFFF0E2CC),
    textSecondary: Color(0xFFD8C3A5),
    textMuted: Color(0xFFB8A895),
    accentSoft: Color(0xFFB76E79),
    cardBackground: Color(0xFF261D19),
    border: Color(0xFF4A342B),
    accentPrimary: Color(0xFF7D2638),
    danger: Color(0xFF8B3A3A),
    highlightCard: Color(0xFF4A2029),
    successCard: Color(0xFF2B3A2E),
    successAccent: Color(0xFF6E9B72),
    cardFaceBackground: Color(0xFF2A201C),
    cardFaceBorder: Color(0xFF5A4037),
    chipBackground: Color(0xFF40302A),
    hintText: Color(0xFF8F8174),
    pageBackground: Color(0xFF171311),
  );

  static const light = AppColors(
    textPrimary: Color(0xFF3A2A20),
    textSecondary: Color(0xFF6E5240),
    textMuted: Color(0xFF8A7566),
    accentSoft: Color(0xFF9C4B54),
    cardBackground: Color(0xFFFBF4E7),
    border: Color(0xFFD9C7AE),
    accentPrimary: Color(0xFF7D2638),
    danger: Color(0xFF8B3A3A),
    highlightCard: Color(0xFFF3DEE1),
    successCard: Color(0xFFE1EEE1),
    successAccent: Color(0xFF4F7A54),
    cardFaceBackground: Color(0xFFFBF4E7),
    cardFaceBorder: Color(0xFFD9C7AE),
    chipBackground: Color(0xFFEFE1CC),
    hintText: Color(0xFF9C8A78),
    pageBackground: Color(0xFFF4ECDD),
  );

  static AppColors of(bool isDark) => isDark ? dark : light;
}

class AppTheme {
  static const Color background = Color(0xFF171311);
  static const Color surface = Color(0xFF211A17);
  static const Color card = Color(0xFF2A211D);

  static const Color beige = Color(0xFFE6D8C3);
  static const Color muted = Color(0xFFA99A87);

  static const Color maroon = Color(0xFF6E2633);
  static const Color burgundy = Color(0xFF451821);

  static const Color brown = Color(0xFF795548);
  static const Color gold = Color(0xFFB89B62);

  /// A "dark academia" typographic pairing: Playfair Display for
  /// anything headline/title-sized (the serif with real character —
  /// it's what makes the app feel like a library, not a form), and
  /// Lora for body copy (still a serif, but calm and readable at
  /// small sizes so long study material doesn't strain the eyes).
  static TextTheme _bookishTextTheme({
    required Color heading,
    required Color body,
    required Color bodyMuted,
  }) {
    final base = GoogleFonts.loraTextTheme();

    return base
        .copyWith(
          displayLarge: GoogleFonts.playfairDisplay(
            color: heading,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.2,
          ),
          displayMedium: GoogleFonts.playfairDisplay(
            color: heading,
            fontWeight: FontWeight.w700,
          ),
          headlineLarge: GoogleFonts.playfairDisplay(
            color: heading,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.2,
          ),
          headlineMedium: GoogleFonts.playfairDisplay(
            color: heading,
            fontWeight: FontWeight.w600,
          ),
          headlineSmall: GoogleFonts.playfairDisplay(
            color: heading,
            fontWeight: FontWeight.w600,
          ),
          titleLarge: GoogleFonts.playfairDisplay(
            color: heading,
            fontWeight: FontWeight.w600,
          ),
          titleMedium: GoogleFonts.lora(
            color: heading,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.1,
          ),
          titleSmall: GoogleFonts.lora(
            color: heading,
            fontWeight: FontWeight.w600,
          ),
          bodyLarge: GoogleFonts.lora(color: body, height: 1.45),
          bodyMedium: GoogleFonts.lora(color: bodyMuted, height: 1.4),
          bodySmall: GoogleFonts.lora(color: bodyMuted, height: 1.35),
          labelLarge: GoogleFonts.lora(
            color: heading,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.4,
          ),
        )
        .apply(bodyColor: body, displayColor: heading);
  }

  /// A shared, more "considered" button look: a touch more elevation
  /// with a colored (not black) shadow so it reads as a physical
  /// object catching the light, generous letter-spacing on the
  /// label, and visible press/hover states instead of the flat
  /// default Material fill.
  static ElevatedButtonThemeData _buttonTheme({
    required Color background,
    required Color foreground,
    required Color shadow,
    required double elevation,
  }) {
    return ElevatedButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return background.withOpacity(0.4);
          }
          if (states.contains(WidgetState.pressed)) {
            return Color.lerp(background, Colors.black, 0.18);
          }
          return background;
        }),
        foregroundColor: WidgetStateProperty.all(foreground),
        overlayColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.pressed)) {
            return foreground.withOpacity(0.12);
          }
          if (states.contains(WidgetState.hovered)) {
            return foreground.withOpacity(0.06);
          }
          return null;
        }),
        shadowColor: WidgetStateProperty.all(shadow.withOpacity(0.55)),
        elevation: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) return 0;
          if (states.contains(WidgetState.pressed)) return elevation * 0.4;
          return elevation;
        }),
        padding: WidgetStateProperty.all(
          const EdgeInsets.symmetric(vertical: 16, horizontal: 24),
        ),
        shape: WidgetStateProperty.all(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
        textStyle: WidgetStateProperty.all(
          GoogleFonts.lora(
            fontWeight: FontWeight.w600,
            letterSpacing: 0.5,
            fontSize: 15,
          ),
        ),
        animationDuration: const Duration(milliseconds: 160),
        splashFactory: InkRipple.splashFactory,
      ),
    );
  }

  static ThemeData darkAcademia = ThemeData(
    brightness: Brightness.dark,

    scaffoldBackgroundColor: background,

    colorScheme: const ColorScheme.dark(
      primary: maroon,
      secondary: gold,
      surface: surface,
    ),

    appBarTheme: const AppBarTheme(
      backgroundColor: background,
      foregroundColor: beige,
      elevation: 0,
      centerTitle: true,
    ),

    splashColor: gold.withOpacity(0.10),
    highlightColor: gold.withOpacity(0.06),
    splashFactory: InkRipple.splashFactory,

    iconTheme: const IconThemeData(color: muted),

    cardTheme: CardThemeData(
      color: card,
      elevation: 6,
      shadowColor: Colors.black.withOpacity(0.65),
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(
          Radius.circular(16),
        ),
        side: BorderSide(
          color: Color(0xFF3A2C25),
          width: 1,
        ),
      ),
    ),

    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: surface,

      hintStyle: const TextStyle(
        color: muted,
      ),

      labelStyle: const TextStyle(
        color: beige,
      ),

      prefixIconColor: muted,

      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(
          color: Color(0xFF4A3830),
        ),
      ),

      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(
          color: Color(0xFF4A3830),
        ),
      ),

      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(
          color: gold,
          width: 1.5,
        ),
      ),
    ),

    elevatedButtonTheme: _buttonTheme(
      background: maroon,
      foreground: beige,
      shadow: burgundy,
      elevation: 6,
    ),

    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: gold,
        textStyle: GoogleFonts.lora(
          fontWeight: FontWeight.w600,
          letterSpacing: 0.3,
        ),
      ),
    ),

    tabBarTheme: TabBarThemeData(
      labelColor: gold,
      unselectedLabelColor: muted,
      labelStyle: GoogleFonts.playfairDisplay(fontWeight: FontWeight.w600),
      unselectedLabelStyle: GoogleFonts.lora(fontWeight: FontWeight.w500),
      indicatorSize: TabBarIndicatorSize.label,
      indicator: UnderlineTabIndicator(
        borderSide: const BorderSide(color: gold, width: 2.5),
        insets: const EdgeInsets.symmetric(horizontal: 12),
      ),
    ),

    dialogTheme: DialogThemeData(
      backgroundColor: card,
      elevation: 12,
      shadowColor: Colors.black.withOpacity(0.7),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: Color(0xFF3A2C25)),
      ),
    ),

    textTheme: _bookishTextTheme(
      heading: beige,
      body: beige,
      bodyMuted: muted,
    ),

    dividerTheme: const DividerThemeData(
      color: Color(0xFF3A2C25),
    ),
  );

  // A light "academia" counterpart: warm parchment background,
  // dark ink-brown text, the same maroon/gold accents. Everything
  // that isn't explicitly styled (TabBar, Icon, plain Text, ...)
  // picks this up automatically just by switching ThemeData; the
  // handful of screens with hand-picked colors use AppColors.light
  // instead (see theme_controller.dart for how the two are wired
  // together).
  static ThemeData lightAcademia = ThemeData(
    brightness: Brightness.light,

    scaffoldBackgroundColor: AppColors.light.pageBackground,

    colorScheme: ColorScheme.light(
      primary: maroon,
      secondary: gold,
      surface: AppColors.light.cardBackground,
    ),

    appBarTheme: AppBarTheme(
      backgroundColor: AppColors.light.pageBackground,
      foregroundColor: AppColors.light.textPrimary,
      elevation: 0,
      centerTitle: true,
    ),

    splashColor: maroon.withOpacity(0.08),
    highlightColor: maroon.withOpacity(0.05),
    splashFactory: InkRipple.splashFactory,

    iconTheme: IconThemeData(color: AppColors.light.textMuted),

    cardTheme: CardThemeData(
      color: AppColors.light.cardBackground,
      elevation: 3,
      shadowColor: AppColors.light.border.withOpacity(0.9),
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.all(
          Radius.circular(16),
        ),
        side: BorderSide(
          color: AppColors.light.border,
          width: 1,
        ),
      ),
    ),

    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.light.cardBackground,

      hintStyle: TextStyle(
        color: AppColors.light.textMuted,
      ),

      labelStyle: TextStyle(
        color: AppColors.light.textPrimary,
      ),

      prefixIconColor: AppColors.light.textMuted,

      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(
          color: AppColors.light.border,
        ),
      ),

      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(
          color: AppColors.light.border,
        ),
      ),

      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(
          color: maroon,
          width: 1.5,
        ),
      ),
    ),

    elevatedButtonTheme: _buttonTheme(
      background: maroon,
      foreground: beige,
      shadow: burgundy,
      elevation: 4,
    ),

    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: maroon,
        textStyle: GoogleFonts.lora(
          fontWeight: FontWeight.w600,
          letterSpacing: 0.3,
        ),
      ),
    ),

    tabBarTheme: TabBarThemeData(
      labelColor: maroon,
      unselectedLabelColor: AppColors.light.textMuted,
      labelStyle: GoogleFonts.playfairDisplay(fontWeight: FontWeight.w600),
      unselectedLabelStyle: GoogleFonts.lora(fontWeight: FontWeight.w500),
      indicatorSize: TabBarIndicatorSize.label,
      indicator: UnderlineTabIndicator(
        borderSide: const BorderSide(color: maroon, width: 2.5),
        insets: const EdgeInsets.symmetric(horizontal: 12),
      ),
    ),

    dialogTheme: DialogThemeData(
      backgroundColor: AppColors.light.cardBackground,
      elevation: 8,
      shadowColor: AppColors.light.border.withOpacity(0.9),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: AppColors.light.border),
      ),
    ),

    textTheme: _bookishTextTheme(
      heading: AppColors.light.textPrimary,
      body: AppColors.light.textPrimary,
      bodyMuted: AppColors.light.textSecondary,
    ),

    dividerTheme: DividerThemeData(
      color: AppColors.light.border,
    ),
  );
}
