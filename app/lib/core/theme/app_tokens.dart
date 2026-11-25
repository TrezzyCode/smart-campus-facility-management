import 'package:flutter/material.dart';

/// Primitive tokens are raw values. Semantic and component tokens below map
/// them to a purpose so light/dark themes can evolve without screen rewrites.
abstract final class AppPrimitives {
  static const Color brandGold = Color(0xFFFFD45E);
  static const Color brandGoldBright = Color(0xFFFFE9A3);
  static const Color brandBlack = Color(0xFF070708);
  static const Color brandIvory = Color(0xFFFFF8E8);
  static const double space1 = 4;
  static const double space2 = 8;
  static const double space3 = 12;
  static const double space4 = 16;
  static const double space5 = 20;
  static const double space6 = 24;
  static const double radiusMedium = 16;
  static const double radiusLarge = 22;
  static const Duration fast = Duration(milliseconds: 150);
  static const Duration normal = Duration(milliseconds: 200);
}

@immutable
class AppSemanticTokens extends ThemeExtension<AppSemanticTokens> {
  const AppSemanticTokens({
    required this.hoverTint,
    required this.spotlight,
    required this.positive,
    required this.glassFill,
    required this.glassBorder,
    required this.brandGlow,
    this.signature = false,
    this.neumorphic = false,
    this.showcaseEffects = false,
  });

  final Color hoverTint;
  final Color spotlight;
  final Color positive;
  final Color glassFill;
  final Color glassBorder;
  final Color brandGlow;
  final bool signature;
  final bool neumorphic;
  final bool showcaseEffects;

  static AppSemanticTokens light(ColorScheme colors) => AppSemanticTokens(
    hoverTint: colors.primary.withValues(alpha: 0.07),
    spotlight: Colors.white.withValues(alpha: 0.24),
    positive: const Color(0xFF16845B),
    glassFill: colors.surface.withValues(alpha: 0.94),
    glassBorder: colors.outlineVariant,
    brandGlow: colors.primary.withValues(alpha: 0.18),
  );

  static AppSemanticTokens dark(ColorScheme colors) => AppSemanticTokens(
    hoverTint: colors.primary.withValues(alpha: 0.13),
    spotlight: Colors.white.withValues(alpha: 0.18),
    positive: const Color(0xFF4CCB9A),
    glassFill: colors.surfaceContainer.withValues(alpha: 0.94),
    glassBorder: colors.outlineVariant,
    brandGlow: colors.primary.withValues(alpha: 0.2),
  );

  @override
  AppSemanticTokens copyWith({
    Color? hoverTint,
    Color? spotlight,
    Color? positive,
    Color? glassFill,
    Color? glassBorder,
    Color? brandGlow,
    bool? signature,
    bool? neumorphic,
    bool? showcaseEffects,
  }) => AppSemanticTokens(
    hoverTint: hoverTint ?? this.hoverTint,
    spotlight: spotlight ?? this.spotlight,
    positive: positive ?? this.positive,
    glassFill: glassFill ?? this.glassFill,
    glassBorder: glassBorder ?? this.glassBorder,
    brandGlow: brandGlow ?? this.brandGlow,
    signature: signature ?? this.signature,
    neumorphic: neumorphic ?? this.neumorphic,
    showcaseEffects: showcaseEffects ?? this.showcaseEffects,
  );

  @override
  AppSemanticTokens lerp(covariant AppSemanticTokens? other, double t) {
    if (other == null) return this;
    return AppSemanticTokens(
      hoverTint: Color.lerp(hoverTint, other.hoverTint, t)!,
      spotlight: Color.lerp(spotlight, other.spotlight, t)!,
      positive: Color.lerp(positive, other.positive, t)!,
      glassFill: Color.lerp(glassFill, other.glassFill, t)!,
      glassBorder: Color.lerp(glassBorder, other.glassBorder, t)!,
      brandGlow: Color.lerp(brandGlow, other.brandGlow, t)!,
      signature: t < 0.5 ? signature : other.signature,
      neumorphic: t < 0.5 ? neumorphic : other.neumorphic,
      showcaseEffects: t < 0.5 ? showcaseEffects : other.showcaseEffects,
    );
  }
}

abstract final class AppComponentTokens {
  static const double cardLift = -4;
  static const double minimumTouchTarget = 48;
  static const Duration rowHoverDuration = AppPrimitives.fast;
  static const Duration cardHoverDuration = AppPrimitives.normal;
}

abstract final class AppShowcaseMaterial {
  /// A dark enough thematic stage for white copy in every color theme.
  static LinearGradient heroGradient(
    ColorScheme colors,
    Brightness brightness,
  ) {
    final base = brightness == Brightness.dark
        ? colors.surfaceContainerHighest
        : colors.primary;
    return LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [
        Color.lerp(base, colors.primary, .10)!,
        Color.lerp(base, colors.secondary, .17)!,
        base,
      ],
    );
  }
}

abstract final class CleanDepth {
  static List<BoxShadow> raised({bool pressed = false}) => [
    BoxShadow(
      color: const Color(0xFFF8F2E9).withValues(alpha: pressed ? 0.26 : 0.54),
      blurRadius: pressed ? 8 : 14,
      offset: const Offset(-5, -5),
    ),
    BoxShadow(
      color: const Color(0xFF76695D).withValues(alpha: pressed ? 0.10 : 0.18),
      blurRadius: pressed ? 9 : 16,
      offset: const Offset(5, 7),
    ),
  ];
}

extension AppTokenContext on BuildContext {
  AppSemanticTokens get appTokens =>
      Theme.of(this).extension<AppSemanticTokens>()!;
}
