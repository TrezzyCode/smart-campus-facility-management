import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Pull past either vertical edge to refresh a scrollable without replacing
/// its subtree. The same callback runs at the top and bottom.
class CampusEdgeRefresh extends StatefulWidget {
  const CampusEdgeRefresh({super.key, required this.child, this.onRefresh});

  final Widget child;
  final Future<void> Function()? onRefresh;

  @override
  State<CampusEdgeRefresh> createState() => _CampusEdgeRefreshState();
}

class _CampusEdgeRefreshState extends State<CampusEdgeRefresh> {
  static const _trigger = 64.0;
  double _pull = 0;
  bool _bottom = false;
  bool _refreshing = false;

  bool _onScroll(ScrollNotification notification) {
    if (_refreshing ||
        notification.depth != 0 ||
        notification.metrics.axis != Axis.vertical) {
      return false;
    }
    if (notification is OverscrollNotification &&
        notification.dragDetails != null) {
      final overscroll = notification.overscroll;
      if (overscroll == 0) return false;
      final atBottom =
          (overscroll > 0) ^
          (notification.metrics.axisDirection == AxisDirection.up);
      setState(() {
        final sameEdge = _bottom == atBottom;
        _bottom = atBottom;
        _pull = (sameEdge ? _pull : 0) + overscroll.abs();
        _pull = _pull.clamp(0, _trigger * 1.4);
      });
    } else if (notification is ScrollUpdateNotification &&
        notification.dragDetails != null &&
        notification.metrics.outOfRange) {
      final metrics = notification.metrics;
      final before = metrics.minScrollExtent - metrics.pixels;
      final after = metrics.pixels - metrics.maxScrollExtent;
      final atBottom =
          (after > before) ^ (metrics.axisDirection == AxisDirection.up);
      setState(() {
        _bottom = atBottom;
        _pull = math.max(before, after).clamp(0, _trigger * 1.4);
      });
    } else if (notification is ScrollEndNotification) {
      if (_pull >= _trigger) {
        _runRefresh();
      } else if (_pull != 0) {
        setState(() => _pull = 0);
      }
    }
    return false;
  }

  Future<void> _runRefresh() async {
    if (_refreshing) return;
    setState(() {
      _refreshing = true;
      _pull = 0;
    });
    try {
      await widget.onRefresh!();
    } catch (error) {
      debugPrint('Page refresh failed: ${error.runtimeType}');
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(
            content: Text(
              error is TimeoutException
                  ? 'Refresh timed out. Check your connection and try again.'
                  : 'Could not refresh. Try again.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.onRefresh == null) return widget.child;
    final visible = _refreshing || _pull > 0;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return Stack(
      children: [
        NotificationListener<ScrollNotification>(
          onNotification: _onScroll,
          child: widget.child,
        ),
        if (visible)
          Positioned(
            left: 0,
            right: 0,
            top: _bottom ? null : 8,
            bottom: _bottom ? 8 : null,
            child: IgnorePointer(
              child: Center(
                child: AnimatedOpacity(
                  duration: reduceMotion
                      ? Duration.zero
                      : const Duration(milliseconds: 120),
                  opacity: _refreshing ? 1 : (_pull / _trigger).clamp(0, 1),
                  child: Semantics(
                    label: _refreshing ? 'Refreshing' : 'Pull to refresh',
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: Theme.of(context)
                            .colorScheme
                            .surfaceContainerHigh,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.12),
                            blurRadius: 12,
                          ),
                        ],
                      ),
                      child: const Padding(
                        padding: EdgeInsets.all(8),
                        child: CampusDotLoader(),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Flutter rendition of the supplied eight-dot pulse loader.
class CampusDotLoader extends StatefulWidget {
  const CampusDotLoader({super.key});

  @override
  State<CampusDotLoader> createState() => _CampusDotLoaderState();
}

class _CampusDotLoaderState extends State<CampusDotLoader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: SizedBox.square(
      dimension: 28,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) => CustomPaint(
          painter: _DotsPainter(
            progress: _controller.value,
            color: Theme.of(context).colorScheme.primary,
          ),
        ),
      ),
    ),
  );
}

class _DotsPainter extends CustomPainter {
  const _DotsPainter({required this.progress, required this.color});

  final double progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final centre = size.center(Offset.zero);
    for (var index = 0; index < 8; index++) {
      final angle = index * math.pi / 4 - math.pi / 2;
      final phase = (progress + index / 8) % 1;
      final pulse = (1 - math.cos(phase * 2 * math.pi)) / 2;
      final offset = Offset(math.cos(angle) * 10, math.sin(angle) * 10);
      canvas.drawCircle(
        centre + offset,
        1.2 + 1.3 * pulse,
        Paint()..color = color.withValues(alpha: 0.35 + 0.65 * pulse),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _DotsPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.color != color;
}
