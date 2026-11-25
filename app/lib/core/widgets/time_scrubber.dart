import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';

import '../theme/app_tokens.dart';
import 'directional_rim.dart';

/// A horizontal time ruler. The centre marker stays fixed while the ruler
/// follows the finger; one spring carries a release to the nearest step.
class TimeScrubber extends StatefulWidget {
  const TimeScrubber({
    super.key,
    required this.initialTime,
    required this.onChanged,
    this.minTime = const TimeOfDay(hour: 0, minute: 0),
    this.maxTime = const TimeOfDay(hour: 23, minute: 55),
    this.minuteStep = 5,
  }) : assert(minuteStep > 0 && 60 % minuteStep == 0);

  final TimeOfDay initialTime;
  final TimeOfDay minTime;
  final TimeOfDay maxTime;
  final int minuteStep;
  final ValueChanged<TimeOfDay> onChanged;

  @override
  State<TimeScrubber> createState() => _TimeScrubberState();
}

class _TimeScrubberState extends State<TimeScrubber>
    with SingleTickerProviderStateMixin {
  static const _pixelsPerMinute = 2.0;
  late final AnimationController _spring;
  late final FocusNode _focusNode;
  late double _position;
  late int _selected;

  int get _min => widget.minTime.hour * 60 + widget.minTime.minute;
  int get _max => widget.maxTime.hour * 60 + widget.maxTime.minute;

  @override
  void initState() {
    super.initState();
    _selected =
        ((widget.initialTime.hour * 60 + widget.initialTime.minute) /
                widget.minuteStep)
            .round() *
        widget.minuteStep;
    _selected = _selected.clamp(_min, _max);
    _position = _selected.toDouble();
    _focusNode = FocusNode(debugLabel: 'Time ruler');
    _spring = AnimationController.unbounded(vsync: this, value: _position)
      ..addListener(() {
        setState(
          () =>
              _position = _spring.value.clamp(_min.toDouble(), _max.toDouble()),
        );
      });
  }

  @override
  void didUpdateWidget(covariant TimeScrubber oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialTime != widget.initialTime ||
        oldWidget.minTime != widget.minTime ||
        oldWidget.maxTime != widget.maxTime ||
        oldWidget.minuteStep != widget.minuteStep) {
      _spring.stop();
      _selected =
          ((widget.initialTime.hour * 60 + widget.initialTime.minute) /
                  widget.minuteStep)
              .round() *
          widget.minuteStep;
      _selected = _selected.clamp(_min, _max);
      _position = _selected.toDouble();
      _spring.value = _position;
    }
  }

  @override
  void dispose() {
    _spring.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  TimeOfDay _time(int minute) =>
      TimeOfDay(hour: minute ~/ 60, minute: minute % 60);

  void _select(double target, {double velocity = 0}) {
    final snapped = ((target / widget.minuteStep).round() * widget.minuteStep)
        .clamp(_min, _max);
    if (_selected != snapped) {
      _selected = snapped;
      widget.onChanged(_time(snapped));
    }
    _spring.stop();
    if (MediaQuery.disableAnimationsOf(context)) {
      _spring.value = snapped.toDouble();
      return;
    }
    // Flutter's simulation uses seconds; the velocity is minutes per second.
    _spring.animateWith(
      SpringSimulation(
        const SpringDescription(mass: 1, stiffness: 320, damping: 30),
        _position,
        snapped.toDouble(),
        velocity,
        tolerance: const Tolerance(distance: 0.01, velocity: 0.01),
      ),
    );
  }

  void _step(int delta) => _select(_selected + delta.toDouble());

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowRight ||
        key == LogicalKeyboardKey.arrowUp) {
      _step(widget.minuteStep);
    } else if (key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.arrowDown) {
      _step(-widget.minuteStep);
    } else if (key == LogicalKeyboardKey.pageUp) {
      _step(60);
    } else if (key == LogicalKeyboardKey.pageDown) {
      _step(-60);
    } else if (key == LogicalKeyboardKey.home) {
      _select(_min.toDouble());
    } else if (key == LogicalKeyboardKey.end) {
      _select(_max.toDouble());
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final time = _time(_position.round().clamp(_min, _max));
    final hour = time.hourOfPeriod == 0 ? 12 : time.hourOfPeriod;
    final readout = '$hour:${time.minute.toString().padLeft(2, '0')}';
    final period = time.period == DayPeriod.am ? 'AM' : 'PM';
    final minLabel = _label(_min);
    final maxLabel = _label(_max);

    return Semantics(
      label: 'Time, from $minLabel to $maxLabel',
      value: '$readout $period',
      increasedValue: _label((_selected + widget.minuteStep).clamp(_min, _max)),
      decreasedValue: _label((_selected - widget.minuteStep).clamp(_min, _max)),
      onIncrease: () => _step(widget.minuteStep),
      onDecrease: () => _step(-widget.minuteStep),
      slider: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                tooltip: 'One hour earlier',
                onPressed: _selected <= _min ? null : () => _step(-60),
                icon: const Icon(Icons.remove_rounded),
              ),
              const SizedBox(width: 10),
              Text(
                readout,
                style: theme.textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                  color: colors.onSurface,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                period,
                style: theme.textTheme.titleMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: 10),
              IconButton(
                tooltip: 'One hour later',
                onPressed: _selected >= _max ? null : () => _step(60),
                icon: const Icon(Icons.add_rounded),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Focus(
            focusNode: _focusNode,
            onKeyEvent: _onKey,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: (details) {
                _focusNode.requestFocus();
                final width = context.size?.width ?? 300;
                _select(
                  _position +
                      (width / 2 - details.localPosition.dx) / _pixelsPerMinute,
                );
              },
              onHorizontalDragStart: (_) {
                _focusNode.requestFocus();
                _spring.stop();
              },
              onHorizontalDragUpdate: (details) {
                setState(() {
                  _position = (_position - details.delta.dx / _pixelsPerMinute)
                      .clamp(_min.toDouble(), _max.toDouble());
                });
              },
              onHorizontalDragEnd: (details) {
                final velocity =
                    -(details.primaryVelocity ?? 0) / _pixelsPerMinute;
                // Project a short coast, then use one spring for coast and snap.
                _select(
                  _position + (velocity * 0.22).clamp(-180.0, 180.0),
                  velocity: velocity.clamp(-720.0, 720.0),
                );
              },
              child: CustomPaint(
                foregroundPainter:
                    (Theme.of(context)
                                .extension<AppSemanticTokens>()
                                ?.showcaseEffects ??
                            false) &&
                        !MediaQuery.highContrastOf(context)
                    ? DirectionalRimPainter(
                        accent: Color.lerp(
                          colors.primary,
                          colors.secondary,
                          .32,
                        )!,
                        radius: 20,
                        strength: .68,
                      )
                    : null,
                child: Container(
                  height: 110,
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: colors.outlineVariant),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: LayoutBuilder(
                    builder: (context, constraints) => CustomPaint(
                      size: Size(constraints.maxWidth, 110),
                      painter: _RulerPainter(
                        position: _position,
                        minMinute: _min,
                        maxMinute: _max,
                        step: widget.minuteStep,
                        primary: colors.primary,
                        ink: colors.onSurface,
                        muted: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '$minLabel – $maxLabel',
            style: theme.textTheme.labelSmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  String _label(int minute) {
    final time = _time(minute);
    final hour = time.hourOfPeriod == 0 ? 12 : time.hourOfPeriod;
    return '$hour:${time.minute.toString().padLeft(2, '0')} ${time.period == DayPeriod.am ? 'AM' : 'PM'}';
  }
}

class _RulerPainter extends CustomPainter {
  const _RulerPainter({
    required this.position,
    required this.minMinute,
    required this.maxMinute,
    required this.step,
    required this.primary,
    required this.ink,
    required this.muted,
  });

  final double position;
  final int minMinute;
  final int maxMinute;
  final int step;
  final Color primary;
  final Color ink;
  final Color muted;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.width / 2;
    final halfMinutes = center / _TimeScrubberState._pixelsPerMinute;
    final start = math.max(
      minMinute,
      ((position - halfMinutes) / step).ceil() * step,
    );
    final end = math.min(
      maxMinute,
      ((position + halfMinutes) / step).floor() * step,
    );
    for (var minute = start; minute <= end; minute += step) {
      final x =
          center + (minute - position) * _TimeScrubberState._pixelsPerMinute;
      final proximity = (1 - (x - center).abs() / center).clamp(0.0, 1.0);
      final major = minute % 60 == 0;
      final quarter = minute % 15 == 0;
      final height = major
          ? 31.0
          : quarter
          ? 23.0
          : 14.0;
      final tick = Paint()
        ..color = (major ? ink : muted).withValues(
          alpha: 0.28 + proximity * 0.68,
        )
        ..strokeWidth = major ? 2.2 : 1.5
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(Offset(x, 29), Offset(x, 29 + height), tick);
      if (major) {
        final label = TextPainter(
          text: TextSpan(
            text: '${(minute ~/ 60) % 12 == 0 ? 12 : (minute ~/ 60) % 12}',
            style: TextStyle(
              color: muted.withValues(alpha: 0.35 + proximity * 0.65),
              fontSize: 11,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        label.paint(canvas, Offset(x - label.width / 2, 67));
      }
    }
    final marker = Paint()
      ..color = primary
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(center, 10), Offset(center, 63), marker);
    canvas.drawCircle(Offset(center, 10), 3, Paint()..color = primary);
  }

  @override
  bool shouldRepaint(covariant _RulerPainter old) =>
      old.position != position ||
      old.primary != primary ||
      old.ink != ink ||
      old.muted != muted ||
      old.minMinute != minMinute ||
      old.maxMinute != maxMinute ||
      old.step != step;
}
