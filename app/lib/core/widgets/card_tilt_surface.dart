import 'package:flutter/material.dart';

import '../theme/app_tokens.dart';

/// Perspective feedback for a whole card, including cards with several actions.
/// Raw pointer observation leaves taps, menus and vertical scrolling to children.
class CardTiltSurface extends StatefulWidget {
  const CardTiltSurface({super.key, required this.child, this.radius = 20});

  final Widget child;
  final double radius;

  @override
  State<CardTiltSurface> createState() => _CardTiltSurfaceState();
}

class _CardTiltSurfaceState extends State<CardTiltSurface> {
  Offset _point = Offset.zero;
  int? _pointer;
  bool _hovered = false;

  bool get _active => _pointer != null || _hovered;

  void _track(Offset local) {
    final box = context.findRenderObject();
    if (box is! RenderBox || box.size.isEmpty) return;
    setState(
      () => _point = Offset(
        (local.dx / box.size.width * 2 - 1).clamp(-1, 1),
        (local.dy / box.size.height * 2 - 1).clamp(-1, 1),
      ),
    );
  }

  void _release(PointerEvent event) {
    if (_pointer != event.pointer) return;
    setState(() {
      _pointer = null;
      if (!_hovered) _point = Offset.zero;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return widget.child;
    final colors = Theme.of(context).colorScheme;
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (event) {
        if (_pointer != null) return;
        _pointer = event.pointer;
        _track(event.localPosition);
      },
      onPointerMove: (event) {
        if (_pointer == event.pointer) _track(event.localPosition);
      },
      onPointerUp: _release,
      onPointerCancel: _release,
      child: MouseRegion(
        onEnter: (event) {
          _hovered = true;
          _track(event.localPosition);
        },
        onHover: (event) => _track(event.localPosition),
        onExit: (_) => setState(() {
          _hovered = false;
          if (_pointer == null) _point = Offset.zero;
        }),
        child: TweenAnimationBuilder<Offset>(
          tween: Tween(begin: Offset.zero, end: _point),
          duration: AppPrimitives.fast,
          curve: Curves.easeOutCubic,
          child: RepaintBoundary(child: widget.child),
          builder: (context, point, child) => Transform(
            key: const ValueKey('card_tilt_transform'),
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..setEntry(3, 2, .001)
              ..rotateX(-point.dy * .065)
              ..rotateY(point.dx * .065),
            child: Stack(
              fit: StackFit.passthrough,
              clipBehavior: Clip.none,
              children: [
                child!,
                if (!MediaQuery.highContrastOf(context))
                  Positioned.fill(
                    child: IgnorePointer(
                      child: AnimatedOpacity(
                        duration: AppPrimitives.fast,
                        opacity: _active ? 1 : 0,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(widget.radius),
                            gradient: RadialGradient(
                              center: Alignment(point.dx, point.dy),
                              radius: .85,
                              colors: [
                                Color.lerp(
                                  colors.primary,
                                  colors.onSurface,
                                  .5,
                                )!.withValues(alpha: .12),
                                Colors.transparent,
                              ],
                            ),
                            border: Border.all(
                              color: colors.primary.withValues(alpha: .22),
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
