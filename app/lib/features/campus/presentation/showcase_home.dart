import 'package:flutter/material.dart';

import '../../../core/widgets/edge_refresh.dart';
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
        gradient: LinearGradient(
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
        painter: _ShowcaseBackdrop(colors),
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
                              const SizedBox(height: 18),
                              SizedBox(
                                height: viewport.maxWidth < 360 ? 145 : 124,
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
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
                                                  letterSpacing: -.8,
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
                                        ],
                                      ),
                                    ),
                                    SizedBox(
                                      width: viewport.maxWidth < 360
                                          ? 138
                                          : 178,
                                      height: viewport.maxWidth < 360
                                          ? 145
                                          : 124,
                                      child: IgnorePointer(
                                        child: _ThemedArtwork(
                                          asset: 'assets/showcase_campus.png',
                                          color: colors.primary,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 12),
                              _HeroCard(
                                messageCount: messageCount,
                                announcementCount: announcementCount,
                                onTap: messageCount > 0
                                    ? onOpenMessages
                                    : () => onAction(
                                        announcementCount > 0
                                            ? 'announcements'
                                            : 'schedule',
                                      ),
                              ),
                              const SizedBox(height: 16),
                              _SectionTitle(
                                title: 'Quick actions',
                                icon: Icons.grid_view_rounded,
                                trailing: TextButton(
                                  onPressed: onOpenServices,
                                  child: const Text('See all  →'),
                                ),
                              ),
                              const SizedBox(height: 10),
                              LayoutBuilder(
                                builder: (context, bounds) {
                                  final columns = bounds.maxWidth >= 600
                                      ? 4
                                      : 2;
                                  const gap = 10.0;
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
  Widget build(BuildContext context) => ColorFiltered(
    colorFilter: ColorFilter.mode(
      color.withValues(alpha: .22),
      BlendMode.srcATop,
    ),
    child: Image.asset(asset, fit: BoxFit.contain),
  );
}

class _ShowcaseBackdrop extends CustomPainter {
  const _ShowcaseBackdrop(this.colors);
  final ColorScheme colors;

  @override
  void paint(Canvas canvas, Size size) {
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
      Paint()..color = colors.primary.withValues(alpha: .07),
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
        ..color = colors.primary.withValues(alpha: .18)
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
  });
  final Widget child;
  final VoidCallback onTap;
  final double radius;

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
                          alpha: dark ? .36 : .12,
                        ),
                        blurRadius: dark ? 23 : 28,
                        offset: const Offset(0, 11),
                      ),
                      BoxShadow(
                        color: gleam.withValues(alpha: dark ? .10 : .06),
                        blurRadius: 20,
                        offset: const Offset(0, 5),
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
                              colors.surfaceContainerLow,
                              gleam,
                              dark ? .17 : .09,
                            )!,
                            colors.surfaceContainerLow,
                            Color.lerp(
                              colors.surfaceContainerLow,
                              colors.primary,
                              dark ? .17 : .08,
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
  });

  final Color gleam;
  final Color outline;
  final Offset? spot;
  final bool dark;
  final bool highContrast;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    final shape = RRect.fromRectAndRadius(
      bounds.deflate(.6),
      Radius.circular(radius),
    );
    if (!highContrast) {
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
              gleam.withValues(alpha: dark ? .58 : .38),
              outline.withValues(alpha: .19),
              gleam.withValues(alpha: dark ? .28 : .14),
            ],
          ).createShader(bounds)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.1,
      );
      final top = Rect.fromLTWH(radius, 1, size.width - radius * 2, 1);
      canvas.drawRect(
        top,
        Paint()
          ..shader = LinearGradient(
            colors: [
              Colors.transparent,
              gleam.withValues(alpha: dark ? .60 : .38),
              Colors.transparent,
            ],
          ).createShader(top),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _MaterialLightPainter old) =>
      old.gleam != gleam ||
      old.outline != outline ||
      old.spot != spot ||
      old.dark != dark ||
      old.highContrast != highContrast ||
      old.radius != radius;
}

class _HeroCard extends StatelessWidget {
  const _HeroCard({
    required this.messageCount,
    required this.announcementCount,
    required this.onTap,
  });

  final int messageCount;
  final int announcementCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final title = messageCount > 0
        ? '$messageCount unread ${messageCount == 1 ? 'message' : 'messages'}'
        : 'No unread messages';
    final subtitle = announcementCount > 0
        ? '$announcementCount new ${announcementCount == 1 ? 'announcement' : 'announcements'}'
        : 'Check your schedule and campus updates.';
    return _ShowcaseSurface(
      onTap: onTap,
      radius: 30,
      child: LayoutBuilder(
        builder: (context, bounds) => Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        DecoratedBox(
                          decoration: BoxDecoration(
                            color: colors.primary.withValues(alpha: .15),
                            borderRadius: BorderRadius.circular(30),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 7,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.calendar_today_outlined,
                                  size: 17,
                                  color: colors.primary,
                                ),
                                const SizedBox(width: 7),
                                const Text(
                                  'Today',
                                  style: TextStyle(fontWeight: FontWeight.w700),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: bounds.maxWidth < 300 ? 72 : 100,
                    height: 90,
                    child: IgnorePointer(
                      child: _ThemedArtwork(
                        asset: 'assets/showcase_cap.png',
                        color: colors.primary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                subtitle,
                style: Theme.of(context).textTheme.bodyMedium
                    ?.copyWith(color: colors.onSurfaceVariant),
              ),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerLeft,
                child: _ShowcaseActionButton(
                  onTap: onTap,
                  label: messageCount > 0
                      ? 'Inbox'
                      : announcementCount > 0
                      ? 'Updates'
                      : 'Schedule',
                ),
              ),
            ],
          ),
        ),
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
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(24),
      clipBehavior: Clip.antiAlias,
      child: Ink(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color.lerp(colors.primary, colors.secondary, dark ? .35 : .16)!,
              colors.primary,
            ],
          ),
          boxShadow: [
            BoxShadow(
              color: colors.primary.withValues(alpha: dark ? .28 : .18),
              blurRadius: 12,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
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
    );
  }
}

class _QuickTile extends StatelessWidget {
  const _QuickTile({required this.action, required this.onTap});
  final _HomeAction action;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return _ShowcaseSurface(
      onTap: onTap,
      child: SizedBox(
        height: 82,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              Icon(action.icon, color: colors.primary, size: 27),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  action.label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelLarge
                      ?.copyWith(fontWeight: FontWeight.w700),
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
      child: SizedBox(
        height: 77,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: colors.primary.withValues(alpha: .12),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: SizedBox.square(
                  dimension: 48,
                  child: Icon(action.icon, color: colors.primary),
                ),
              ),
              const SizedBox(width: 14),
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
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    Text(
                      action.kind == 'schedule'
                          ? 'See events and updates.'
                          : action.kind == 'announcements'
                          ? 'Important campus messages.'
                          : 'Open campus service.',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: colors.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              Icon(Icons.arrow_forward_rounded, color: colors.primary),
            ],
          ),
        ),
      ),
    );
  }
}
