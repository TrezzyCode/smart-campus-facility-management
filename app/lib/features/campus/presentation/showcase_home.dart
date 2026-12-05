import 'package:flutter/material.dart';

import '../../../core/widgets/edge_refresh.dart';
import '../../../core/widgets/gradient_waves_backdrop.dart';
import '../../../core/widgets/spring_pressable.dart';

/// Opt-in Home composition. It inherits the active color theme.
class ShowcaseHome extends StatelessWidget {
  const ShowcaseHome({
    super.key,
    required this.name,
    required this.isStudent,
    required this.messageCount,
    required this.announcementCount,
    required this.avatar,
    required this.logo,
    required this.onOpenAccount,
    required this.onOpenServices,
    required this.onOpenMessages,
    required this.onAction,
    this.onRefresh,
  });

  final String name;
  final bool isStudent;
  final int messageCount;
  final int announcementCount;
  final Widget avatar;
  final Widget logo;
  final VoidCallback onOpenAccount;
  final VoidCallback onOpenServices;
  final VoidCallback onOpenMessages;
  final ValueChanged<String> onAction;
  final Future<void> Function()? onRefresh;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final actions = isStudent
        ? const [
            _HomeAction(
              'booking',
              'Book a space',
              Icons.account_balance_outlined,
            ),
            _HomeAction(
              'attendance',
              'Check in',
              Icons.qr_code_scanner_rounded,
            ),
            _HomeAction(
              'maintenance',
              'Report an issue',
              Icons.handyman_outlined,
            ),
            _HomeAction(
              'messages',
              'Messages',
              Icons.chat_bubble_outline_rounded,
            ),
          ]
        : const [
            _HomeAction('maintenance', 'Maintenance', Icons.handyman_outlined),
            _HomeAction('schedule', 'Schedule', Icons.calendar_month_outlined),
            _HomeAction('announcements', 'Announce', Icons.campaign_outlined),
            _HomeAction(
              'messages',
              'Messages',
              Icons.chat_bubble_outline_rounded,
            ),
          ];
    final more = isStudent
        ? const [
            _HomeAction('schedule', 'Schedule', Icons.calendar_month_outlined),
            _HomeAction(
              'announcements',
              'Announcements',
              Icons.campaign_outlined,
            ),
          ]
        : const [
            _HomeAction('booking', 'Bookings', Icons.meeting_room_outlined),
            _HomeAction('attendance', 'Attendance', Icons.qr_code_2_rounded),
          ];
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: GradientWavesBackdrop.isActive(context)
            ? null
            : LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color.lerp(colors.surface, colors.primary, dark ? .07 : .09)!,
                  colors.surface,
                  Color.lerp(colors.surface, colors.primary, dark ? .04 : .07)!,
                ],
              ),
      ),
      child: CustomPaint(
        painter: GradientWavesBackdrop.isActive(context)
            ? null
            : _ShowcaseBackdrop(colors),
        child: SafeArea(
          bottom: false,
          child: CampusEdgeRefresh(
            onRefresh: onRefresh,
            child: LayoutBuilder(
              builder: (context, viewport) => CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 126),
                    sliver: SliverToBoxAdapter(
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 760),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  logo,
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      'UniServe',
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleLarge
                                          ?.copyWith(
                                            fontWeight: FontWeight.w800,
                                            letterSpacing: -.5,
                                          ),
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'Open account',
                                    onPressed: onOpenAccount,
                                    icon: avatar,
                                  ),
                                  IconButton(
                                    tooltip: 'Open inbox',
                                    onPressed: onOpenMessages,
                                    icon: Badge(
                                      isLabelVisible:
                                          messageCount > 0 ||
                                          announcementCount > 0,
                                      child: const Icon(
                                        Icons.notifications_none_rounded,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              SizedBox(
                                height: viewport.maxWidth < 360 ? 176 : 170,
                                child: Stack(
                                  clipBehavior: Clip.none,
                                  children: [
                                    Positioned.fill(
                                      child: IgnorePointer(
                                        child: CustomPaint(
                                          painter: _CampusStagePainter(colors),
                                        ),
                                      ),
                                    ),
                                    Positioned(
                                      right: -18,
                                      bottom: -5,
                                      width: viewport.maxWidth < 360
                                          ? 184
                                          : 232,
                                      height: viewport.maxWidth < 360
                                          ? 130
                                          : 158,
                                      child: IgnorePointer(
                                        child: _ThemedArtwork(
                                          asset: 'assets/showcase_campus.png',
                                          color: colors.primary,
                                        ),
                                      ),
                                    ),
                                    Positioned(
                                      left: 2,
                                      right: viewport.maxWidth < 360
                                          ? 106
                                          : 142,
                                      top: 26,
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'Hi, $name',
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: Theme.of(context)
                                                .textTheme
                                                .headlineMedium
                                                ?.copyWith(
                                                  fontWeight: FontWeight.w800,
                                                  letterSpacing: -.9,
                                                ),
                                          ),
                                          const SizedBox(height: 8),
                                          Text(
                                            isStudent
                                                ? 'Your campus day'
                                                : 'Your campus workday',
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodyMedium
                                                ?.copyWith(
                                                  color:
                                                      colors.onSurfaceVariant,
                                                ),
                                          ),
                                          const SizedBox(height: 10),
                                          Container(
                                            width: 42,
                                            height: 2,
                                            decoration: BoxDecoration(
                                              color: colors.primary.withValues(
                                                alpha: .8,
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(2),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              _TodayCarousel(
                                messageCount: messageCount,
                                announcementCount: announcementCount,
                                onMessages: onOpenMessages,
                                onSchedule: () => onAction('schedule'),
                                onAnnouncements: () =>
                                    onAction('announcements'),
                              ),
                              const SizedBox(height: 16),
                              _SectionTitle(
                                title: 'Quick actions',
                                icon: Icons.grid_view_rounded,
                                trailing: TextButton(
                                  onPressed: onOpenServices,
                                  child: const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text('See all'),
                                      SizedBox(width: 4),
                                      Icon(
                                        Icons.arrow_forward_rounded,
                                        size: 17,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(height: 10),
                              LayoutBuilder(
                                builder: (context, bounds) {
                                  final columns = bounds.maxWidth >= 340
                                      ? 4
                                      : 2;
                                  const gap = 8.0;
                                  final width =
                                      (bounds.maxWidth - gap * (columns - 1)) /
                                      columns;
                                  return Wrap(
                                    spacing: gap,
                                    runSpacing: gap,
                                    children: [
                                      for (final action in actions)
                                        SizedBox(
                                          width: width,
                                          child: _QuickTile(
                                            action: action,
                                            onTap: () => onAction(action.kind),
                                          ),
                                        ),
                                    ],
                                  );
                                },
                              ),
                              const SizedBox(height: 20),
                              const _SectionTitle(
                                title: 'More services',
                                icon: Icons.layers_outlined,
                              ),
                              const SizedBox(height: 10),
                              for (final action in more) ...[
                                _ServiceTile(
                                  action: action,
                                  onTap: () => onAction(action.kind),
                                ),
                                const SizedBox(height: 9),
                              ],
                            ],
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
      ),
    );
  }
}

class _HomeAction {
  const _HomeAction(this.kind, this.label, this.icon);
  final String kind;
  final String label;
  final IconData icon;
}

class _ThemedArtwork extends StatelessWidget {
  const _ThemedArtwork({required this.asset, required this.color});

  final String asset;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final shadow = Color.lerp(color, scheme.surface, dark ? .72 : .26)!;
    final light = Color.lerp(color, scheme.onSurface, dark ? .48 : .70)!;

    // Both illustrations share one material: their original lighting becomes
    // the active theme's shadow and highlight, while the PNG alpha is retained.
    final palette = ColorFilter.matrix([
      .2126 * (light.r - shadow.r),
      .7152 * (light.r - shadow.r),
      .0722 * (light.r - shadow.r),
      0,
      shadow.r * 255,
      .2126 * (light.g - shadow.g),
      .7152 * (light.g - shadow.g),
      .0722 * (light.g - shadow.g),
      0,
      shadow.g * 255,
      .2126 * (light.b - shadow.b),
      .7152 * (light.b - shadow.b),
      .0722 * (light.b - shadow.b),
      0,
      shadow.b * 255,
      0,
      0,
      0,
      1,
      0,
    ]);
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (bounds) => const RadialGradient(
        radius: .76,
        stops: [0, .66, 1],
        colors: [Colors.white, Colors.white, Colors.transparent],
      ).createShader(bounds),
      child: ColorFiltered(
        colorFilter: palette,
        child: Image.asset(asset, fit: BoxFit.contain),
      ),
    );
  }
}

class _CampusStagePainter extends CustomPainter {
  const _CampusStagePainter(this.colors);
  final ColorScheme colors;

  @override
  void paint(Canvas canvas, Size size) {
    final glow = Rect.fromCircle(
      center: Offset(size.width * .78, size.height * .75),
      radius: size.width * .48,
    );
    canvas.drawOval(
      glow,
      Paint()
        ..shader = RadialGradient(
          colors: [
            colors.primary.withValues(alpha: .25),
            colors.primary.withValues(alpha: .07),
            Colors.transparent,
          ],
        ).createShader(glow),
    );
    final sweep = Path()
      ..moveTo(size.width * .24, size.height * .98)
      ..cubicTo(
        size.width * .49,
        size.height * .78,
        size.width * .73,
        size.height * 1.18,
        size.width * 1.04,
        size.height * .58,
      );
    canvas.drawPath(
      sweep,
      Paint()
        ..color = colors.primary.withValues(alpha: .19)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 12
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10),
    );
    canvas.drawPath(
      sweep,
      Paint()
        ..color = colors.primary.withValues(alpha: .38)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
  }

  @override
  bool shouldRepaint(covariant _CampusStagePainter old) => old.colors != colors;
}

enum _MiniIllustrationKind { calendar, megaphone }

class _MiniIllustration extends StatelessWidget {
  const _MiniIllustration({required this.kind, required this.color});
  final _MiniIllustrationKind kind;
  final Color color;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _MiniIllustrationPainter(
      kind: kind,
      color: color,
      surface: Theme.of(context).colorScheme.surface,
    ),
  );
}

class _MiniIllustrationPainter extends CustomPainter {
  const _MiniIllustrationPainter({
    required this.kind,
    required this.color,
    required this.surface,
  });
  final _MiniIllustrationKind kind;
  final Color color;
  final Color surface;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 120, size.height / 110);
    final shadow = Paint()
      ..color = Colors.black.withValues(alpha: .26)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9);
    final edge = Color.lerp(color, Colors.white, .48)!;
    final face = Color.lerp(surface, color, .25)!;
    if (kind == _MiniIllustrationKind.calendar) {
      final sheet = Path()
        ..moveTo(22, 21)
        ..lineTo(104, 16)
        ..lineTo(111, 83)
        ..lineTo(30, 91)
        ..close();
      canvas.drawPath(sheet.shift(const Offset(3, 8)), shadow);
      canvas.drawPath(
        sheet,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [edge, face, color.withValues(alpha: .68)],
          ).createShader(const Rect.fromLTWH(18, 14, 96, 82)),
      );
      canvas.drawPath(
        sheet,
        Paint()
          ..color = edge.withValues(alpha: .88)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2,
      );
      canvas.drawLine(
        const Offset(25, 38),
        const Offset(106, 33),
        Paint()
          ..color = color.withValues(alpha: .86)
          ..strokeWidth = 6,
      );
      for (var i = 0; i < 3; i++) {
        canvas.drawCircle(Offset(42 + i * 25, 16), 4, Paint()..color = edge);
        for (var j = 0; j < 2; j++) {
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(36 + i * 24.0, 48 + j * 18.0, 12, 9),
              const Radius.circular(2),
            ),
            Paint()
              ..color = color.withValues(alpha: i == 1 && j == 0 ? .8 : .32),
          );
        }
      }
    } else {
      final cone = Path()
        ..moveTo(25, 45)
        ..lineTo(88, 18)
        ..quadraticBezierTo(106, 48, 91, 80)
        ..lineTo(27, 62)
        ..close();
      canvas.drawPath(cone.shift(const Offset(3, 8)), shadow);
      canvas.drawPath(
        cone,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [edge, face, color],
          ).createShader(const Rect.fromLTWH(20, 18, 88, 66)),
      );
      canvas.drawOval(
        const Rect.fromLTWH(81, 17, 25, 64),
        Paint()..color = edge,
      );
      canvas.drawOval(
        const Rect.fromLTWH(86, 26, 15, 46),
        Paint()..color = surface.withValues(alpha: .8),
      );
      final handle = Path()
        ..moveTo(34, 63)
        ..lineTo(52, 68)
        ..lineTo(47, 96)
        ..lineTo(35, 94)
        ..close();
      canvas.drawPath(handle, Paint()..color = color);
      for (final line in [
        (const Offset(106, 28), const Offset(117, 20)),
        (const Offset(109, 48), const Offset(120, 47)),
        (const Offset(105, 68), const Offset(117, 76)),
      ]) {
        canvas.drawLine(
          line.$1,
          line.$2,
          Paint()
            ..color = edge
            ..strokeWidth = 2.4
            ..strokeCap = StrokeCap.round,
        );
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _MiniIllustrationPainter old) =>
      old.kind != kind || old.color != color || old.surface != surface;
}

class _ShowcaseBackdrop extends CustomPainter {
  const _ShowcaseBackdrop(this.colors);
  final ColorScheme colors;

  @override
  void paint(Canvas canvas, Size size) {
    final upperLight = Rect.fromCircle(
      center: Offset(size.width * .78, size.height * .09),
      radius: size.width * .76,
    );
    canvas.drawOval(
      upperLight,
      Paint()
        ..shader = RadialGradient(
          colors: [
            colors.primary.withValues(alpha: .13),
            colors.primary.withValues(alpha: .035),
            Colors.transparent,
          ],
        ).createShader(upperLight),
    );
    final wave = Path()
      ..moveTo(0, size.height * .84)
      ..cubicTo(
        size.width * .3,
        size.height * .78,
        size.width * .55,
        size.height * .96,
        size.width,
        size.height * .79,
      )
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(
      wave,
      Paint()..color = colors.primary.withValues(alpha: .11),
    );
    final rim = Path()
      ..moveTo(0, size.height * .84)
      ..cubicTo(
        size.width * .3,
        size.height * .78,
        size.width * .55,
        size.height * .96,
        size.width,
        size.height * .79,
      );
    canvas.drawPath(
      rim,
      Paint()
        ..color = colors.primary.withValues(alpha: .34)
        ..strokeWidth = 1
        ..style = PaintingStyle.stroke,
    );
  }

  @override
  bool shouldRepaint(covariant _ShowcaseBackdrop oldDelegate) =>
      oldDelegate.colors != colors;
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title, required this.icon, this.trailing});
  final String title;
  final IconData icon;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(icon, color: Theme.of(context).colorScheme.primary, size: 21),
      const SizedBox(width: 9),
      Expanded(
        child: Text(
          title,
          style: Theme.of(context).textTheme.titleLarge
              ?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -.4),
        ),
      ),
      ?trailing,
    ],
  );
}

class _ShowcaseSurface extends StatefulWidget {
  const _ShowcaseSurface({
    required this.child,
    required this.onTap,
    this.radius = 25,
    this.emphasis = false,
  });
  final Widget child;
  final VoidCallback onTap;
  final double radius;
  final bool emphasis;

  @override
  State<_ShowcaseSurface> createState() => _ShowcaseSurfaceState();
}

class _ShowcaseSurfaceState extends State<_ShowcaseSurface> {
  Offset? _light;

  void _move(PointerEvent event) {
    if (MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.highContrastOf(context)) {
      return;
    }
    if (_light == event.localPosition) {
      return;
    }
    setState(() => _light = event.localPosition);
  }

  void _clear() {
    if (_light == null) return;
    setState(() => _light = null);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final highContrast = MediaQuery.highContrastOf(context);
    final gleam = Color.lerp(colors.primary, colors.secondary, .32)!;
    return MouseRegion(
      onHover: _move,
      onExit: (_) => _clear(),
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: _move,
        onPointerMove: _move,
        onPointerUp: (_) => _clear(),
        onPointerCancel: (_) => _clear(),
        child: SpringPressable(
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(widget.radius),
              boxShadow: highContrast
                  ? null
                  : [
                      BoxShadow(
                        color: colors.shadow.withValues(
                          alpha: dark ? (widget.emphasis ? .48 : .28) : .12,
                        ),
                        blurRadius: widget.emphasis ? 30 : 18,
                        offset: Offset(0, widget.emphasis ? 13 : 7),
                      ),
                      BoxShadow(
                        color: gleam.withValues(
                          alpha: widget.emphasis ? (dark ? .17 : .10) : .04,
                        ),
                        blurRadius: widget.emphasis ? 28 : 12,
                        offset: const Offset(0, 6),
                      ),
                    ],
            ),
            child: Material(
              color: Colors.transparent,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(widget.radius),
              ),
              clipBehavior: Clip.antiAlias,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(widget.radius),
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            Color.lerp(
                              colors.surfaceContainer,
                              gleam,
                              widget.emphasis ? (dark ? .22 : .12) : .06,
                            )!,
                            colors.surfaceContainer,
                            Color.lerp(
                              colors.surfaceContainer,
                              colors.primary,
                              widget.emphasis ? (dark ? .16 : .09) : .07,
                            )!,
                          ],
                        ),
                      ),
                    ),
                  ),
                  Positioned.fill(
                    child: IgnorePointer(
                      child: CustomPaint(
                        painter: _MaterialLightPainter(
                          gleam: gleam,
                          outline: colors.outlineVariant,
                          spot: MediaQuery.disableAnimationsOf(context)
                              ? null
                              : _light,
                          dark: dark,
                          highContrast: highContrast,
                          radius: widget.radius,
                          emphasis: widget.emphasis,
                        ),
                      ),
                    ),
                  ),
                  InkWell(onTap: widget.onTap, child: widget.child),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MaterialLightPainter extends CustomPainter {
  const _MaterialLightPainter({
    required this.gleam,
    required this.outline,
    required this.spot,
    required this.dark,
    required this.highContrast,
    required this.radius,
    required this.emphasis,
  });

  final Color gleam;
  final Color outline;
  final Offset? spot;
  final bool dark;
  final bool highContrast;
  final double radius;
  final bool emphasis;

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    final shape = RRect.fromRectAndRadius(
      bounds.deflate(.6),
      Radius.circular(radius),
    );
    if (!highContrast) {
      if (emphasis) {
        canvas.drawRRect(
          shape,
          Paint()
            ..shader = RadialGradient(
              center: const Alignment(1, 1),
              radius: 1.1,
              colors: [
                gleam.withValues(alpha: dark ? .16 : .10),
                Colors.transparent,
              ],
            ).createShader(bounds),
        );
      }
      // Restrict the moving reflection to the surface; text is painted later.
      if (spot case final point?) {
        canvas.save();
        canvas.clipRRect(shape);
        canvas.drawRect(
          bounds,
          Paint()
            ..shader = RadialGradient(
              center: Alignment(
                (point.dx / size.width) * 2 - 1,
                (point.dy / size.height) * 2 - 1,
              ),
              radius: .68,
              colors: [
                gleam.withValues(alpha: dark ? .30 : .19),
                gleam.withValues(alpha: .08),
                Colors.transparent,
              ],
              stops: const [0, .35, 1],
            ).createShader(bounds),
        );
        canvas.restore();
      }
      canvas.drawRRect(
        shape,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              gleam.withValues(alpha: dark ? .33 : .27),
              outline.withValues(alpha: .15),
              gleam.withValues(alpha: dark ? .18 : .12),
            ],
          ).createShader(bounds)
          ..style = PaintingStyle.stroke
          ..strokeWidth = .9,
      );
      // The corner catches the light; each adjoining edge fades separately.
      final litCorner = Path()
        ..moveTo(1.1, radius + 1.1)
        ..arcToPoint(
          Offset(radius + 1.1, 1.1),
          radius: Radius.circular(radius),
        );
      final topEdge = Rect.fromLTWH(
        radius + 1.1,
        .55,
        size.width * (emphasis ? .35 : .45) - radius - 1.1,
        1.1,
      );
      final sideEdge = Rect.fromLTWH(
        .55,
        radius + 1.1,
        1.1,
        size.height * (emphasis ? .24 : .27) - radius - 1.1,
      );
      if (emphasis) {
        canvas.drawPath(
          litCorner,
          Paint()
            ..color = gleam.withValues(alpha: dark ? .23 : .14)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 4
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
        );
      }
      canvas.drawPath(
        litCorner,
        Paint()
          ..color = gleam.withValues(alpha: dark ? .72 : .54)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.1,
      );
      canvas.drawRect(
        topEdge,
        Paint()
          ..shader = LinearGradient(
            colors: [
              gleam.withValues(alpha: dark ? .72 : .54),
              Colors.transparent,
            ],
          ).createShader(topEdge),
      );
      canvas.drawRect(
        sideEdge,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              gleam.withValues(alpha: dark ? .72 : .54),
              Colors.transparent,
            ],
          ).createShader(sideEdge),
      );
      if (emphasis) {
        final lowerRim = Rect.fromLTWH(
          size.width * .42,
          size.height - 3,
          size.width * .48,
          2,
        );
        canvas.drawRect(
          lowerRim,
          Paint()
            ..shader = LinearGradient(
              colors: [
                Colors.transparent,
                gleam.withValues(alpha: dark ? .9 : .6),
                Colors.transparent,
              ],
            ).createShader(lowerRim),
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _MaterialLightPainter old) =>
      old.gleam != gleam ||
      old.outline != outline ||
      old.spot != spot ||
      old.dark != dark ||
      old.highContrast != highContrast ||
      old.radius != radius ||
      old.emphasis != emphasis;
}

class _TodayCarousel extends StatefulWidget {
  const _TodayCarousel({
    required this.messageCount,
    required this.announcementCount,
    required this.onMessages,
    required this.onSchedule,
    required this.onAnnouncements,
  });

  final int messageCount;
  final int announcementCount;
  final VoidCallback onMessages;
  final VoidCallback onSchedule;
  final VoidCallback onAnnouncements;

  @override
  State<_TodayCarousel> createState() => _TodayCarouselState();
}

class _TodayCarouselState extends State<_TodayCarousel> {
  int _page = 0;
  double _dragDistance = 0;

  void _select(int page) {
    if (page == _page || page < 0 || page > 2) return;
    setState(() => _page = page);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final noMotion = MediaQuery.disableAnimationsOf(context);
    final cards = [
      _HeroCard(
        key: const ValueKey(0),
        badge: 'Today',
        title: widget.messageCount > 0
            ? '${widget.messageCount} unread ${widget.messageCount == 1 ? 'message' : 'messages'}'
            : 'No unread messages',
        subtitle: widget.announcementCount > 0
            ? '${widget.announcementCount} new ${widget.announcementCount == 1 ? 'announcement' : 'announcements'}'
            : 'Check your schedule and campus updates.',
        actionLabel: widget.messageCount > 0 ? 'Open inbox' : 'View schedule',
        art: _ThemedArtwork(
          asset: 'assets/showcase_cap.png',
          color: scheme.primary,
        ),
        onTap: widget.messageCount > 0 ? widget.onMessages : widget.onSchedule,
      ),
      _HeroCard(
        key: const ValueKey(1),
        badge: 'Plan ahead',
        title: 'Your schedule',
        subtitle: 'Classes, bookings and plans in one place.',
        actionLabel: 'View schedule',
        art: _MiniIllustration(
          kind: _MiniIllustrationKind.calendar,
          color: scheme.primary,
        ),
        onTap: widget.onSchedule,
      ),
      _HeroCard(
        key: const ValueKey(2),
        badge: 'Campus news',
        title: widget.announcementCount > 0
            ? '${widget.announcementCount} campus updates'
            : 'Stay in the loop',
        subtitle: 'Important announcements from your campus.',
        actionLabel: 'View updates',
        art: _MiniIllustration(
          kind: _MiniIllustrationKind.megaphone,
          color: scheme.primary,
        ),
        onTap: widget.onAnnouncements,
      ),
    ];
    return Column(
      children: [
        GestureDetector(
          behavior: HitTestBehavior.translucent,
          onHorizontalDragStart: (_) => _dragDistance = 0,
          onHorizontalDragUpdate: (details) =>
              _dragDistance += details.delta.dx,
          onHorizontalDragEnd: (details) {
            final velocity = details.primaryVelocity ?? 0;
            if (_dragDistance.abs() < 38 && velocity.abs() < 300) return;
            _select(_page + (_dragDistance < 0 || velocity < -300 ? 1 : -1));
          },
          child: AnimatedSize(
            duration: noMotion
                ? Duration.zero
                : const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
            child: AnimatedSwitcher(
              duration: noMotion
                  ? Duration.zero
                  : const Duration(milliseconds: 220),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              transitionBuilder: (child, animation) => FadeTransition(
                opacity: animation,
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: const Offset(.06, 0),
                    end: Offset.zero,
                  ).animate(animation),
                  child: child,
                ),
              ),
              child: cards[_page],
            ),
          ),
        ),
        const SizedBox(height: 4),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var page = 0; page < cards.length; page++)
              Semantics(
                label: 'Show card ${page + 1} of 3',
                selected: page == _page,
                button: true,
                child: SizedBox(
                  width: 36,
                  height: 28,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(20),
                    onTap: () => _select(page),
                    child: Center(
                      child: AnimatedContainer(
                        duration: noMotion
                            ? Duration.zero
                            : const Duration(milliseconds: 180),
                        width: page == _page ? 17 : 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: scheme.primary.withValues(
                            alpha: page == _page ? 1 : .36,
                          ),
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _HeroCard extends StatelessWidget {
  const _HeroCard({
    super.key,
    required this.badge,
    required this.title,
    required this.subtitle,
    required this.actionLabel,
    required this.art,
    required this.onTap,
  });

  final String badge;
  final String title;
  final String subtitle;
  final String actionLabel;
  final Widget art;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return _ShowcaseSurface(
      onTap: onTap,
      radius: 30,
      emphasis: true,
      child: LayoutBuilder(
        builder: (context, bounds) {
          final compact = bounds.maxWidth < 320;
          final inset = compact ? 16.0 : 19.0;
          return SizedBox(
            height: compact ? 234 : 214,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  right: compact ? -12 : -14,
                  bottom: compact ? -10 : -14,
                  width: compact ? 116 : 165,
                  height: compact ? 124 : 158,
                  child: IgnorePointer(child: art),
                ),
                Positioned.fill(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(inset, 17, 16, 17),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                colors.primary.withValues(alpha: .30),
                                colors.primary.withValues(alpha: .12),
                              ],
                            ),
                            borderRadius: BorderRadius.circular(22),
                            border: Border.all(
                              color: colors.primary.withValues(alpha: .28),
                            ),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.calendar_today_outlined,
                                  size: 15,
                                  color: colors.primary,
                                ),
                                const SizedBox(width: 7),
                                Text(
                                  badge,
                                  style: Theme.of(context).textTheme.labelMedium
                                      ?.copyWith(fontWeight: FontWeight.w700),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 11),
                        SizedBox(
                          width: bounds.maxWidth - (compact ? 64 : 82),
                          child: Text(
                            title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleLarge
                                ?.copyWith(
                                  fontSize: compact ? 20 : 21,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -.5,
                                ),
                          ),
                        ),
                        const SizedBox(height: 5),
                        SizedBox(
                          width: bounds.maxWidth - (compact ? 116 : 135),
                          child: Text(
                            subtitle,
                            maxLines: compact ? 3 : 2,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(color: colors.onSurfaceVariant),
                          ),
                        ),
                        const Spacer(),
                        _ShowcaseActionButton(label: actionLabel, onTap: onTap),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _ShowcaseActionButton extends StatelessWidget {
  const _ShowcaseActionButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final highContrast = MediaQuery.highContrastOf(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        boxShadow: highContrast
            ? null
            : [
                BoxShadow(
                  color: colors.primary.withValues(alpha: dark ? .24 : .14),
                  blurRadius: 12,
                  offset: const Offset(0, 5),
                ),
              ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(24),
        clipBehavior: Clip.antiAlias,
        child: CustomPaint(
          foregroundPainter: _ActionEdgePainter(
            highlight: Color.lerp(colors.primary, Colors.white, .62)!,
            shade: colors.onPrimary,
            highContrast: highContrast,
          ),
          child: Ink(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color.lerp(
                    colors.primary,
                    colors.secondary,
                    dark ? .35 : .16,
                  )!,
                  colors.primary,
                ],
              ),
            ),
            child: InkWell(
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 15,
                  vertical: 10,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelMedium
                            ?.copyWith(
                              color: colors.onPrimary,
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Icon(
                      Icons.arrow_forward_rounded,
                      size: 17,
                      color: colors.onPrimary,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ActionEdgePainter extends CustomPainter {
  const _ActionEdgePainter({
    required this.highlight,
    required this.shade,
    required this.highContrast,
  });

  final Color highlight;
  final Color shade;
  final bool highContrast;

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    final outline = RRect.fromRectAndRadius(
      bounds.deflate(.6),
      const Radius.circular(24),
    );
    canvas.drawRRect(
      outline,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: highContrast
              ? [shade, shade]
              : [
                  highlight.withValues(alpha: .86),
                  highlight.withValues(alpha: .30),
                  shade.withValues(alpha: .17),
                ],
        ).createShader(bounds)
        ..style = PaintingStyle.stroke
        ..strokeWidth = highContrast ? 1.5 : 1,
    );
    if (highContrast) return;
    final top = Rect.fromLTWH(24, 1, size.width * .52, 1);
    canvas.drawRect(
      top,
      Paint()
        ..shader = LinearGradient(
          colors: [
            highlight.withValues(alpha: .65),
            highlight.withValues(alpha: .35),
            Colors.transparent,
          ],
        ).createShader(top),
    );
  }

  @override
  bool shouldRepaint(covariant _ActionEdgePainter old) =>
      old.highlight != highlight ||
      old.shade != shade ||
      old.highContrast != highContrast;
}

class _QuickTile extends StatelessWidget {
  const _QuickTile({required this.action, required this.onTap});
  final _HomeAction action;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final label = switch (action.kind) {
      'booking' => 'Book a\nspace',
      'maintenance' when action.label == 'Report an issue' => 'Report\nissue',
      _ => action.label,
    };
    return _ShowcaseSurface(
      onTap: onTap,
      radius: 19,
      child: SizedBox(
        height: 112,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 13),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              ShaderMask(
                shaderCallback: (bounds) => LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [colors.secondary, colors.primary],
                ).createShader(bounds),
                child: Icon(action.icon, color: Colors.white, size: 30),
              ),
              const SizedBox(height: 12),
              Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  fontSize: 12,
                  height: 1.12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ServiceTile extends StatelessWidget {
  const _ServiceTile({required this.action, required this.onTap});
  final _HomeAction action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return _ShowcaseSurface(
      onTap: onTap,
      radius: 22,
      child: SizedBox(
        height: 94,
        child: LayoutBuilder(
          builder: (context, bounds) {
            final showArt =
                bounds.maxWidth >= 340 && action.kind != 'attendance';
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          colors.primary.withValues(alpha: .28),
                          colors.primary.withValues(alpha: .09),
                        ],
                      ),
                      borderRadius: BorderRadius.circular(15),
                      border: Border.all(
                        color: colors.primary.withValues(alpha: .24),
                      ),
                    ),
                    child: SizedBox.square(
                      dimension: 48,
                      child: Icon(action.icon, color: colors.primary, size: 27),
                    ),
                  ),
                  const SizedBox(width: 13),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          action.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          action.kind == 'schedule'
                              ? 'See events and updates.'
                              : action.kind == 'announcements'
                              ? 'Important campus messages.'
                              : 'Open campus service.',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: colors.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                  if (showArt)
                    SizedBox(
                      width: 64,
                      height: 76,
                      child: IgnorePointer(
                        child: _MiniIllustration(
                          kind: action.kind == 'announcements'
                              ? _MiniIllustrationKind.megaphone
                              : _MiniIllustrationKind.calendar,
                          color: colors.primary,
                        ),
                      ),
                    ),
                  const SizedBox(width: 5),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: colors.primary.withValues(alpha: .16),
                      shape: BoxShape.circle,
                    ),
                    child: SizedBox.square(
                      dimension: 26,
                      child: Icon(
                        Icons.arrow_forward_rounded,
                        color: colors.primary,
                        size: 17,
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
