import 'package:flutter/material.dart';

import 'app_tokens.dart';

enum AppAppearance { system, light, dark, uniserve }

extension AppAppearanceTheme on AppAppearance {
  ThemeMode get themeMode => switch (this) {
    AppAppearance.system => ThemeMode.system,
    AppAppearance.light => ThemeMode.light,
    AppAppearance.dark => ThemeMode.dark,
    AppAppearance.uniserve => ThemeMode.dark,
  };
}

abstract final class AppTheme {
  static const Color _seed = Color(0xFF35577D);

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
}
