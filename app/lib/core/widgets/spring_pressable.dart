import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

/// Shared touch-down feedback that settles from the current visual value.
/// It can wrap a Material button without stealing that button's gesture.
class SpringPressable extends StatefulWidget {
  const SpringPressable({
    super.key,
    required this.child,
    this.enabled = true,
    this.pressedScale = 0.965,
  });

  final Widget child;
  final bool enabled;
  final double pressedScale;

  @override
  State<SpringPressable> createState() => _SpringPressableState();
}

class _SpringPressableState extends State<SpringPressable>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController.unbounded(
    vsync: this,
    value: 1,
  )..addListener(() => setState(() {}));

  bool get _reduceMotion => MediaQuery.disableAnimationsOf(context);

  void _press() {
    if (!widget.enabled || _reduceMotion) return;
    _controller.stop();
    _controller.animateWith(
      SpringSimulation(
        const SpringDescription(mass: 1, stiffness: 620, damping: 42),
        _controller.value,
        widget.pressedScale,
        0,
      ),
    );
  }

  void _release() {
    if (!widget.enabled || _reduceMotion) return;
    _controller.stop();
    _controller.animateWith(
      SpringSimulation(
        const SpringDescription(mass: 1, stiffness: 440, damping: 32),
        _controller.value,
        1,
        0,
      ),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.translucent,
    onPointerDown: (_) => _press(),
    onPointerUp: (_) => _release(),
    onPointerCancel: (_) => _release(),
    child: Transform.scale(
      scale: _reduceMotion ? 1 : _controller.value.clamp(0.9, 1.02),
      child: widget.child,
    ),
  );
}
