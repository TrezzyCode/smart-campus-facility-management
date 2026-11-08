import 'package:flutter/material.dart';

/// Primitive tokens are raw values. Semantic and component tokens below map
/// them to a purpose so light/dark themes can evolve without screen rewrites.
abstract final class AppPrimitives {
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
  });

  final Color hoverTint;
  final Color spotlight;
  final Color positive;

  static AppSemanticTokens light(ColorScheme colors) => AppSemanticTokens(
    hoverTint: colors.primary.withValues(alpha: 0.07),
    spotlight: Colors.white.withValues(alpha: 0.24),
    positive: const Color(0xFF16845B),
  );

  static AppSemanticTokens dark(ColorScheme colors) => AppSemanticTokens(
    hoverTint: colors.primary.withValues(alpha: 0.13),
    spotlight: Colors.white.withValues(alpha: 0.18),
    positive: const Color(0xFF4CCB9A),
  );

  @override
  AppSemanticTokens copyWith({
    Color? hoverTint,
    Color? spotlight,
    Color? positive,
  }) => AppSemanticTokens(
    hoverTint: hoverTint ?? this.hoverTint,
    spotlight: spotlight ?? this.spotlight,
    positive: positive ?? this.positive,
  );

  @override
  AppSemanticTokens lerp(covariant AppSemanticTokens? other, double t) {
    if (other == null) return this;
    return AppSemanticTokens(
      hoverTint: Color.lerp(hoverTint, other.hoverTint, t)!,
      spotlight: Color.lerp(spotlight, other.spotlight, t)!,
      positive: Color.lerp(positive, other.positive, t)!,
    );
  }
}

abstract final class AppComponentTokens {
  static const double cardLift = -4;
  static const double minimumTouchTarget = 48;
  static const Duration rowHoverDuration = AppPrimitives.fast;
  static const Duration cardHoverDuration = AppPrimitives.normal;
}

extension AppTokenContext on BuildContext {
  AppSemanticTokens get appTokens =>
      Theme.of(this).extension<AppSemanticTokens>()!;
}

