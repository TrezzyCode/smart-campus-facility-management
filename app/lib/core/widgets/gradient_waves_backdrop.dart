import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// One shared, themed wave field behind the Navigator. The adapted React Bits
/// shader renders to a capped texture, keeping ray marching off full-DPR screens.
class GradientWavesBackdrop extends StatefulWidget {
  const GradientWavesBackdrop({
    super.key,
    required this.child,
    this.paused = false,
    this.scrim,
  });
  final Widget child;
  final bool paused;
  final Color? scrim;

  static bool isActive(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_WaveBackdropScope>() != null;

  @override
  State<GradientWavesBackdrop> createState() => _GradientWavesBackdropState();
}

class _GradientWavesBackdropState extends State<GradientWavesBackdrop>
    with WidgetsBindingObserver {
  static Future<ui.FragmentProgram>? _program;
  final _image = ValueNotifier<ui.Image?>(null);
  final _swells = <({Offset point, double at})>[];
  Timer? _timer;
  final _elapsed = Stopwatch();
  ui.FragmentShader? _shader;
  Size _size = Size.zero;
  ColorScheme? _colors;
  Color _base = Colors.black;
  bool _reduced = false;
  bool _highContrast = false;
  bool _resumed = true;
  bool _busy = false;
  bool _failed = false;
  bool _scheduled = false;
  bool _redrawPending = false;
  bool _disposed = false;
  int _lastTick = 0;
  double _clock = 0;
  Offset _target = Offset.zero;
  Offset _look = Offset.zero;

  bool get _animate =>
      !_reduced && !_highContrast && !widget.paused && _resumed && !_failed;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final program = await (_program ??= ui.FragmentProgram.fromAsset(
        'shaders/gradient_waves.frag',
      ));
      if (_disposed) return;
      _shader = program.fragmentShader();
      _requestFrame();
      _syncTicker();
    } catch (error) {
      // Unsupported renderers keep a quiet static gradient.
      _failed = true;
      debugPrint('Gradient waves renderer unavailable: ${error.runtimeType}');
      if (!_disposed) _syncTicker();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final theme = Theme.of(context);
    _colors = theme.colorScheme;
    _base = theme.scaffoldBackgroundColor;
    _reduced = MediaQuery.disableAnimationsOf(context);
    _highContrast = MediaQuery.highContrastOf(context);
    _requestFrame();
    _syncTicker();
  }

  @override
  void didUpdateWidget(covariant GradientWavesBackdrop oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.paused != widget.paused) _syncTicker();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _resumed = state == AppLifecycleState.resumed;
    _syncTicker();
  }

  void _syncTicker() {
    if (_animate && _shader != null) {
      if (_timer == null) {
        _lastTick = 0;
        _elapsed.start();
        _timer = Timer.periodic(
          const Duration(milliseconds: 50),
          (_) => _tick(),
        );
      }
    } else {
      _timer?.cancel();
      _timer = null;
      _elapsed.stop();
    }
  }

  void _tick() {
    final now = _elapsed.elapsedMicroseconds;
    if (_lastTick != 0) _clock += (now - _lastTick).clamp(0, 100000) / 1000000;
    _lastTick = now;
    // No vsync ticker: it would request otherwise idle full-screen frames.
    // The 20fps atmospheric layer has at most one texture render in flight.
    if (_busy) return;
    _look = Offset.lerp(_look, _target, .12)!;
    unawaited(_render());
  }

  void _requestFrame() {
    if (_scheduled || _disposed) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (!_disposed) unawaited(_render());
    });
  }

  void _track(PointerEvent event, {bool swell = false}) {
    if (!_animate || _size.isEmpty) return;
    final p = Offset(
      (event.localPosition.dx / _size.width).clamp(0, 1),
      (event.localPosition.dy / _size.height).clamp(0, 1),
    );
    _target = Offset(p.dx * 2 - 1, p.dy * 2 - 1);
    if (swell) {
      // Project the touched screen position onto the reference water plane.
      final uv = Offset((p.dx - .5) * _size.aspectRatio, p.dy - .5);
      final len = uv.distance;
      final turn = math.pi / 2.3 / .96 * len;
      final nx = len > .00001 ? uv.dx / len : 1.0;
      final ny = len > .00001 ? uv.dy / len : 0.0;
      final x = -ny * math.sin(turn);
      final y = -nx * math.sin(turn);
      final z = -math.cos(turn);
      final pitch = 65 * math.pi / 180;
      final dz = math.sin(pitch) * x + math.cos(pitch) * z;
      if (dz < -.02) {
        final travel = (30 - 4.7) / -dz;
        if (_swells.length >= 4) _swells.removeAt(0);
        _swells.add((
          point: Offset(
            (math.cos(pitch) * x - math.sin(pitch) * z) * travel,
            y * travel,
          ),
          at: _clock,
        ));
      }
    }
  }

  Future<void> _render() async {
    final shader = _shader;
    final colors = _colors;
    if (_busy) {
      _redrawPending = true;
      return;
    }
    if (_disposed ||
        shader == null ||
        colors == null ||
        _size.isEmpty ||
        _highContrast) {
      return;
    }
    _busy = true;
    ui.Picture? picture;
    try {
      // At most 320px wide and 800px tall, independent of device pixel ratio.
      final scale = math.min(
        1.0,
        math.min(320 / _size.width, 800 / _size.height),
      );
      final width = math.max(1, (_size.width * scale).round());
      final height = math.max(1, (_size.height * scale).round());
      final dark = colors.brightness == Brightness.dark;
      final horizon = Color.lerp(_base, colors.primary, dark ? .24 : .08)!;
      final wave = Color.lerp(
        _base,
        Color.lerp(colors.primary, colors.secondary, .22),
        dark ? .35 : .12,
      )!;
      final crest = Color.lerp(_base, colors.onSurface, dark ? .55 : .18)!;
      final angle = 37 * math.pi / 180 + _look.dx * .2;
      final altitude = .52 - _look.dy * .08;
      final values = <double>[
        width.toDouble(),
        height.toDouble(),
        _clock * .41,
        0,
        3.35,
        .47,
        .95,
        35,
        22,
        4.7,
        65 * math.pi / 180,
        .96,
        _look.dx * .04,
        _look.dy * .025,
        21.5,
        1.24,
        dark ? .7 : .55,
        .08,
        horizon.r,
        horizon.g,
        horizon.b,
        wave.r,
        wave.g,
        wave.b,
        crest.r,
        crest.g,
        crest.b,
        _base.r,
        _base.g,
        _base.b,
        1,
        dark ? 0 : 1,
        math.cos(altitude) * math.cos(angle),
        math.cos(altitude) * math.sin(angle),
        math.sin(altitude),
        1,
        .26,
        56,
        .9,
        1,
        3,
        0,
      ];
      _swells.removeWhere((s) => _clock - s.at >= 3.2);
      var peak = 0.0;
      for (var i = 0; i < 4; i++) {
        if (i >= _swells.length || _reduced) {
          values.addAll([0, 0, 0]);
          continue;
        }
        final s = _swells[i];
        final age = _clock - s.at;
        final gain =
            3.35 *
            .8 *
            (1 - math.exp(-age / .25)) *
            math.pow(1 - age / 3.2, 1.6);
        peak = math.max(peak, gain);
        values.addAll([s.point.dx - age * 12, s.point.dy, gain]);
      }
      values.add(8);
      const slope =
          3.35 *
          ((.47 / 7) * (1 + 35 / 20) + ((.47 * .95) / 3) * (1 + 22 / 23));
      values[38] = .9 / math.max(1, (slope + peak * .86 / 8) / 1.5);
      for (var i = 0; i < values.length; i++) {
        shader.setFloat(i, values[i]);
      }
      final recorder = ui.PictureRecorder();
      Canvas(recorder).drawRect(
        Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
        Paint()..shader = shader,
      );
      picture = recorder.endRecording();
      final frame = await picture.toImage(width, height);
      if (_disposed) {
        frame.dispose();
        return;
      }
      final old = _image.value;
      _image.value = frame;
      WidgetsBinding.instance.addPostFrameCallback((_) => old?.dispose());
    } catch (error) {
      _failed = true;
      debugPrint('Gradient waves rendering stopped: ${error.runtimeType}');
      if (!_disposed) _syncTicker();
    } finally {
      picture?.dispose();
      _busy = false;
      if (_disposed) {
        _shader?.dispose();
      } else if (_redrawPending) {
        _redrawPending = false;
        _requestFrame();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        if (size.isFinite && size != _size) {
          _size = size;
          _requestFrame();
        }
        return Listener(
          behavior: HitTestBehavior.translucent,
          onPointerHover: _track,
          onPointerDown: (event) => _track(event, swell: true),
          onPointerMove: _track,
          onPointerUp: (_) => _target = Offset.zero,
          onPointerCancel: (_) => _target = Offset.zero,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Positioned.fill(
                child: IgnorePointer(
                  child: RepaintBoundary(
                    child: _highContrast
                        ? ColoredBox(color: _base)
                        : ValueListenableBuilder<ui.Image?>(
                            valueListenable: _image,
                            builder: (context, frame, _) => frame == null
                                ? DecoratedBox(
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        begin: Alignment.topLeft,
                                        end: Alignment.bottomRight,
                                        colors: [
                                          _base,
                                          Color.lerp(
                                            _base,
                                            theme.colorScheme.primary,
                                            .12,
                                          )!,
                                          _base,
                                        ],
                                      ),
                                    ),
                                  )
                                : RawImage(
                                    image: frame,
                                    fit: BoxFit.fill,
                                    filterQuality: FilterQuality.low,
                                  ),
                          ),
                  ),
                ),
              ),
              if (widget.scrim != null)
                Positioned.fill(
                  child: IgnorePointer(child: ColoredBox(color: widget.scrim!)),
                ),
              Theme(
                data: theme.copyWith(
                  scaffoldBackgroundColor: Colors.transparent,
                  appBarTheme: theme.appBarTheme.copyWith(
                    backgroundColor: Colors.transparent,
                    surfaceTintColor: Colors.transparent,
                  ),
                ),
                child: _WaveBackdropScope(
                  child: RepaintBoundary(child: widget.child),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  void dispose() {
    _disposed = true;
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _elapsed.stop();
    _image.value?.dispose();
    _image.dispose();
    if (!_busy) _shader?.dispose();
    super.dispose();
  }
}

class _WaveBackdropScope extends InheritedWidget {
  const _WaveBackdropScope({required super.child});
  @override
  bool updateShouldNotify(_WaveBackdropScope oldWidget) => false;
}
