import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/edge_refresh.dart';
import '../data/campus_service_repository.dart';

class JournalServiceItem {
  const JournalServiceItem({
    required this.title,
    required this.description,
    required this.kind,
    required this.icon,
    required this.onTap,
    this.unreadCount = 0,
  });

  final String title;
  final String description;
  final String kind;
  final IconData icon;
  final VoidCallback onTap;
  final int unreadCount;
}

class JournalHome extends ConsumerStatefulWidget {
  const JournalHome({
    super.key,
    required this.name,
    required this.isStudent,
    required this.messageCount,
    required this.announcementCount,
    required this.logo,
    required this.avatar,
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
  final Widget logo;
  final Widget avatar;
  final VoidCallback onOpenAccount;
  final VoidCallback onOpenServices;
  final VoidCallback onOpenMessages;
  final ValueChanged<String> onAction;
  final Future<void> Function()? onRefresh;

  @override
  ConsumerState<JournalHome> createState() => _JournalHomeState();
}

class _JournalHomeState extends ConsumerState<JournalHome> {
  late Future<_JournalDay> _day;

  @override
  void initState() {
    super.initState();
    _day = _load();
  }

  Future<_JournalDay> _load() async {
    final repository = ref.read(campusServiceRepositoryProvider);
    if (repository == null) return const _JournalDay();
    List<CampusSchedule> schedules = const [];
    List<CampusBooking> bookings = const [];
    var failed = false;
    try {
      schedules = await repository.schedules();
    } on Object {
      failed = true;
    }
    try {
      bookings = await repository.myBookings();
    } on Object {
      failed = true;
    }
    return _JournalDay(
      schedules: schedules,
      bookings: bookings,
      failed: failed,
    );
  }

  Future<void> _refresh() async {
    if (widget.onRefresh != null) await widget.onRefresh!();
    if (!mounted) return;
    setState(() {
      _day = _load();
    });
    await _day;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final today = DateUtils.dateOnly(DateTime.now());
    final localizations = MaterialLocalizations.of(context);
    final firstName = widget.name.trim().isEmpty ? 'there' : widget.name;
    return ColoredBox(
      color: Colors.transparent,
      child: SafeArea(
        bottom: false,
        child: CampusEdgeRefresh(
          onRefresh: _refresh,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 112),
                sliver: SliverToBoxAdapter(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 760),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              widget.logo,
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'UniServe',
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              IconButton(
                                tooltip: 'Open account',
                                onPressed: widget.onOpenAccount,
                                icon: widget.avatar,
                              ),
                              IconButton(
                                tooltip: 'Open messages',
                                onPressed: widget.onOpenMessages,
                                icon: Badge(
                                  isLabelVisible: widget.messageCount > 0,
                                  label: Text('${widget.messageCount}'),
                                  child: const Icon(
                                    Icons.notifications_none_rounded,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 18),
                          Text(
                            'Your ${_weekday(today)}',
                            style: theme.textTheme.headlineMedium?.copyWith(
                              fontFamily: 'serif',
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Good morning, $firstName · ${localizations.formatMediumDate(today)}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 20),
                          FutureBuilder<_JournalDay>(
                            future: _day,
                            builder: (context, snapshot) {
                              final data = snapshot.data;
                              final classes =
                                  data?.schedules
                                      .where(
                                        (item) => item.weekday == today.weekday,
                                      )
                                      .toList() ??
                                  <CampusSchedule>[];
                              classes.sort(
                                (a, b) => a.startsAt.compareTo(b.startsAt),
                              );
                              final bookings =
                                  data?.bookings
                                      .where(
                                        (item) =>
                                            DateUtils.isSameDay(
                                              item.startsAt,
                                              today,
                                            ) &&
                                            item.status != 'cancelled' &&
                                            item.status != 'rejected',
                                      )
                                      .toList() ??
                                  <CampusBooking>[];
                              bookings.sort(
                                (a, b) => a.startsAt.compareTo(b.startsAt),
                              );
                              final nextClass = classes
                                  .cast<CampusSchedule?>()
                                  .firstWhere(
                                    (item) =>
                                        item != null &&
                                        _timeMinutes(item.startsAt) >=
                                            DateTime.now().hour * 60 +
                                                DateTime.now().minute,
                                    orElse: () => null,
                                  );
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  _hero(
                                    context,
                                    today,
                                    nextClass,
                                    data?.failed ?? false,
                                    snapshot.connectionState !=
                                        ConnectionState.done,
                                  ),
                                  const SizedBox(height: 22),
                                  _JournalSection(
                                    title: 'Today at a glance',
                                    action: 'All activity',
                                    onTap: () => widget.onAction('schedule'),
                                  ),
                                  const SizedBox(height: 9),
                                  if (snapshot.connectionState !=
                                      ConnectionState.done)
                                    const Padding(
                                      padding: EdgeInsets.symmetric(
                                        vertical: 20,
                                      ),
                                      child: Center(
                                        child:
                                            CircularProgressIndicator.adaptive(),
                                      ),
                                    )
                                  else if (classes.isEmpty && bookings.isEmpty)
                                    _emptyDay(context, data?.failed ?? false)
                                  else ...[
                                    for (final item in classes.take(3))
                                      _JournalTimelineRow(
                                        title: item.title,
                                        subtitle: item.locationLabel,
                                        time: item.timeLabel.split('–').first,
                                        color: colors.primary,
                                        onTap: () =>
                                            widget.onAction('schedule'),
                                      ),
                                    for (final item in bookings.take(2))
                                      _JournalTimelineRow(
                                        title: 'Room booking',
                                        subtitle:
                                            '${item.block} · ${item.roomName}',
                                        time: localizations.formatTimeOfDay(
                                          TimeOfDay.fromDateTime(item.startsAt),
                                          alwaysUse24HourFormat: true,
                                        ),
                                        color: colors.tertiary,
                                        onTap: () => widget.onAction('booking'),
                                      ),
                                  ],
                                ],
                              );
                            },
                          ),
                          const SizedBox(height: 22),
                          _JournalSection(
                            title: 'Quick access',
                            action: 'See all',
                            onTap: widget.onOpenServices,
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: widget.isStudent
                                ? [
                                    _quick(
                                      context,
                                      'Book',
                                      Icons.meeting_room_outlined,
                                      'booking',
                                    ),
                                    _quick(
                                      context,
                                      'Check in',
                                      Icons.qr_code_scanner_rounded,
                                      'attendance',
                                    ),
                                    _quick(
                                      context,
                                      'Report',
                                      Icons.handyman_outlined,
                                      'maintenance',
                                    ),
                                    _quick(
                                      context,
                                      'Messages',
                                      Icons.chat_bubble_outline_rounded,
                                      'messages',
                                    ),
                                  ]
                                : [
                                    _quick(
                                      context,
                                      'Requests',
                                      Icons.handyman_outlined,
                                      'maintenance',
                                    ),
                                    _quick(
                                      context,
                                      'Schedule',
                                      Icons.calendar_month_outlined,
                                      'schedule',
                                    ),
                                    _quick(
                                      context,
                                      'Announce',
                                      Icons.campaign_outlined,
                                      'announcements',
                                    ),
                                    _quick(
                                      context,
                                      'Messages',
                                      Icons.chat_bubble_outline_rounded,
                                      'messages',
                                    ),
                                  ],
                          ),
                          if (widget.announcementCount > 0) ...[
                            const SizedBox(height: 18),
                            _JournalTimelineRow(
                              title:
                                  '${widget.announcementCount} new announcement${widget.announcementCount == 1 ? '' : 's'}',
                              subtitle: 'Campus updates',
                              time: 'Open',
                              color: colors.secondary,
                              onTap: () => widget.onAction('announcements'),
                            ),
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
    );
  }

  Widget _hero(
    BuildContext context,
    DateTime today,
    CampusSchedule? next,
    bool failed,
    bool loading,
  ) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: Color.lerp(colors.surfaceContainer, colors.primary, .045),
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => widget.onAction('schedule'),
        child: Container(
          width: double.infinity,
          constraints: const BoxConstraints(minHeight: 168),
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            border: Border.all(color: colors.outlineVariant),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Stack(
            children: [
              Positioned(
                right: 2,
                bottom: -23,
                child: Text(
                  '${today.day}',
                  style: TextStyle(
                    fontFamily: 'serif',
                    fontSize: 112,
                    height: 1,
                    color: colors.primary.withValues(alpha: .15),
                  ),
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    next == null
                        ? 'YOUR CAMPUS DAY'
                        : 'UP NEXT · ${next.timeLabel.split('–').first}',
                    style: TextStyle(
                      color: colors.primary,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.1,
                    ),
                  ),
                  const SizedBox(height: 15),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 245),
                    child: Text(
                      loading
                          ? 'Loading your day…'
                          : next?.title ??
                                (failed
                                    ? 'Your schedule is unavailable'
                                    : 'No classes ahead'),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.headlineSmall
                          ?.copyWith(
                            fontFamily: 'serif',
                            fontWeight: FontWeight.w600,
                            height: 1.05,
                          ),
                    ),
                  ),
                  const SizedBox(height: 7),
                  Text(
                    next?.locationLabel ?? 'See your campus schedule',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: colors.onSurfaceVariant),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'View schedule  →',
                    style: TextStyle(
                      color: colors.primary,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _emptyDay(BuildContext context, bool failed) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 18),
    child: Text(
      failed
          ? 'Some campus information could not be loaded. Pull down to retry.'
          : 'Nothing scheduled today. Enjoy your day.',
      style: Theme.of(context).textTheme.bodyMedium,
    ),
  );

  Widget _quick(
    BuildContext context,
    String title,
    IconData icon,
    String kind,
  ) {
    final colors = Theme.of(context).colorScheme;
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.only(right: 6),
        child: Material(
          color: colors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(13),
            side: BorderSide(color: colors.outlineVariant),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(13),
            onTap: () => kind == 'messages'
                ? widget.onOpenMessages()
                : widget.onAction(kind),
            child: SizedBox(
              height: 82,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, color: colors.primary, size: 23),
                  const SizedBox(height: 8),
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelSmall,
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

class JournalServices extends StatefulWidget {
  const JournalServices({super.key, required this.items, this.onRefresh});
  final List<JournalServiceItem> items;
  final Future<void> Function()? onRefresh;

  @override
  State<JournalServices> createState() => _JournalServicesState();
}

class _JournalServicesState extends State<JournalServices> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final visible = widget.items
        .where(
          (item) => '${item.title} ${item.description}'.toLowerCase().contains(
            _query.toLowerCase(),
          ),
        )
        .toList();
    return ColoredBox(
      color: Colors.transparent,
      child: SafeArea(
        bottom: false,
        child: CampusEdgeRefresh(
          onRefresh: widget.onRefresh,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(18, 20, 18, 112),
                sliver: SliverToBoxAdapter(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 760),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Services',
                            style: theme.textTheme.headlineMedium?.copyWith(
                              fontFamily: 'serif',
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            'The campus tools you use every day.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 22),
                          TextField(
                            onChanged: (value) =>
                                setState(() => _query = value),
                            decoration: const InputDecoration(
                              prefixIcon: Icon(Icons.search_rounded),
                              hintText: 'Search services',
                            ),
                          ),
                          const SizedBox(height: 14),
                          LayoutBuilder(
                            builder: (context, constraints) {
                              final columns = constraints.maxWidth >= 600
                                  ? 3
                                  : 2;
                              final gap = 10.0;
                              final width =
                                  (constraints.maxWidth - gap * (columns - 1)) /
                                  columns;
                              return Wrap(
                                spacing: gap,
                                runSpacing: gap,
                                children: [
                                  for (final item in visible)
                                    SizedBox(
                                      width: width,
                                      child: _JournalServiceCard(item: item),
                                    ),
                                ],
                              );
                            },
                          ),
                          if (visible.isEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 28),
                              child: Text(
                                'No matching service.',
                                style: theme.textTheme.bodyMedium,
                              ),
                            ),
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
    );
  }
}

class _JournalServiceCard extends StatelessWidget {
  const _JournalServiceCard({required this.item});
  final JournalServiceItem item;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final accent = switch (item.kind) {
      'attendance' || 'messages' => colors.secondary,
      'schedule' || 'announcements' => colors.tertiary,
      _ => colors.primary,
    };
    return Material(
      color: colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(13),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(13),
        onTap: item.onTap,
        child: SizedBox(
          height: 130,
          child: Padding(
            padding: const EdgeInsets.all(13),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: .13),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Badge(
                    isLabelVisible: item.unreadCount > 0,
                    label: Text('${item.unreadCount}'),
                    child: Icon(item.icon, color: accent, size: 20),
                  ),
                ),
                const Spacer(),
                Text(
                  item.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 3),
                Text(
                  item.description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: colors.onSurfaceVariant, fontSize: 11),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _JournalSection extends StatelessWidget {
  const _JournalSection({
    required this.title,
    required this.action,
    required this.onTap,
  });
  final String title;
  final String action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Text(
          title,
          style: Theme.of(context).textTheme.titleMedium
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
      ),
      TextButton(onPressed: onTap, child: Text('$action  →')),
    ],
  );
}

class _JournalTimelineRow extends StatelessWidget {
  const _JournalTimelineRow({
    required this.title,
    required this.subtitle,
    required this.time,
    required this.color,
    required this.onTap,
  });
  final String title;
  final String subtitle;
  final String time;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.transparent,
    child: InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 9),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
          ),
        ),
        child: Row(
          children: [
            Container(width: 3, height: 33, color: color),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodyMedium
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              time,
              style: Theme.of(context).textTheme.labelSmall
                  ?.copyWith(color: color),
            ),
          ],
        ),
      ),
    ),
  );
}

class _JournalDay {
  const _JournalDay({
    this.schedules = const [],
    this.bookings = const [],
    this.failed = false,
  });
  final List<CampusSchedule> schedules;
  final List<CampusBooking> bookings;
  final bool failed;
}

int _timeMinutes(String value) {
  final parts = value.split(':');
  if (parts.length < 2) return 0;
  return (int.tryParse(parts[0]) ?? 0) * 60 + (int.tryParse(parts[1]) ?? 0);
}

String _weekday(DateTime date) => const [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
][date.weekday - 1];
