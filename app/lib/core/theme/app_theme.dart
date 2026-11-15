import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'app_tokens.dart';

enum AppAppearance { system, light, dark, uniserve, roseGold, clean }

extension AppAppearanceTheme on AppAppearance {
  ThemeMode get themeMode => switch (this) {
    AppAppearance.system => ThemeMode.system,
    AppAppearance.light => ThemeMode.light,
    AppAppearance.dark => ThemeMode.dark,
    AppAppearance.uniserve => ThemeMode.dark,
    AppAppearance.roseGold => ThemeMode.dark,
    AppAppearance.clean => ThemeMode.light,
  };
}

abstract final class AppTheme {
  static const roseGoldUnlockKey = 'uniserve.rose_gold_unlocked';
  static const cleanUnlockKey = 'uniserve.clean_unlocked';
  static const appearanceKey = 'uniserve.appearance';
  static final roseGoldUnlocked = ValueNotifier<bool>(false);
  static final cleanUnlocked = ValueNotifier<bool>(false);
  static const Color _seed = Color(0xFF35577D);

  static String accountKey(String base, String userId) => '$base.$userId';

  static AppAppearance resolveAppearance(
    String? stored, {
    required bool roseGoldUnlocked,
    required bool cleanUnlocked,
  }) {
    for (final appearance in AppAppearance.values) {
      if (appearance.name != stored) continue;
      if (appearance == AppAppearance.roseGold && !roseGoldUnlocked) break;
      if (appearance == AppAppearance.clean && !cleanUnlocked) break;
      return appearance;
    }
    return AppAppearance.system;
  }

  static bool isRoseGold(BuildContext context) =>
      Theme.of(context).colorScheme.primary == const Color(0xFFC98B7B);

  static bool isClean(BuildContext context) => context.appTokens.neumorphic;

  static Color cleanIconColor(String kind) => switch (kind) {
    'booking' || 'announcements' => const Color(0xFF9B6B24),
    'attendance' || 'schedule' => const Color(0xFF376D57),
    _ => const Color(0xFF174B80),
  };

  static ThemeData get light {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: _seed,
      brightness: Brightness.light,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      extensions: [AppSemanticTokens.light(colorScheme)],
      scaffoldBackgroundColor: const Color(0xFFF2F4F7),
      appBarTheme: const AppBarTheme(
        backgroundColor: Color(0xFFF2F4F7),
        foregroundColor: Color(0xFF17263A),
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleTextStyle: TextStyle(
          color: Color(0xFF17263A),
          fontSize: 20,
          fontWeight: FontWeight.w700,
        ),
      ),
      cardTheme: CardThemeData(
        color: const Color(0xFFFCFDFE),
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: Color(0xFFE1E6EC)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0xFFFCFDFE),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Color(0xFFDCE3EB)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Color(0xFFDCE3EB)),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 15,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll(Size(48, 48)),
          animationDuration: AppPrimitives.fast,
          overlayColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.hovered)
                ? colorScheme.onPrimary.withValues(alpha: 0.10)
                : null,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll(Size(48, 48)),
          animationDuration: AppPrimitives.fast,
          overlayColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.hovered)
                ? colorScheme.primary.withValues(alpha: 0.07)
                : null,
          ),
        ),
      ),
    );
  }

  static ThemeData get dark {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: _seed,
      brightness: Brightness.dark,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      extensions: [AppSemanticTokens.dark(colorScheme)],
      brightness: Brightness.dark,
      scaffoldBackgroundColor: const Color(0xFF0B1420),
      appBarTheme: const AppBarTheme(
        backgroundColor: Color(0xFF0B1420),
        foregroundColor: Color(0xFFF3F7FB),
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleTextStyle: TextStyle(
          color: Color(0xFFF3F7FB),
          fontSize: 20,
          fontWeight: FontWeight.w700,
        ),
      ),
      cardTheme: CardThemeData(
        color: const Color(0xFF142235),
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: colorScheme.outlineVariant),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0xFF142235),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: colorScheme.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: colorScheme.outlineVariant),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 15,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll(Size(48, 48)),
          animationDuration: AppPrimitives.fast,
          overlayColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.hovered)
                ? colorScheme.onPrimary.withValues(alpha: 0.10)
                : null,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll(Size(48, 48)),
          animationDuration: AppPrimitives.fast,
          overlayColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.hovered)
                ? colorScheme.primary.withValues(alpha: 0.13)
                : null,
          ),
        ),
      ),
    );
  }

  /// UniServe's signature palette: quiet charcoal, warm white, and muted gold.
  static ThemeData get uniserve {
    const gold = AppPrimitives.brandGold;
    const charcoal = AppPrimitives.brandBlack;
    const surface = Color(0xFF111113);
    final colorScheme =
        ColorScheme.fromSeed(
          seedColor: gold,
          brightness: Brightness.dark,
          surface: surface,
        ).copyWith(
          primary: gold,
          onPrimary: charcoal,
          primaryContainer: const Color(0x4DFFD45E),
          onPrimaryContainer: AppPrimitives.brandGoldBright,
          secondary: AppPrimitives.brandGoldBright,
          onSecondary: charcoal,
          surface: surface,
          surfaceContainerLowest: const Color(0xFF080809),
          surfaceContainerLow: const Color(0xFF111113),
          surfaceContainer: const Color(0xFF171719),
          surfaceContainerHigh: const Color(0xFF1E1E21),
          surfaceContainerHighest: const Color(0xFF27272B),
          onSurface: AppPrimitives.brandIvory,
          onSurfaceVariant: const Color(0xFFE1DBCC),
          outline: const Color(0xFFA59D8D),
          outlineVariant: const Color(0x4DFFFFFF),
        );

    return dark.copyWith(
      colorScheme: colorScheme,
      extensions: [
        AppSemanticTokens.dark(colorScheme).copyWith(
          hoverTint: gold.withValues(alpha: 0.12),
          spotlight: AppPrimitives.brandGoldBright.withValues(alpha: 0.22),
          positive: const Color(0xFF8FC9A9),
          glassFill: const Color(0xFF19191C).withValues(alpha: 0.62),
          glassBorder: Colors.white.withValues(alpha: 0.24),
          brandGlow: gold.withValues(alpha: 0.42),
          signature: true,
        ),
      ],
      scaffoldBackgroundColor: charcoal,
      appBarTheme: const AppBarTheme(
        backgroundColor: charcoal,
        foregroundColor: Color(0xFFF5F2EA),
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleTextStyle: TextStyle(
          color: Color(0xFFF5F2EA),
          fontSize: 20,
          fontWeight: FontWeight.w700,
        ),
      ),
      cardTheme: CardThemeData(
        color: const Color(0xFF19191C).withValues(alpha: 0.68),
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: Colors.white.withValues(alpha: 0.22)),
        ),
      ),
      inputDecorationTheme: dark.inputDecorationTheme.copyWith(
        fillColor: const Color(0xFF19191C).withValues(alpha: 0.78),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.24)),
        ),
      ),
    );
  }

  static ThemeData get roseGold {
    const background = Color(0xFF0B0B0E);
    const surface = Color(0xFF151215);
    const rose = Color(0xFFC98B7B);
    const roseLight = Color(0xFFE8B4A0);
    const ivory = Color(0xFFF5EAE6);
    final colorScheme =
        ColorScheme.fromSeed(
          seedColor: rose,
          brightness: Brightness.dark,
          surface: surface,
        ).copyWith(
          primary: rose,
          onPrimary: background,
          primaryContainer: const Color(0xFF3A2529),
          onPrimaryContainer: const Color(0xFFF6DDD3),
          secondary: roseLight,
          onSecondary: background,
          surface: surface,
          surfaceContainerLowest: background,
          surfaceContainerLow: surface,
          surfaceContainer: const Color(0xFF1A1214),
          surfaceContainerHigh: const Color(0xFF2A1D1F),
          surfaceContainerHighest: const Color(0xFF2A2124),
          onSurface: ivory,
          onSurfaceVariant: const Color(0xFFB5A5A3),
          outline: const Color(0xFFC98B7B),
          outlineVariant: const Color(0xFF3A2A2D),
        );

    return dark.copyWith(
      colorScheme: colorScheme,
      extensions: [
        AppSemanticTokens.dark(colorScheme).copyWith(
          hoverTint: rose.withValues(alpha: 0.14),
          spotlight: roseLight.withValues(alpha: 0.18),
          positive: const Color(0xFFE8B4A0),
          glassFill: surface.withValues(alpha: 0.88),
          glassBorder: roseLight.withValues(alpha: 0.28),
          brandGlow: rose.withValues(alpha: 0.42),
          signature: true,
        ),
      ],
      scaffoldBackgroundColor: background,
      appBarTheme: const AppBarTheme(
        backgroundColor: background,
        foregroundColor: ivory,
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleTextStyle: TextStyle(
          color: ivory,
          fontSize: 20,
          fontWeight: FontWeight.w700,
        ),
      ),
      cardTheme: CardThemeData(
        color: surface.withValues(alpha: 0.9),
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: Color(0xFF3A2A2D)),
        ),
      ),
      inputDecorationTheme: dark.inputDecorationTheme.copyWith(
        fillColor: const Color(0xFF1A1214),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Color(0xFF3A2A2D)),
        ),
      ),
    );
  }

  /// Opt-in light theme with restrained functional color and tactile surfaces.
  static ThemeData get clean {
    const background = Color(0xFFF3F1EF);
    const surface = Color(0xFFF8F6F4);
    const navy = Color(0xFF174B80);
    final colorScheme =
        ColorScheme.fromSeed(
          seedColor: navy,
          brightness: Brightness.light,
          surface: surface,
        ).copyWith(
          primary: navy,
          onPrimary: Colors.white,
          primaryContainer: const Color(0xFFE5EBF3),
          onPrimaryContainer: const Color(0xFF213A55),
          secondary: const Color(0xFF376D57),
          onSecondary: Colors.white,
          secondaryContainer: const Color(0xFFE5EDE7),
          onSecondaryContainer: const Color(0xFF254B3C),
          surface: surface,
          surfaceContainerLowest: const Color(0xFFFEFCFA),
          surfaceContainerLow: background,
          surfaceContainer: const Color(0xFFF1EFED),
          surfaceContainerHigh: const Color(0xFFE9E6E3),
          surfaceContainerHighest: const Color(0xFFE1DDDA),
          onSurface: const Color(0xFF1E2227),
          onSurfaceVariant: const Color(0xFF515962),
          outline: const Color(0xFF777E85),
          outlineVariant: const Color(0xFFD7D3CF),
        );

    return light.copyWith(
      colorScheme: colorScheme,
      scaffoldBackgroundColor: background,
      extensions: [
        AppSemanticTokens.light(colorScheme).copyWith(
          glassFill: surface,
          glassBorder: const Color(0x66FFFFFF),
          spotlight: Colors.white.withValues(alpha: 0.4),
          brandGlow: const Color(0x22000000),
          positive: const Color(0xFF376D57),
          neumorphic: true,
        ),
      ],
      appBarTheme: const AppBarTheme(
        backgroundColor: background,
        foregroundColor: Color(0xFF1E2227),
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleTextStyle: TextStyle(
          color: Color(0xFF1E2227),
          fontSize: 20,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.3,
        ),
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 5,
        shadowColor: const Color(0x33716F6C),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: Color(0xCCFFFFFF)),
        ),
      ),
      inputDecorationTheme: light.inputDecorationTheme.copyWith(
        fillColor: const Color(0xFFECE9E6),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Color(0xFFC9C5C1)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: navy, width: 1.5),
        ),
      ),
      textTheme: light.textTheme.copyWith(
        headlineSmall: light.textTheme.headlineSmall?.copyWith(
          fontWeight: FontWeight.w600,
          letterSpacing: -0.6,
        ),
        titleLarge: light.textTheme.titleLarge?.copyWith(
          fontWeight: FontWeight.w600,
          letterSpacing: -0.3,
        ),
      ),
    );
  }
}

class AppBrandLogo extends StatelessWidget {
  const AppBrandLogo({super.key, this.fit = BoxFit.cover});
  final BoxFit fit;

  @override
  Widget build(BuildContext context) => AppTheme.isRoseGold(context)
      ? SvgPicture.asset('assets/uniserve_logo_rose_gold.svg', fit: fit)
      : Image.asset('assets/uniserve_logo_transparent.png', fit: fit);
}
