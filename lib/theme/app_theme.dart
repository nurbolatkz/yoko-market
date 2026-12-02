import 'package:flutter/material.dart';

abstract final class AppColors {
  static const background = Color(0xFFEDE8FA);

  /// Near-white background for the redesigned Home screen.
  /// Keeps lavender accents but reduces heavy lavender fills.
  static const homeBackground = Color(0xFFF7F7FA);
  static const lavenderDeep = Color(0xFFD6CCEF);
  static const lavenderMid = Color(0xFFD8D0F0);
  static const surface = Colors.white;
  static const navy = Color(0xFF202039);
  static const navyMuted = Color(0xFF66637A);
  static const purple = Color(0xFF6D35D4);
  static const purpleDark = Color(0xFF5428AB);
  static const purpleSoft = Color(0xFFEDE8FA);
  static const purpleDisabled = Color(0xFFC2A8E8);
  static const yellow = Color(0xFFFFD84F);
  static const yellowSoft = Color(0xFFFFF8D6);
  static const border = Color(0xFFEEECF3);

  // ── Semantic status ──────────────────────────────────────────────────────────
  /// Green for "in stock", "delivered", accrual, verified badges.
  static const success = Color(0xFF23804A);

  /// Pale green background for success chips / banners.
  static const successSoft = Color(0xFFEAF7EF);

  /// Red for errors, destructive actions, "out of stock", cancellations.
  static const error = Color(0xFFD92D2D);

  /// Pale red background for error chips / inline messages.
  static const errorSoft = Color(0xFFFFF0F0);

  /// Amber for warnings (account deletion, irreversible actions).
  static const warn = Color(0xFFB45309);

  /// Pale amber background for warning chips / banners.
  static const warnSoft = Color(0xFFFEF3C7);

  // ── YO market brand (client redesign, 2026-11) ───────────────────────────────
  // Sampled from the app icon: amber → orange → magenta → purple + yellow smile.
  static const brandAmber = Color(0xFFFCAF03);
  static const brandOrange = Color(0xFFF25A1D);
  static const brandRed = Color(0xFFE3222F);
  static const brandMagenta = Color(0xFFCC0966);
  static const brandPurple = Color(0xFF5E0A96);
  static const brandYellow = Color(0xFFFFD425);

  /// Warm page background (top → bottom of the Home gradient).
  static const peachTop = Color(0xFFFBE1CE);

  /// = bottom-edge colour of the client's Home background image, so the page
  /// continues seamlessly below it.
  static const peachBottom = Color(0xFFFEF7F5);

  /// Pale peach fill for category tiles, info and offer cards.
  static const peachSoft = Color(0xFFFCE9DF);

  /// Dark text on the warm palette (headings, prices).
  static const ink = Color(0xFF2B2A30);
}

/// Brand gradients for the YO market redesign.
abstract final class AppGradients {
  /// Primary actions: buttons, active nav pill, badges. Dark enough for
  /// white bold labels.
  static const brand = LinearGradient(
    colors: [AppColors.brandOrange, AppColors.brandRed],
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
  );

  /// Full logo gradient («YO» letters, icon).
  static const logo = LinearGradient(
    colors: [
      AppColors.brandAmber,
      AppColors.brandOrange,
      AppColors.brandRed,
      AppColors.brandMagenta,
    ],
    stops: [0, 0.35, 0.65, 1],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  /// Large cards with white text (Profile level card): red → magenta keeps
  /// small white text above 4.5 : 1 contrast, unlike the orange end of
  /// [brand].
  static const level = LinearGradient(
    colors: [AppColors.brandRed, AppColors.brandMagenta],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  /// Premium light surface for the loyalty dashboard (Profile): peach →
  /// pale pink, dark text on top. Saturated gradients stay for actions.
  static const loyalty = LinearGradient(
    colors: [AppColors.peachTop, Color(0xFFFCE4EC)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  /// Home page background.
  static const homeBackground = LinearGradient(
    colors: [AppColors.peachTop, AppColors.peachBottom],
    begin: Alignment.topCenter,
    end: Alignment(0, 0.4),
  );
}

abstract final class AppRadii {
  static const card = 20.0;
  static const button = 14.0;
  static const input = 14.0;
  static const chip = 20.0;
  static const image = 16.0;

  /// iOS text field.
  static const field = 12.0;

  /// Home search field: softer, close to the capsule of the tab bar.
  static const search = 22.0;

  /// Floating tab bar capsule.
  static const capsule = 30.0;

  static const cardBorder = BorderRadius.all(Radius.circular(card));
  static const buttonBorder = BorderRadius.all(Radius.circular(button));
  static const inputBorder = BorderRadius.all(Radius.circular(input));
  static const chipBorder = BorderRadius.all(Radius.circular(chip));
  static const imageBorder = BorderRadius.all(Radius.circular(image));
}

abstract final class AppSpacing {
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 12.0;
  static const lg = 16.0;
  static const xl = 20.0;
  static const x2l = 24.0;
  static const x3l = 32.0;
  static const screenH = 20.0;
  static const screenPadding = EdgeInsets.symmetric(horizontal: screenH);

  // ── YO market / HIG layout tokens ────────────────────────────────────────
  /// Horizontal page margin on Home and new screens.
  static const page = 16.0;

  /// Between related components (search → city, tiles in a row).
  static const related = 12.0;

  /// Between major sections.
  static const section = 24.0;

  /// Minimum touch target (HIG: 44 × 44 pt).
  static const minTouch = 44.0;
}

/// Type scale after the iOS text styles, in the system font. Weights stay at
/// regular / semibold / bold — no black weights on Home.
abstract final class AppType {
  /// Page title at the top of a tab (iOS Large Title, slightly smaller).
  static const largeTitle = TextStyle(
    fontSize: 30,
    height: 1.15,
    fontWeight: FontWeight.w700,
    color: AppColors.ink,
    letterSpacing: -0.4,
  );
  static const title2 = TextStyle(
    fontSize: 20,
    height: 1.2,
    fontWeight: FontWeight.w700,
    color: AppColors.ink,
    letterSpacing: -0.3,
  );
  static const headline = TextStyle(
    fontSize: 15,
    height: 1.25,
    fontWeight: FontWeight.w600,
    color: AppColors.ink,
  );
  static const body = TextStyle(
    fontSize: 17,
    height: 1.25,
    fontWeight: FontWeight.w400,
    color: AppColors.ink,
  );
  static const subhead = TextStyle(
    fontSize: 15,
    height: 1.25,
    fontWeight: FontWeight.w400,
    color: AppColors.ink,
  );
  static const footnote = TextStyle(
    fontSize: 13,
    height: 1.25,
    fontWeight: FontWeight.w500,
    color: AppColors.navyMuted,
  );
  static const caption = TextStyle(
    fontSize: 12,
    height: 1.2,
    fontWeight: FontWeight.w500,
    color: AppColors.ink,
  );
  static const tabLabel = TextStyle(
    fontSize: 11,
    height: 1.2,
    fontWeight: FontWeight.w500,
  );
}

abstract final class AppTheme {
  /// null → the platform's system font: SF Pro on iOS, Roboto on Android
  /// (HIG › Typography). NunitoSans stays bundled but is no longer the UI font.
  static const String? _fontFamily = null;

  /// [base] with YO market accents for form controls (focus border,
  /// cursor, switches, dropdown highlight) — for sheets and screens that
  /// are already restyled while the global theme is still purple.
  static ThemeData brandAccent(ThemeData base) => base.copyWith(
    colorScheme: base.colorScheme.copyWith(primary: AppColors.brandRed),
    textSelectionTheme: const TextSelectionThemeData(
      cursorColor: AppColors.brandRed,
    ),
  );

  static ThemeData get light {
    const colorScheme = ColorScheme.light(
      // YO market: brand red for focus, selection, switches and text
      // buttons; warm peach containers; dark ink text.
      primary: AppColors.brandRed,
      onPrimary: Colors.white,
      primaryContainer: AppColors.peachSoft,
      onPrimaryContainer: AppColors.ink,
      secondary: AppColors.brandOrange,
      onSecondary: Colors.white,
      surface: AppColors.surface,
      onSurface: AppColors.ink,
      outline: AppColors.border,
      error: AppColors.error,
    );

    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: colorScheme,
      fontFamily: _fontFamily,
      // Bundled font with ₸ and Kazakh letters, used only for glyphs the
      // system font lacks.
      fontFamilyFallback: const ['NunitoSans'],
      scaffoldBackgroundColor: AppColors.peachBottom,
    );

    return base.copyWith(
      textTheme: _textTheme(base.textTheme),
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.peachBottom,
        foregroundColor: AppColors.ink,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: AppType.title2.copyWith(
          fontFamily: _fontFamily,
          fontFamilyFallback: const ['NunitoSans'],
        ),
      ),
      cardTheme: const CardThemeData(
        color: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadii.cardBorder,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.brandRed,
          foregroundColor: Colors.white,
          minimumSize: const Size(48, 52),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          textStyle: const TextStyle(
            fontFamily: _fontFamily,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
          shape: const RoundedRectangleBorder(
            borderRadius: AppRadii.buttonBorder,
          ),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.brandRed,
          foregroundColor: Colors.white,
          elevation: 0,
          minimumSize: const Size(48, 52),
          textStyle: const TextStyle(
            fontFamily: _fontFamily,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
          shape: const RoundedRectangleBorder(
            borderRadius: AppRadii.buttonBorder,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.brandRed,
          minimumSize: const Size(48, 52),
          textStyle: const TextStyle(
            fontFamily: _fontFamily,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
          side: const BorderSide(color: AppColors.brandRed),
          shape: const RoundedRectangleBorder(
            borderRadius: AppRadii.buttonBorder,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.surface,
        hintStyle: const TextStyle(
          fontFamily: _fontFamily,
          color: AppColors.navyMuted,
          fontWeight: FontWeight.w400,
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.input),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.input),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.input),
          borderSide: const BorderSide(color: AppColors.brandRed, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.input),
          borderSide: const BorderSide(color: AppColors.error),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.input),
          borderSide: const BorderSide(color: AppColors.error, width: 1.5),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 72,
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        indicatorColor: Colors.transparent,
        indicatorShape: const RoundedRectangleBorder(),
        elevation: 0,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            color: states.contains(WidgetState.selected)
                ? AppColors.brandRed
                : AppColors.navyMuted,
            size: 24,
          ),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => TextStyle(
            fontFamily: _fontFamily,
            color: states.contains(WidgetState.selected)
                ? AppColors.brandRed
                : AppColors.navyMuted,
            fontSize: 11,
            overflow: TextOverflow.ellipsis,
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.w700
                : FontWeight.w500,
          ),
        ),
      ),
      badgeTheme: const BadgeThemeData(
        backgroundColor: AppColors.brandRed,
        textColor: Colors.white,
      ),
      dividerColor: AppColors.border,
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.brandRed,
          minimumSize: const Size(44, 44),
        ),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: AppColors.brandOrange,
      ),
      textSelectionTheme: const TextSelectionThemeData(
        cursorColor: AppColors.brandRed,
      ),
    );
  }

  static TextTheme _textTheme(TextTheme base) {
    TextStyle? ns(TextStyle? style) =>
        style?.copyWith(fontFamily: _fontFamily, color: AppColors.ink);

    return base.copyWith(
      displayLarge: ns(base.displayLarge)
          ?.copyWith(fontWeight: FontWeight.w800),
      displayMedium: ns(base.displayMedium)
          ?.copyWith(fontWeight: FontWeight.w800),
      headlineLarge: ns(base.headlineLarge)
          ?.copyWith(fontWeight: FontWeight.w800),
      headlineMedium: ns(base.headlineMedium)
          ?.copyWith(fontWeight: FontWeight.w800, fontSize: 20),
      headlineSmall: ns(base.headlineSmall)
          ?.copyWith(fontWeight: FontWeight.w700),
      titleLarge: ns(base.titleLarge)
          ?.copyWith(fontWeight: FontWeight.w700, fontSize: 16),
      titleMedium: ns(base.titleMedium)?.copyWith(fontWeight: FontWeight.w600),
      titleSmall: ns(base.titleSmall)?.copyWith(fontWeight: FontWeight.w600),
      bodyLarge: ns(base.bodyLarge),
      bodyMedium: ns(base.bodyMedium),
      bodySmall: base.bodySmall?.copyWith(
        fontFamily: _fontFamily,
        color: AppColors.navyMuted,
        fontWeight: FontWeight.w400,
        fontSize: 13,
      ),
      labelLarge: ns(base.labelLarge)?.copyWith(fontWeight: FontWeight.w700),
      labelMedium: ns(base.labelMedium)?.copyWith(fontWeight: FontWeight.w600),
      labelSmall: base.labelSmall?.copyWith(
        fontFamily: _fontFamily,
        color: AppColors.navyMuted,
      ),
    );
  }
}
