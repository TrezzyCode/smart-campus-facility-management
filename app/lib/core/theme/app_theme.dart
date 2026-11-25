import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'app_tokens.dart';
import '../widgets/directional_rim.dart';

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
  /// Extends the account-scoped Vista material language to standard screens.
  static ThemeData withShowcaseEffects(
    ThemeData base, {
    required bool enabled,
  }) {
    if (!enabled) return base;
    final colors = base.colorScheme;
    final shape = base.cardTheme.shape;
    final rounded = shape is RoundedRectangleBorder
        ? shape
        : RoundedRectangleBorder(borderRadius: BorderRadius.circular(18));
    final accent = Color.lerp(colors.primary, colors.secondary, .32)!;
    final tokens = base.extension<AppSemanticTokens>()!;
    final buttonHighlight = Color.lerp(colors.primary, Colors.white, .57)!;
    return base.copyWith(
      extensions: [tokens.copyWith(showcaseEffects: true)],
      cardTheme: base.cardTheme.copyWith(
        shape: DirectionalCardBorder(
          accent: accent,
          strength: .8,
          side: rounded.side,
          borderRadius: rounded.borderRadius,
        ),
        elevation: tokens.neumorphic ? base.cardTheme.elevation : 1,
        shadowColor: colors.shadow.withValues(alpha: .24),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: base.filledButtonTheme.style?.copyWith(
          side: WidgetStateProperty.resolveWith(
            (states) => BorderSide(
              color: buttonHighlight.withValues(
                alpha: states.contains(WidgetState.disabled) ? .13 : .43,
              ),
              width: .8,
            ),
          ),
          elevation: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.disabled) ? 0 : 2,
          ),
          shadowColor: WidgetStatePropertyAll(accent.withValues(alpha: .25)),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: base.outlinedButtonTheme.style?.copyWith(
          side: WidgetStateProperty.resolveWith(
            (states) => BorderSide(
              color: states.contains(WidgetState.disabled)
                  ? colors.outlineVariant
                  : accent.withValues(alpha: .65),
            ),
          ),
        ),
      ),
    );
  }

  static const roseGoldUnlockKey = 'uniserve.rose_gold_unlocked';
  static const cleanUnlockKey = 'uniserve.clean_unlocked';
  static const showcaseLayoutKey = 'uniserve.showcase_layout_enabled';
  static const appearanceKey = 'uniserve.appearance';
  static final roseGoldUnlocked = ValueNotifier<bool>(false);
  static final cleanUnlocked = ValueNotifier<bool>(false);
  static final showcaseLayoutEnabled = ValueNotifier<bool>(false);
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
    'booking' || 'announcements' => const Color(0xFF745439),
    'attendance' || 'schedule' => const Color(0xFF5B654C),
    _ => const Color(0xFF8D4C3D),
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

  /// Opt-in warm paper theme with restrained color and tactile surfaces.
  static ThemeData get clean {
    const background = Color(0xFFEAE5DC);
    const surface = Color(0xFFF1ECE4);
    const terracotta = Color(0xFF8D4C3D);
    const ink = Color(0xFF2D2925);
    final colorScheme =
        ColorScheme.fromSeed(
          seedColor: terracotta,
          brightness: Brightness.light,
          surface: surface,
        ).copyWith(
          primary: terracotta,
          onPrimary: const Color(0xFFFFF9F3),
          primaryContainer: const Color(0xFFE5D4CB),
          onPrimaryContainer: const Color(0xFF59382B),
          secondary: const Color(0xFF5B654C),
          onSecondary: Colors.white,
          secondaryContainer: const Color(0xFFDFE1D6),
          onSecondaryContainer: const Color(0xFF384331),
          surface: surface,
          surfaceContainerLowest: const Color(0xFFF6F1EA),
          surfaceContainerLow: background,
          surfaceContainer: const Color(0xFFE6E0D7),
          surfaceContainerHigh: const Color(0xFFDFD8CD),
          surfaceContainerHighest: const Color(0xFFD4CCBF),
          onSurface: ink,
          onSurfaceVariant: const Color(0xFF5E574F),
          outline: const Color(0xFF766B61),
          outlineVariant: const Color(0xFFC8BFB3),
        );

    return light.copyWith(
      colorScheme: colorScheme,
      scaffoldBackgroundColor: background,
      extensions: [
        AppSemanticTokens.light(colorScheme).copyWith(
          glassFill: surface,
          glassBorder: const Color(0xFFC8BFB3),
          spotlight: const Color(0xFFF8F2E9).withValues(alpha: 0.24),
          brandGlow: const Color(0x1A2D2925),
          positive: const Color(0xFF4F654F),
          neumorphic: true,
        ),
      ],
      appBarTheme: const AppBarTheme(
        backgroundColor: background,
        foregroundColor: ink,
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleTextStyle: TextStyle(
          color: ink,
          fontSize: 20,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.3,
        ),
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 3,
        shadowColor: const Color(0x2676695D),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: Color(0xFFC8BFB3)),
        ),
      ),
      inputDecorationTheme: light.inputDecorationTheme.copyWith(
        fillColor: const Color(0xFFE5DED3),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Color(0xFFC4B9AC)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Color(0xFFC4B9AC)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: terracotta, width: 1.5),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll(Size(48, 48)),
          animationDuration: AppPrimitives.fast,
          overlayColor: WidgetStatePropertyAll(
            terracotta.withValues(alpha: 0.07),
          ),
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

  // Keep the original illustration while translating blue into charcoal and
  // preserving the gold orbit and warm white lettering in the UniServe theme.
  static const _uniserveLogoColors = ColorFilter.matrix([
    0.60,
    0.60,
    -0.08,
    0,
    10,
    0.40,
    0.65,
    -0.04,
    0,
    8,
    0.45,
    0.10,
    0.65,
    0,
    -70,
    0,
    0,
    0,
    1,
    0,
  ]);

  // Recolor the original pixels so Clean keeps every detail and exact lettering.
  static const _cleanLogoColors = ColorFilter.matrix([
    0.3,
    0,
    0.55,
    0,
    70,
    0.05,
    0.2,
    0.75,
    0,
    25,
    0.03,
    0.12,
    0.6,
    0,
    40,
    0,
    0,
    0,
    1,
    0,
  ]);

  @override
  Widget build(BuildContext context) {
    if (AppTheme.isRoseGold(context)) {
      return SvgPicture.asset('assets/uniserve_logo_rose_gold.svg', fit: fit);
    }
    final original = Image.asset(
      'assets/uniserve_logo_transparent.png',
      fit: fit,
    );
    if (AppTheme.isClean(context)) {
      return ColorFiltered(colorFilter: _cleanLogoColors, child: original);
    }
    return context.appTokens.signature
        ? ColorFiltered(colorFilter: _uniserveLogoColors, child: original)
        : original;
  }
}
