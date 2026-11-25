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
              'Book a\nspace',
              Icons.account_balance_outlined,
            ),
            _HomeAction(
              'attendance',
              'Check in',
              Icons.qr_code_scanner_rounded,
            ),
            _HomeAction(
              'maintenance',
              'Report an\nissue',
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
                                  IconButton(
                                    tooltip: 'Open account',
                                    onPressed: onOpenAccount,
                                    icon: avatar,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 24),
                              SizedBox(
                                height: 172,
                                child: Stack(
                                  children: [
                                    Positioned(
                                      right: -18,
                                      bottom: -5,
                                      width: 216,
                                      height: 159,
                                      child: IgnorePointer(
                                        child: Image.asset(
                                          'assets/showcase_campus.png',
                                          fit: BoxFit.contain,
                                        ),
                                      ),
                                    ),
                                    Positioned(
                                      left: 0,
                                      right: 105,
                                      top: 12,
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
                                                  letterSpacing: -.8,
                                                ),
                                          ),
                                          const SizedBox(height: 6),
                                          Text(
                                            isStudent
                                                ? 'Your campus day'
                                                : 'Your campus workday',
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodyLarge
                                                ?.copyWith(
                                                  color:
                                                      colors.onSurfaceVariant,
                                                ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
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
                              const SizedBox(height: 30),
                              _SectionTitle(
                                title: 'Quick actions',
                                icon: Icons.grid_view_rounded,
                                trailing: TextButton(
                                  onPressed: onOpenServices,
                                  child: const Text('See all  →'),
                                ),
                              ),
                              const SizedBox(height: 14),
                              LayoutBuilder(
                                builder: (context, bounds) {
                                  final columns = bounds.maxWidth >= 340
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
                              const SizedBox(height: 32),
                              const _SectionTitle(
                                title: 'More services',
                                icon: Icons.layers_outlined,
                              ),
                              const SizedBox(height: 14),
                              for (final action in more) ...[
                                _ServiceTile(
                                  action: action,
                                  onTap: () => onAction(action.kind),
                                ),
                                const SizedBox(height: 12),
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

class _ShowcaseSurface extends StatelessWidget {
  const _ShowcaseSurface({
    required this.child,
    required this.onTap,
    this.radius = 25,
  });
  final Widget child;
  final VoidCallback onTap;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final highContrast = MediaQuery.highContrastOf(context);
    return SpringPressable(
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          boxShadow: highContrast
              ? null
              : [
                  BoxShadow(
                    color: colors.shadow.withValues(alpha: dark ? .28 : .10),
                    blurRadius: 20,
                    offset: const Offset(0, 9),
                  ),
                ],
        ),
        child: Material(
          color: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radius),
          ),
          clipBehavior: Clip.antiAlias,
          child: Ink(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(radius),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color.lerp(colors.surfaceContainerLow, colors.onSurface, dark ? .08 : .018)!,
                  colors.surfaceContainerLow,
                  Color.lerp(colors.surfaceContainerLow, colors.primary, dark ? .11 : .055)!,
                ],
              ),
              border: Border.all(
                color: colors.onSurface.withValues(alpha: dark ? .14 : .09),
              ),
            ),
            child: InkWell(onTap: onTap, child: child),
          ),
        ),
      ),
    );
  }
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
    final dark = Theme.of(context).brightness == Brightness.dark;
    final title = messageCount > 0
        ? '$messageCount unread ${messageCount == 1 ? 'message' : 'messages'}'
        : 'No unread messages';
    final subtitle = announcementCount > 0
        ? '$announcementCount new ${announcementCount == 1 ? 'announcement' : 'announcements'}'
        : 'Check your schedule and campus updates.';
    return _ShowcaseSurface(
      onTap: onTap,
      radius: 30,
      child: Container(
        constraints: const BoxConstraints(minHeight: 220),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              colors.surfaceContainerLow.withValues(alpha: .96),
              Color.lerp(colors.surfaceContainerLow, colors.primary, dark ? .23 : .12)!,
            ],
          ),
        ),
        child: Stack(
          children: [
            Positioned(
              right: -10,
              bottom: -5,
              width: 145,
              height: 150,
              child: IgnorePointer(
                child: Image.asset('assets/showcase_cap.png', fit: BoxFit.contain),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(22),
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
                  const SizedBox(height: 16),
                  SizedBox(
                    width: 216,
                    child: Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleLarge
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                  ),
                  const SizedBox(height: 5),
                  SizedBox(
                    width: 180,
                    child: Text(
                      subtitle,
                      style: Theme.of(context).textTheme.bodyMedium
                          ?.copyWith(color: colors.onSurfaceVariant),
                    ),
                  ),
                  const SizedBox(height: 20),
                  FilledButton.icon(
                    onPressed: onTap,
                    iconAlignment: IconAlignment.end,
                    icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                    label: Text(
                      messageCount > 0
                          ? 'Open inbox'
                          : announcementCount > 0
                          ? 'View updates'
                          : 'View schedule',
                    ),
                  ),
                ],
              ),
            ),
          ],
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
        height: 112,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 14),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(action.icon, color: colors.primary, size: 30),
              const SizedBox(height: 10),
              Text(
                action.label,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelMedium
                    ?.copyWith(fontWeight: FontWeight.w700),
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
        height: 86,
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

class _CampusIllustration extends CustomPainter {
  const _CampusIllustration(this.colors);
  final ColorScheme colors;
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = colors.primary.withValues(alpha: .16);
    canvas.drawOval(Rect.fromLTWH(0, size.height * .72, size.width, 44), paint);
    final stroke = Paint()
      ..color = colors.primary.withValues(alpha: .55)
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round;
    final roof = Path()
      ..moveTo(8, 53)
      ..lineTo(size.width / 2, 12)
      ..lineTo(size.width - 8, 53)
      ..close();
    canvas.drawPath(roof, stroke);
    canvas.drawLine(const Offset(24, 65), Offset(size.width - 24, 65), stroke);
    for (var x = 35.0; x < size.width - 30; x += 32) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, 68, 13, 58),
          const Radius.circular(3),
        ),
        Paint()..color = colors.primary.withValues(alpha: .27),
      );
    }
    canvas.drawLine(
      const Offset(18, 128),
      Offset(size.width - 18, 128),
      stroke,
    );
  }

  @override
  bool shouldRepaint(covariant _CampusIllustration oldDelegate) =>
      oldDelegate.colors != colors;
}

class _CapIllustration extends CustomPainter {
  const _CapIllustration(this.colors);
  final ColorScheme colors;
  @override
  void paint(Canvas canvas, Size size) {
    final shadow = Paint()..color = colors.primary.withValues(alpha: .12);
    canvas.drawOval(Rect.fromLTWH(8, 108, 140, 40), shadow);
    final book = Paint()..color = colors.primary.withValues(alpha: .24);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(28, 96, 110, 25),
        const Radius.circular(6),
      ),
      book,
    );
    final cap = Paint()..color = colors.onSurface.withValues(alpha: .78);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(49, 63, 72, 43),
        const Radius.circular(8),
      ),
      cap,
    );
    final top = Path()
      ..moveTo(6, 61)
      ..lineTo(83, 25)
      ..lineTo(158, 61)
      ..lineTo(83, 91)
      ..close();
    canvas.drawPath(
      top,
      Paint()..color = colors.primary.withValues(alpha: .86),
    );
    final tassel = Paint()
      ..color = colors.secondary
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke;
    final line = Path()
      ..moveTo(83, 60)
      ..lineTo(139, 68)
      ..lineTo(139, 116);
    canvas.drawPath(line, tassel);
    canvas.drawCircle(
      const Offset(139, 119),
      7,
      Paint()..color = colors.secondary,
    );
  }

  @override
  bool shouldRepaint(covariant _CapIllustration oldDelegate) =>
      oldDelegate.colors != colors;
}
