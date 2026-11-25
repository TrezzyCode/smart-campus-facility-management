import 'dart:ui';

import 'package:flutter/material.dart';

import '../theme/app_tokens.dart';
import 'directional_rim.dart';

/// A content-surface glass material. In regular themes it gracefully falls
/// back to an opaque themed surface; UniServe enables the full blurred skin.
class GlassSurface extends StatefulWidget {
  const GlassSurface({
    super.key,
    required this.child,
    this.padding,
    this.radius = 22,
    this.gradient,
    this.interactive = false,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final double radius;
  final Gradient? gradient;
  final bool interactive;

  @override
  State<GlassSurface> createState() => _GlassSurfaceState();
}

class _GlassSurfaceState extends State<GlassSurface> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final reduceTransparency = MediaQuery.highContrastOf(context);
    final blur = tokens.signature && !reduceTransparency ? 16.0 : 0.0;
    final fill = reduceTransparency
        ? Theme.of(context).colorScheme.surfaceContainer
        : tokens.glassFill;
    final rim = tokens.showcaseEffects && !reduceTransparency
        ? DirectionalRimPainter(
            accent: Color.lerp(
              Theme.of(context).colorScheme.primary,
              Theme.of(context).colorScheme.secondary,
              .32,
            )!,
            radius: widget.radius,
            strength: widget.gradient == null ? .72 : .96,
          )
        : null;
    Widget withRim(Widget child) =>
        rim == null ? child : CustomPaint(foregroundPainter: rim, child: child);

    if (tokens.neumorphic) {
      return Listener(
        onPointerDown: widget.interactive
            ? (_) => setState(() => _pressed = true)
            : null,
        onPointerUp: widget.interactive
            ? (_) => setState(() => _pressed = false)
            : null,
        onPointerCancel: widget.interactive
            ? (_) => setState(() => _pressed = false)
            : null,
        child: AnimatedContainer(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : AppPrimitives.fast,
          curve: Curves.easeOutCubic,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(widget.radius),
            boxShadow: reduceTransparency
                ? null
                : CleanDepth.raised(pressed: _pressed),
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(
              // Feature panels use white foreground text; keep a dark canvas.
              color: widget.gradient == null
                  ? (_pressed
                        ? Theme.of(context).colorScheme.surfaceContainerHigh
                        : fill)
                  : tokens.showcaseEffects
                  ? null
                  : const Color(0xFF3A332D),
              gradient: widget.gradient != null && tokens.showcaseEffects
                  ? widget.gradient
                  : null,
              borderRadius: BorderRadius.circular(widget.radius),
              border: Border.all(color: tokens.glassBorder),
            ),
            child: withRim(
              widget.padding == null
                  ? widget.child
                  : Padding(padding: widget.padding!, child: widget.child),
            ),
          ),
        ),
      );
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(widget.radius),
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
        borderRadius: BorderRadius.circular(widget.radius),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: widget.gradient == null ? fill : null,
              gradient: widget.gradient,
              borderRadius: BorderRadius.circular(widget.radius),
              border: Border.all(color: tokens.glassBorder),
            ),
            child: withRim(
              widget.padding == null
                  ? widget.child
                  : Padding(padding: widget.padding!, child: widget.child),
            ),
          ),
        ),
      ),
    );
  }
}
