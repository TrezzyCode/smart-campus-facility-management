import 'dart:ui';

import 'package:flutter/material.dart';

import '../theme/app_tokens.dart';

/// A content-surface glass material. In regular themes it gracefully falls
/// back to an opaque themed surface; UniServe enables the full blurred skin.
class GlassSurface extends StatelessWidget {
  const GlassSurface({
    super.key,
    required this.child,
    this.padding,
    this.radius = 22,
    this.gradient,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final double radius;
  final Gradient? gradient;

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final reduceTransparency = MediaQuery.highContrastOf(context);
    final blur = tokens.signature && !reduceTransparency ? 16.0 : 0.0;
    final fill = reduceTransparency
        ? Theme.of(context).colorScheme.surfaceContainer
        : tokens.glassFill;

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        boxShadow: tokens.signature
            ? [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.34),
                  blurRadius: 34,
                  offset: const Offset(0, 16),
                ),
                BoxShadow(
                  color: tokens.brandGlow.withValues(alpha: 0.14),
                  blurRadius: 26,
                  spreadRadius: -10,
                ),
              ]
            : const [],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: gradient == null ? fill : null,
              gradient: gradient,
              borderRadius: BorderRadius.circular(radius),
              border: Border.all(color: tokens.glassBorder),
            ),
            child: padding == null
                ? child
                : Padding(padding: padding!, child: child),
          ),
        ),
      ),
    );
  }
}
