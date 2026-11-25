import 'package:flutter/material.dart';

import '../theme/app_tokens.dart';
import 'directional_rim.dart';
import 'spring_pressable.dart';

/// Pointer tracking for hover and touch, without taking the scroll gesture.
/// Content stays visible while the optional spotlight follows the pointer.
class InteractiveSurface extends StatefulWidget {
  const InteractiveSurface({
    super.key,
    required this.child,
    this.onTap,
    this.borderRadius = const BorderRadius.all(Radius.circular(22)),
    this.backgroundColor,
    this.borderColor,
    this.spotlight = false,
    this.lift = true,
    this.semanticLabel,
  });

  final Widget child;
  final VoidCallback? onTap;
  final BorderRadius borderRadius;
  final Color? backgroundColor;
  final Color? borderColor;
  final bool spotlight;
  final bool lift;
  final String? semanticLabel;

  @override
  State<InteractiveSurface> createState() => _InteractiveSurfaceState();
}

class _InteractiveSurfaceState extends State<InteractiveSurface> {
  bool _hovered = false;
  bool _touching = false;
  int? _touchPointer;
  Offset _pointer = const Offset(0.5, 0.5);

  void _setPointer(Offset position, {bool? hovered, bool? touching}) {
    final renderObject = context.findRenderObject();
    if (renderObject is! RenderBox) return;
    final size = renderObject.size;
    if (size.width <= 0 || size.height <= 0) return;
    setState(() {
      if (hovered != null) _hovered = hovered;
      if (touching != null) _touching = touching;
      _pointer = Offset(
        (position.dx / size.width).clamp(0, 1),
        (position.dy / size.height).clamp(0, 1),
      );
    });
  }

  void _endTouch(PointerEvent event) {
    if (_touchPointer != event.pointer) return;
    _touchPointer = null;
    if (mounted) setState(() => _touching = false);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final clean = context.appTokens.neumorphic;
    final showcase = context.appTokens.showcaseEffects;
    final highContrast = MediaQuery.highContrastOf(context);
    final active = _hovered || _touching;
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (event) {
        if (_touchPointer != null) return;
        _touchPointer = event.pointer;
        _setPointer(event.localPosition, touching: true);
      },
      onPointerMove: (event) {
        if (_touchPointer == event.pointer) _setPointer(event.localPosition);
      },
      onPointerUp: _endTouch,
      onPointerCancel: _endTouch,
      child: MouseRegion(
        cursor: widget.onTap == null
            ? MouseCursor.defer
            : SystemMouseCursors.click,
        onEnter: (event) => _setPointer(event.localPosition, hovered: true),
        onHover: (event) => _setPointer(event.localPosition),
        onExit: (_) => setState(() => _hovered = false),
        child: SpringPressable(
          enabled: widget.onTap != null,
          child: Semantics(
            button: widget.onTap != null,
            label: widget.semanticLabel,
            child: AnimatedContainer(
              duration: reducedMotion
                  ? Duration.zero
                  : AppComponentTokens.cardHoverDuration,
              curve: Curves.easeOutCubic,
              transform: Matrix4.translationValues(
                0,
                active && widget.lift && !reducedMotion
                    ? AppComponentTokens.cardLift
                    : 0,
                0,
              ),
              decoration: BoxDecoration(
                color: clean && _touching
                    ? colors.surfaceContainerHigh
                    : widget.backgroundColor ?? colors.surface,
                borderRadius: widget.borderRadius,
                border: Border.all(
                  color: active
                      ? colors.primary.withValues(alpha: clean ? 0.32 : 0.48)
                      : widget.borderColor ?? colors.outlineVariant,
                ),
                boxShadow: clean && !highContrast
                    ? CleanDepth.raised(pressed: _touching)
                    : active && widget.lift
                    ? [
                        BoxShadow(
                          color: colors.shadow.withValues(alpha: 0.16),
                          blurRadius: 28,
                          offset: const Offset(0, 12),
                        ),
                      ]
                    : const [],
              ),
              clipBehavior: Clip.antiAlias,
              child: Stack(
                children: [
                  Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: widget.onTap,
                      hoverColor: context.appTokens.hoverTint,
                      splashColor: colors.primary.withValues(alpha: 0.12),
                      child: widget.child,
                    ),
                  ),
                  if ((widget.spotlight || clean || showcase) &&
                      !highContrast &&
                      !reducedMotion)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: AnimatedOpacity(
                          opacity: active
                              ? (clean
                                    ? 0.16
                                    : showcase
                                    ? .68
                                    : 1)
                              : 0,
                          duration: reducedMotion
                              ? Duration.zero
                              : AppPrimitives.fast,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: RadialGradient(
                                center: Alignment(
                                  _pointer.dx * 2 - 1,
                                  _pointer.dy * 2 - 1,
                                ),
                                radius: 0.7,
                                colors: [
                                  context.appTokens.spotlight,
                                  Colors.transparent,
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (showcase && !highContrast)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: CustomPaint(
                          painter: DirectionalRimPainter(
                            accent: Color.lerp(
                              colors.primary,
                              colors.secondary,
                              .32,
                            )!,
                            radius: widget.borderRadius.topLeft.x,
                            strength: active ? .98 : .7,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
