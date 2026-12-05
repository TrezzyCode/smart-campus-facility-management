import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../theme/uni_icons.dart';

import '../theme/uni_tokens.dart';
import '../theme/app_theme.dart';
import 'spring_pressable.dart';
import 'card_tilt_surface.dart';

class InkPaperBackdrop extends StatelessWidget {
  const InkPaperBackdrop({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final t = context.uniTokens;
    final contrast = MediaQuery.highContrastOf(context) || !t.effects;
    return Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(
          child: Stack(
            fit: StackFit.expand,
            children: [
              ColoredBox(color: t.background),
              if (!contrast) ...[
                for (final layer in t.auroraLayers)
                  DecoratedBox(decoration: BoxDecoration(gradient: layer)),
                ColoredBox(color: t.pageScrim),
                IgnorePointer(
                  child: _PaperGrain(
                    opacity: t.grainOpacity,
                    blendMode: t.grainBlendMode,
                  ),
                ),
              ],
            ],
          ),
        ),
        Theme(
          data: Theme.of(context)
              .copyWith(scaffoldBackgroundColor: Colors.transparent),
          child: RepaintBoundary(child: child),
        ),
      ],
    );
  }
}

// Blend the cached texture with the actual backdrop. A ColorFilter on an
// image only blends with that image and would wash the Light background out.
class _PaperGrain extends StatefulWidget {
  const _PaperGrain({required this.opacity, required this.blendMode});
  final double opacity;
  final BlendMode blendMode;
  @override
  State<_PaperGrain> createState() => _PaperGrainState();
}

class _PaperGrainState extends State<_PaperGrain> {
  ImageStream? _stream;
  ImageInfo? _info;
  late final _listener = ImageStreamListener((info, _) {
    final previous = _info;
    setState(() => _info = info);
    previous?.dispose();
  });
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final stream = const AssetImage('assets/textures/paper_grain.png')
        .resolve(createLocalImageConfiguration(context));
    if (_stream?.key == stream.key) return;
    _stream?.removeListener(_listener);
    _stream = stream..addListener(_listener);
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    _info?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _GrainPainter(
      image: _info?.image,
      opacity: widget.opacity,
      blendMode: widget.blendMode,
      pixelRatio: MediaQuery.devicePixelRatioOf(context),
    ),
  );
}

class _GrainPainter extends CustomPainter {
  const _GrainPainter({
    required this.image,
    required this.opacity,
    required this.blendMode,
    required this.pixelRatio,
  });
  final ui.Image? image;
  final double opacity, pixelRatio;
  final BlendMode blendMode;
  @override
  void paint(Canvas canvas, Size size) {
    final texture = image;
    if (texture == null) return;
    final paint = Paint()
      ..shader = ui.ImageShader(
        texture,
        TileMode.repeated,
        TileMode.repeated,
        Matrix4.diagonal3Values(1 / pixelRatio, 1 / pixelRatio, 1).storage,
        filterQuality: FilterQuality.none,
      )
      ..color = Colors.white.withValues(alpha: opacity)
      ..blendMode = blendMode;
    canvas.drawRect(Offset.zero & size, paint);
  }

  @override
  bool shouldRepaint(_GrainPainter old) =>
      old.image != image ||
      old.opacity != opacity ||
      old.blendMode != blendMode ||
      old.pixelRatio != pixelRatio;
}

class UniCard extends StatelessWidget {
  const UniCard({
    super.key,
    required this.child,
    this.paper = false,
    this.radius = UniTokens.cardRadius,
    this.padding = const EdgeInsets.all(20),
    this.onTap,
    this.enso = false,
    this.tilt = true,
    this.glow = false,
    this.warmLight = false,
  });
  final Widget child;
  final bool paper, enso, tilt, glow, warmLight;
  final double radius;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final t = context.uniTokens;
    final highContrast =
        MediaQuery.highContrastOf(context) ||
        !(Theme.of(context).extension<UniTokens>()?.effects ?? true);
    Widget body = Container(
      width: double.infinity,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        boxShadow: highContrast
            ? null
            : glow
            ? t.primaryShadows
            : t.cardShadows,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: CustomPaint(
          foregroundPainter: highContrast
              ? null
              : UniEdgePainter(
                  radius: radius,
                  paper: paper,
                  gradient: t.cardBorderGradient,
                  highlight: t.text,
                ),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: paper ? t.primaryGradient.colors[1] : t.surface,
              gradient: highContrast
                  ? null
                  : paper
                  ? t.primaryGradient
                  : warmLight
                  ? t.heroDecoration.gradient
                  : t.cardGradient,
              border: highContrast ? Border.all(color: t.muted) : null,
            ),
            child: Stack(
              children: [
                if (warmLight && !highContrast)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: RadialGradient(
                            center: Alignment.topRight,
                            radius: .95,
                            colors: [t.heroGlow, UniTokens.transparent],
                          ),
                        ),
                      ),
                    ),
                  ),
                if (enso)
                  Positioned(
                    right: -32,
                    top: -48,
                    child: IgnorePointer(
                      child: CustomPaint(
                        size: const Size(180, 180),
                        painter: EnsoPainter(
                          paper: paper,
                          color: paper ? t.ensoPrimary : t.ensoSurface,
                        ),
                      ),
                    ),
                  ),
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: onTap,
                    borderRadius: BorderRadius.circular(radius),
                    child: Padding(
                      padding: padding,
                      child: DefaultTextStyle.merge(
                        style: TextStyle(
                          color: paper
                              ? t.onPrimary
                              : warmLight
                              ? t.heroText
                              : t.text,
                        ),
                        child: child,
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
    if (tilt) body = CardTiltSurface(radius: radius, child: body);
    return SpringPressable(
      pressedScale: .97,
      enabled: onTap != null,
      child: body,
    );
  }
}

class UniEdgePainter extends CustomPainter {
  const UniEdgePainter({
    required this.radius,
    this.paper = false,
    this.gradient = UniTokens.edge,
    this.highlight = UniTokens.ivory,
  });
  final Gradient gradient;
  final Color highlight;
  final double radius;
  final bool paper;
  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(.5);
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(radius)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..shader = gradient.createShader(rect),
    );
    canvas.drawLine(
      Offset(radius, 1.5),
      Offset(size.width - radius, 1.5),
      Paint()
        ..color = highlight.withValues(alpha: .05)
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(covariant UniEdgePainter old) =>
      radius != old.radius ||
      paper != old.paper ||
      gradient != old.gradient ||
      highlight != old.highlight;
}

class EnsoPainter extends CustomPainter {
  const EnsoPainter({this.paper = false, this.color});
  final Color? color;
  final bool paper;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawArc(
      (Offset.zero & size).deflate(10),
      -.4,
      math.pi * 1.8,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 13
        ..color = color ?? (paper ? UniTokens.ensoDark : UniTokens.ensoLight),
    );
  }

  @override
  bool shouldRepaint(covariant EnsoPainter old) =>
      old.paper != paper || old.color != color;
}

class UniPrimaryButton extends StatelessWidget {
  const UniPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
  });
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      gradient: context.uniTokens.primaryGradient,
      borderRadius: BorderRadius.circular(UniTokens.controlRadius),
      boxShadow: onPressed == null ? null : context.uniTokens.primaryShadows,
    ),
    child: FilledButton.icon(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: Colors.transparent,
        disabledBackgroundColor: context.uniTokens.surface2,
        shadowColor: Colors.transparent,
      ),
      icon: icon == null ? SizedBox.shrink() : Icon(icon, size: 20),
      label: Text(label),
    ),
  );
}

class UniOutlineButton extends StatelessWidget {
  const UniOutlineButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.destructive = false,
  });
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool destructive;
  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    onPressed: onPressed,
    style: destructive
        ? OutlinedButton.styleFrom(
            foregroundColor: context.uniTokens.accentText,
            side: BorderSide(
              color: context.uniTokens.accentText.withValues(alpha: .32),
            ),
          )
        : null,
    icon: Icon(icon, size: 20),
    label: Text(label),
  );
}

class UniTextField extends StatelessWidget {
  const UniTextField({
    super.key,
    this.controller,
    this.initialValue,
    required this.label,
    this.icon,
    this.helper,
    this.readOnly = false,
    this.capitalization = TextCapitalization.none,
  });
  final TextEditingController? controller;
  final String? initialValue, helper;
  final String label;
  final IconData? icon;
  final bool readOnly;
  final TextCapitalization capitalization;
  @override
  Widget build(BuildContext context) => TextFormField(
    controller: controller,
    initialValue: initialValue,
    readOnly: readOnly,
    textCapitalization: capitalization,
    decoration: InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon),
      helperText: helper,
    ),
  );
}

class UniChatBubble extends StatelessWidget {
  const UniChatBubble({super.key, required this.own, required this.child});
  final bool own;
  final Widget child;
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      gradient: own ? context.uniTokens.primaryGradient : null,
      color: own ? null : context.uniTokens.surface,
      border: Border.all(color: context.uniTokens.hairline),
      borderRadius: BorderRadius.only(
        topLeft: Radius.circular(22),
        topRight: Radius.circular(22),
        bottomLeft: Radius.circular(own ? 22 : 6),
        bottomRight: Radius.circular(own ? 6 : 22),
      ),
    ),
    child: child,
  );
}

class UniSegmented<T> extends StatelessWidget {
  const UniSegmented({
    super.key,
    required this.values,
    required this.labels,
    required this.selected,
    required this.onSelected,
    this.unread = const {},
  });
  final List<T> values;
  final List<String> labels;
  final T selected;
  final ValueChanged<T> onSelected;
  final Set<T> unread;
  @override
  Widget build(BuildContext context) => UniCard(
    radius: 28,
    padding: EdgeInsets.all(4),
    tilt: false,
    child: Row(
      children: [
        for (var i = 0; i < values.length; i++)
          Expanded(
            child: Semantics(
              selected: selected == values[i],
              button: true,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: selected == values[i]
                      ? context.uniTokens.selectedFill
                      : null,
                  borderRadius: BorderRadius.circular(24),
                ),
                child: TextButton(
                  onPressed: () => onSelected(values[i]),
                  style: TextButton.styleFrom(
                    foregroundColor: selected == values[i]
                        ? context.uniTokens.onSelected
                        : context.uniTokens.muted,
                    padding: EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Flexible(
                        child: Text(
                          labels[i],
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (unread.contains(values[i])) ...[
                        SizedBox(width: 6),
                        const _UnreadDot(),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

class _UnreadDot extends StatelessWidget {
  const _UnreadDot();
  @override
  Widget build(BuildContext context) => SizedBox(
    width: 6,
    height: 6,
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: context.uniTokens.accent,
        shape: BoxShape.circle,
      ),
    ),
  );
}

class UniFloatingNav extends StatelessWidget {
  const UniFloatingNav({
    super.key,
    required this.selected,
    required this.onSelected,
  });
  final int selected;
  final ValueChanged<int> onSelected;
  static const labels = ['Home', 'Services', 'Inbox', 'Account'];
  static const icons = [
    LucideIcons.home,
    LucideIcons.layoutGrid,
    LucideIcons.messageSquare,
    LucideIcons.user,
  ];
  @override
  Widget build(BuildContext context) {
    final large =
        MediaQuery.textScalerOf(context).scale(14) > 19 ||
        MediaQuery.sizeOf(context).width < 340;
    final reduced = MediaQuery.disableAnimationsOf(context);
    return Material(
      key: Key('atelier_navigation'),
      color: Colors.transparent,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(16, 6, 16, 22),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(36),
              boxShadow: context.uniTokens.navigationShadows,
            ),
            child: UniCard(
              radius: 36,
              tilt: false,
              padding: EdgeInsets.all(8),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final extra = large ? 0.0 : constraints.maxWidth * .15;
                  final base = (constraints.maxWidth - extra) / 4;
                  return TweenAnimationBuilder<double>(
                    tween: Tween(end: selected.toDouble()),
                    duration: reduced ? Duration.zero : UniTokens.navMotion,
                    curve: Curves.easeOutCubic,
                    builder: (context, position, _) => Row(
                      children: [
                        for (var i = 0; i < 4; i++)
                          SizedBox(
                            width:
                                base +
                                extra * (1 - (i - position).abs()).clamp(0, 1),
                            child: Semantics(
                              selected: selected == i,
                              button: true,
                              label: labels[i],
                              child: Tooltip(
                                message: labels[i],
                                child: ConstrainedBox(
                                  constraints: BoxConstraints(minHeight: 48),
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(28),
                                    child: Stack(
                                      children: [
                                        Positioned.fill(
                                          child: IgnorePointer(
                                            child: Opacity(
                                              opacity:
                                                  (1 - (i - position).abs())
                                                      .clamp(0, 1),
                                              child: DecoratedBox(
                                                decoration: BoxDecoration(
                                                  gradient: context
                                                      .uniTokens
                                                      .primaryGradient,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                        Material(
                                          color: Colors.transparent,
                                          child: InkWell(
                                            onTap: () => onSelected(i),
                                            borderRadius: BorderRadius.circular(
                                              28,
                                            ),
                                            child: Padding(
                                              padding: EdgeInsets.symmetric(
                                                horizontal: 4,
                                                vertical: 12,
                                              ),
                                              child: Row(
                                                mainAxisAlignment:
                                                    MainAxisAlignment.center,
                                                children: [
                                                  Icon(
                                                    icons[i],
                                                    size: 23,
                                                    color: Color.lerp(
                                                      context.uniTokens.muted,
                                                      context
                                                          .uniTokens
                                                          .onPrimary,
                                                      (1 - (i - position).abs())
                                                          .clamp(0, 1),
                                                    ),
                                                  ),
                                                  if (i == selected &&
                                                      !large) ...[
                                                    SizedBox(width: 8),
                                                    Flexible(
                                                      child: Text(
                                                        labels[i],
                                                        overflow:
                                                            TextOverflow.clip,
                                                        maxLines: 1,
                                                        style: TextStyle(
                                                          color: context
                                                              .uniTokens
                                                              .onPrimary,
                                                          fontSize: 14,
                                                          fontWeight:
                                                              FontWeight.w600,
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ],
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
                          ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class UniLogoMark extends StatelessWidget {
  const UniLogoMark({super.key, this.size = 36});
  final double size;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: size,
    height: size,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(size * .28),
      child: AppBrandLogo(fit: BoxFit.contain),
    ),
  );
}

/// One-shot transform/opacity only; stable keys keep refreshes from re-entering.
class UniEntrance extends StatefulWidget {
  const UniEntrance({super.key, required this.child, this.order = 0});
  final Widget child;
  final int order;
  @override
  State<UniEntrance> createState() => _UniEntranceState();
}

class _UniEntranceState extends State<UniEntrance>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: UniTokens.entrance + UniTokens.entranceStep * widget.order,
  );
  bool _started = false;
  late final Animation<double> _entrance = CurvedAnimation(
    parent: _controller,
    curve: Interval(
      (UniTokens.entranceStep.inMilliseconds * widget.order) /
          _controller.duration!.inMilliseconds,
      1,
      curve: Curves.easeOutCubic,
    ),
  );
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 1;
    } else if (!_started) {
      _controller.forward();
    }
    _started = true;
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _entrance,
      child: SlideTransition(
        position: Tween(
          begin: Offset(0, .055),
          end: Offset.zero,
        ).animate(_entrance),
        child: widget.child,
      ),
    );
  }

  @override
  void dispose() {
    (_entrance as CurvedAnimation).dispose();
    _controller.dispose();
    super.dispose();
  }
}
