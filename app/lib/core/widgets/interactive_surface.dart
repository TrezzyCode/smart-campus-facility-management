import 'package:flutter/material.dart';

import '../theme/app_tokens.dart';
import 'spring_pressable.dart';

/// Pointer-only hover polish with touch-safe pressed feedback. Content is
/// always visible; hover only adds tint, lift and an optional spotlight.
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
  Offset _pointer = const Offset(0.5, 0.5);

  void _setPointer(PointerEvent event) {
    final renderObject = context.findRenderObject();
    if (renderObject is! RenderBox) return;
    final size = renderObject.size;
    if (size.width <= 0 || size.height <= 0) return;
    setState(() {
      _hovered = true;
      _pointer = Offset(
        (event.localPosition.dx / size.width).clamp(0, 1),
        (event.localPosition.dy / size.height).clamp(0, 1),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    return MouseRegion(
      cursor: widget.onTap == null
          ? MouseCursor.defer
          : SystemMouseCursors.click,
      onEnter: _setPointer,
      onHover: _setPointer,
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
              _hovered && widget.lift && !reducedMotion
                  ? AppComponentTokens.cardLift
                  : 0,
              0,
            ),
            decoration: BoxDecoration(
              color: widget.backgroundColor ?? colors.surface,
              borderRadius: widget.borderRadius,
              border: Border.all(
                color: _hovered
                    ? colors.primary.withValues(alpha: 0.48)
                    : widget.borderColor ?? colors.outlineVariant,
              ),
              boxShadow: _hovered && widget.lift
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
                if (widget.spotlight)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: AnimatedOpacity(
                        opacity: _hovered ? 1 : 0,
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
              ],
            ),
          ),
        ),
      ),
    );
  }
}
