import 'dart:ui';

import 'package:flutter/material.dart';

import '../../../core/theme/uni_tokens.dart';

class StartupScreen extends StatefulWidget {
  const StartupScreen({super.key, required this.onComplete});

  final VoidCallback onComplete;

  @override
  State<StartupScreen> createState() => _StartupScreenState();
}

class _StartupScreenState extends State<StartupScreen>
    with SingleTickerProviderStateMixin {
  static const _referenceDuration = Duration(milliseconds: 3300);
  static const _reducedMotionDuration = Duration(milliseconds: 500);
  static const _easeOut = Cubic(0.23, 1, 0.32, 1);
  static const _easeInOut = Cubic(0.77, 0, 0.175, 1);

  late final AnimationController _controller;
  bool _reduceMotion = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: _referenceDuration)
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed && mounted) {
          widget.onComplete();
        }
      });

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final reduceMotion = MediaQuery.disableAnimationsOf(context);
      if (reduceMotion != _reduceMotion) {
        setState(() => _reduceMotion = reduceMotion);
      }
      _controller.duration = reduceMotion
          ? _reducedMotionDuration
          : _referenceDuration;
      // Let Android's launch splash leave before the Flutter entrance begins.
      await Future<void>.delayed(const Duration(milliseconds: 220));
      if (!mounted) return;
      _controller.forward();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  double _interval(
    double value,
    double begin,
    double end, {
    Curve curve = _easeOut,
  }) {
    if (value <= begin) return 0;
    if (value >= end) return 1;
    return curve.transform((value - begin) / (end - begin));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final background = context.uniTokens.background;
    final foreground = context.uniTokens.text;

    return Scaffold(
      backgroundColor: background,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final shortestSide = constraints.biggest.shortestSide;
          final logoSize = (shortestSide * 0.38).clamp(132.0, 190.0);
          final beamTravel = constraints.maxWidth + shortestSide * 0.7;

          return AnimatedBuilder(
            animation: _controller,
            builder: (context, child) {
              final progress = _controller.value;

              if (_reduceMotion) {
                final appear = _interval(progress, 0, 0.55);
                final exit = _interval(progress, 0.78, 1);
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    ColoredBox(color: background),
                    Opacity(
                      opacity: (appear * (1 - exit)).clamp(0, 1),
                      child: child,
                    ),
                    Opacity(
                      opacity: exit,
                      child: ColoredBox(color: theme.scaffoldBackgroundColor),
                    ),
                  ],
                );
              }

              final logoIn = _interval(progress, 0.20, 0.39);
              final sweep = _interval(progress, 0.64, 0.83, curve: _easeInOut);
              final exit = _interval(progress, 0.84, 1);
              final contentOpacity = (1 - exit).clamp(0.0, 1.0);
              final beamX = lerpDouble(-beamTravel / 2, beamTravel / 2, sweep)!;

              return Stack(
                fit: StackFit.expand,
                children: [
                  ColoredBox(color: background),
                  Opacity(
                    opacity: logoIn * 0.42 * contentOpacity,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: RadialGradient(
                          radius: 0.52,
                          colors: [
                            theme.colorScheme.primary.withValues(alpha: 0.24),
                            Colors.transparent,
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (sweep > 0 && sweep < 1)
                    IgnorePointer(
                      child: Opacity(
                        opacity: contentOpacity,
                        child: Transform.translate(
                          offset: Offset(beamX, 0),
                          child: Center(
                            child: SizedBox(
                              width: shortestSide * 0.58,
                              height: constraints.maxHeight * 1.15,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    colors: [
                                      Colors.transparent,
                                      foreground.withValues(alpha: 0.07),
                                      foreground.withValues(alpha: 0.12),
                                      foreground.withValues(alpha: 0.07),
                                      Colors.transparent,
                                    ],
                                    stops: const [0, 0.30, 0.5, 0.70, 1],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  Opacity(
                    opacity: contentOpacity,
                    child: Center(
                      child: Transform.translate(
                        offset: Offset(0, lerpDouble(8, 0, logoIn)!),
                        child: Transform.scale(
                          scale: lerpDouble(0.95, 1, logoIn)!,
                          child: _StartupMark(
                            logoSize: logoSize,
                            logoOpacity: logoIn,
                          ),
                        ),
                      ),
                    ),
                  ),
                  Opacity(
                    opacity: exit,
                    child: ColoredBox(color: theme.scaffoldBackgroundColor),
                  ),
                ],
              );
            },
            child: _StartupMark(logoSize: logoSize, logoOpacity: 1),
          );
        },
      ),
    );
  }
}

class _StartupMark extends StatelessWidget {
  const _StartupMark({required this.logoSize, required this.logoOpacity});

  final double logoSize;
  final double logoOpacity;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'UniServe',
      image: true,
      child: Opacity(
        opacity: logoOpacity,
        child: SizedBox.square(
          dimension: (logoSize * 1.5).clamp(210.0, 285.0),
          child: Image.asset(
            'assets/brand/uniserve_full_transparent.png',
            fit: BoxFit.contain,
            cacheWidth:
                ((logoSize * 1.5).clamp(210.0, 285.0) *
                        MediaQuery.devicePixelRatioOf(context))
                    .ceil(),
            filterQuality: FilterQuality.high,
          ),
        ),
      ),
    );
  }
}
