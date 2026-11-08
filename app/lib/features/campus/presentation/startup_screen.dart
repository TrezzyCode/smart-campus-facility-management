import 'dart:ui';

import 'package:flutter/material.dart';

class StartupScreen extends StatefulWidget {
  const StartupScreen({super.key, required this.onComplete});

  final VoidCallback onComplete;

  @override
  State<StartupScreen> createState() => _StartupScreenState();
}

class _StartupScreenState extends State<StartupScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3600),
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed && mounted) {
          widget.onComplete();
        }
      });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (MediaQuery.of(context).disableAnimations) {
        _controller.duration = const Duration(milliseconds: 500);
      }
      _controller.forward();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      body: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          return AnimatedBuilder(
            animation: _controller,
            builder: (context, child) {
              final reveal = CurvedAnimation(
                parent: _controller,
                curve: const Interval(0.24, 0.62, curve: Curves.easeOutCubic),
              ).value;
              final logoOpacity = CurvedAnimation(
                parent: _controller,
                curve: const Interval(0.04, 0.25, curve: Curves.easeOut),
              ).value;
              final fadeOut = CurvedAnimation(
                parent: _controller,
                curve: const Interval(0.78, 1, curve: Curves.easeIn),
              ).value;
              final sweepProgress = CurvedAnimation(
                parent: _controller,
                curve: const Interval(0.18, 0.78, curve: Curves.easeInOut),
              ).value;
              final sweepLeft = lerpDouble(
                -width * 0.35,
                width * 1.1,
                sweepProgress,
              )!;
              final background = dark
                  ? const [Color(0xFF060B13), Color(0xFF0D1A2A)]
                  : const [Color(0xFFF7F9FC), Color(0xFFE7EEF6)];

              return Stack(
                fit: StackFit.expand,
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: background,
                      ),
                    ),
                  ),
                  IgnorePointer(
                    child: Opacity(
                      opacity: fadeOut,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: RadialGradient(
                            center: Alignment.center,
                            radius: 0.8,
                            colors: [
                              colors.primary.withValues(alpha: 0.12),
                              Colors.transparent,
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: sweepLeft,
                    top: -width * 0.1,
                    bottom: -width * 0.1,
                    width: width * 0.18,
                    child: IgnorePointer(
                      child: Transform.rotate(
                        angle: -0.18,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                Colors.transparent,
                                Colors.white.withValues(alpha: dark ? 0.08 : 0.38),
                                Colors.transparent,
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Center(
                    child: Opacity(
                      opacity: (1 - fadeOut).clamp(0.0, 1.0),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Opacity(
                            opacity: logoOpacity,
                            child: Transform.scale(
                              scale: 0.92 + logoOpacity * 0.08,
                              child: Container(
                                width: 178,
                                height: 178,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(38),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(
                                        alpha: dark ? 0.35 : 0.15,
                                      ),
                                      blurRadius: 34,
                                      offset: const Offset(0, 16),
                                    ),
                                  ],
                                ),
                                clipBehavior: Clip.antiAlias,
                                child: Image.asset(
                                  'assets/logo_transparent.png',
                                  fit: BoxFit.contain,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 24),
                          SizedBox(
                            width: 260,
                            height: 52,
                            child: Center(
                              child: ShaderMask(
                                blendMode: BlendMode.srcIn,
                                shaderCallback: (bounds) {
                                  final stop = reveal.clamp(0.01, 1.0);
                                  return LinearGradient(
                                    colors: [
                                      colors.onSurface,
                                      colors.onSurface,
                                      Colors.transparent,
                                    ],
                                    stops: [0, stop * 0.82, stop],
                                  ).createShader(bounds);
                                },
                                child: Text(
                                  'Smart Campus',
                                  textAlign: TextAlign.center,
                                  maxLines: 1,
                                  style: Theme.of(context)
                                      .textTheme
                                      .headlineMedium
                                      ?.copyWith(
                                        color: Colors.white,
                                        fontStyle: FontStyle.italic,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: 0.4,
                                      ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}
