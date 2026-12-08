import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/theme/uni_icons.dart';

import '../../../core/theme/uni_tokens.dart';
import '../../../core/widgets/ink_paper.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/edge_refresh.dart';
import '../data/campus_service_repository.dart';

import 'journal_layout.dart';

class AtelierHome extends ConsumerStatefulWidget {
  const AtelierHome({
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
    this.active = true,
    this.clock,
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
  final bool active;
  final DateTime Function()? clock;

  @override
  ConsumerState<AtelierHome> createState() => _AtelierHomeState();
}

class _AtelierHomeState extends ConsumerState<AtelierHome>
    with WidgetsBindingObserver {
  late Future<_DayData> _day;
  _DayData? _lastData;
  Future<void>? _refreshTask;
  int _loadGeneration = 0;
  Timer? _minuteTimer;
  bool _resumed = true;

  DateTime _now() => widget.clock?.call() ?? DateTime.now();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _day = _load();
    _syncClock();
  }

  void _syncClock() {
    _minuteTimer?.cancel();
    if (!widget.active || !_resumed) return;
    final now = _now();
    _minuteTimer = Timer(
      Duration(milliseconds: 60000 - now.second * 1000 - now.millisecond),
      () {
        if (!mounted) return;
        setState(() {}); // Recompute time labels; keep the same data future.
        _syncClock();
      },
    );
  }

  @override
  void didUpdateWidget(covariant AtelierHome oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active != widget.active || oldWidget.clock != widget.clock) {
      _syncClock();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _resumed = state == AppLifecycleState.resumed;
    _syncClock();
    if (_resumed && mounted) setState(() {});
  }

  @override
  void dispose() {
    _minuteTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<_DayData> _load() async {
    final generation = ++_loadGeneration;
    final repository = ref.read(campusServiceRepositoryProvider);
    if (repository == null) return _DayData();
    List<CampusSchedule> schedules = [];
    List<CampusBooking> bookings = [];
    var schedulesFailed = false;
    var bookingsFailed = false;
    // These are independent reads. A stalled schedule must not block bookings.
    await Future.wait([
      () async {
        try {
          schedules = await repository.schedules().timeout(
            Duration(seconds: 12),
          );
        } catch (error) {
          debugPrint('Atelier schedule load failed: ${error.runtimeType}');
          schedulesFailed = true;
        }
      }(),
      () async {
        try {
          bookings = await repository.myBookings().timeout(
            Duration(seconds: 12),
          );
        } catch (error) {
          debugPrint('Atelier booking load failed: ${error.runtimeType}');
          bookingsFailed = true;
        }
      }(),
    ]);
    final data = _DayData(
      schedules: schedulesFailed ? _lastData?.schedules ?? [] : schedules,
      bookings: bookingsFailed ? _lastData?.bookings ?? [] : bookings,
      schedulesFailed: schedulesFailed,
      bookingsFailed: bookingsFailed,
      schedulesAvailable:
          !schedulesFailed || (_lastData?.schedulesAvailable ?? false),
      bookingsAvailable:
          !bookingsFailed || (_lastData?.bookingsAvailable ?? false),
    );
    if (mounted && generation == _loadGeneration) _lastData = data;
    return data;
  }

  Future<void> _refresh() => _refreshTask ??= _reload().whenComplete(() {
    _refreshTask = null;
  });

  Future<void> _reload() async {
    final day = _load();
    setState(() {
      _day = day;
    });
    // Refresh day data even if the separate notification refresh fails.
    await Future.wait<void>([
      if (widget.onRefresh != null) widget.onRefresh!(),
      day.then((data) {
        if (data.schedulesFailed || data.bookingsFailed) {
          throw CampusServiceFailure(
            'Some home information could not be refreshed.',
          );
        }
      }),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(bookingRevisionProvider, (_, _) {
      if (mounted) {
        final day = _load();
        setState(() {
          _day = day;
        });
      }
    });
    final today = _now();
    final date = MaterialLocalizations.of(context).formatMediumDate(today);
    return SafeArea(
      bottom: false,
      child: CampusEdgeRefresh(
        onRefresh: _refresh,
        child: ListView(
          key: Key('atelier_home_scroll'),
          physics: AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(
            20,
            12,
            20,
            MediaQuery.paddingOf(context).bottom + 24,
          ),
          children: [
            Row(
              children: [
                widget.logo,
                SizedBox(width: 10),
                Expanded(
                  child: Text('UniServe', style: context.uniTokens.heading(22)),
                ),
                IconButton(
                  tooltip:
                      widget.messageCount == 0 && widget.announcementCount > 0
                      ? 'Open announcements'
                      : 'Open messages',
                  onPressed:
                      widget.messageCount == 0 && widget.announcementCount > 0
                      ? () => widget.onAction('announcements')
                      : widget.onOpenMessages,
                  icon: Badge(
                    isLabelVisible:
                        widget.messageCount + widget.announcementCount > 0,
                    label: Text(
                      '${widget.messageCount + widget.announcementCount}',
                    ),
                    child: Icon(Icons.notifications_none_rounded),
                  ),
                ),
                IconButton(
                  tooltip: 'Open account',
                  onPressed: widget.onOpenAccount,
                  icon: widget.avatar,
                ),
              ],
            ),
            SizedBox(height: 30),
            Text(date.toUpperCase(), style: context.uniTokens.caption),
            SizedBox(height: 8),
            Semantics(
              label: 'Hi, ${_shortName(widget.name)}',
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(text: 'Hi,\n'),
                    TextSpan(
                      text: _shortName(widget.name),
                      style: TextStyle(fontStyle: FontStyle.italic),
                    ),
                  ],
                ),
                key: Key('atelier_greeting'),
                style: context.uniTokens.heading(UniTokens.greetingSize),
              ),
            ),
            SizedBox(height: UniTokens.sectionGap),
            FutureBuilder<_DayData>(
              future: _day,
              builder: (context, snapshot) {
                final data = snapshot.data ?? _lastData;
                final classes =
                    data?.schedules
                        .where((item) => item.weekday == today.weekday)
                        .toList() ??
                    <CampusSchedule>[];
                classes.sort((a, b) => a.startsAt.compareTo(b.startsAt));
                final upcoming = classes
                    .where(
                      (item) =>
                          _minutes(item.endsAt) >
                          today.hour * 60 + today.minute,
                    )
                    .toList();
                final bookings =
                    data?.bookings
                        .where(
                          (item) =>
                              DateUtils.isSameDay(item.startsAt, today) &&
                              item.status != 'cancelled' &&
                              item.status != 'rejected',
                        )
                        .toList() ??
                    <CampusBooking>[];
                bookings.sort((a, b) => a.startsAt.compareTo(b.startsAt));
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _dayCard(data, classes, upcoming, bookings, today),
                    SizedBox(height: 24),
                    _quickActions(),
                    SizedBox(height: 24),
                    _activity(
                      icon: Icons.forum_outlined,
                      title: widget.messageCount > 0
                          ? '${widget.messageCount} unread ${widget.messageCount == 1 ? 'message' : 'messages'}'
                          : 'Messages are up to date',
                      detail: widget.messageCount > 0
                          ? 'Open your conversations'
                          : 'Open messages',
                      onTap: widget.onOpenMessages,
                    ),
                    if (widget.announcementCount > 0) ...[
                      SizedBox(height: 12),
                      _activity(
                        icon: Icons.campaign_outlined,
                        title:
                            '${widget.announcementCount} new ${widget.announcementCount == 1 ? 'announcement' : 'announcements'}',
                        detail: 'Campus updates',
                        onTap: () => widget.onAction('announcements'),
                      ),
                    ],
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  // Format the visible label; never rewrite the saved profile.
  String _shortName(String value) {
    var name = value.trim().split(RegExp(r'\s+')).first.split('@').first;
    name = name.replaceAll(RegExp(r'[._-]+'), ' ').trim();
    name = name.replaceAllMapped(
      RegExp(r'([a-z])([A-Z])'),
      (m) => '${m[1]} ${m[2]}',
    );
    if (name.isEmpty) return 'there';
    return '${name.characters.first.toUpperCase()}${name.substring(name.characters.first.length)}';
  }

  Widget _dayCard(
    _DayData? data,
    List<CampusSchedule> classes,
    List<CampusSchedule> upcoming,
    List<CampusBooking> bookings,
    DateTime now,
  ) {
    final nextClass = upcoming.firstOrNull;
    final nextBooking = bookings
        .where((item) => item.endsAt.isAfter(now))
        .firstOrNull;
    final classStart = nextClass == null
        ? null
        : DateUtils.dateOnly(now)
              .add(Duration(minutes: _minutes(nextClass.startsAt)));
    // Ongoing activities first, then the earliest future start.
    final showBooking =
        nextBooking != null &&
        (classStart == null ||
            nextBooking.startsAt.isBefore(classStart) &&
                (classStart.isAfter(now) ||
                    !nextBooking.startsAt.isAfter(now)));
    final hasMoment = nextClass != null || nextBooking != null;
    final start = showBooking ? nextBooking.startsAt : classStart;
    final minutes = start == null
        ? null
        : (start.difference(now).inMilliseconds / 60000).ceil();
    final phase = start == null
        ? ''
        : !start.isAfter(now)
        ? 'In progress'
        : start.difference(now).inSeconds < 60
        ? 'Starts in less than a minute'
        : 'Starts in $minutes min';
    final title = data == null
        ? 'Preparing your day'
        : hasMoment
        ? showBooking
              ? 'Room ${nextBooking.roomCode}'
              : nextClass!.title
        : !data.schedulesAvailable
        ? 'Schedule unavailable'
        : classes.isNotEmpty
        ? 'Classes finished for today'
        : 'No classes today';
    final compactDetail = data == null
        ? 'Loading your schedule and bookings.'
        : !data.schedulesAvailable
        ? 'Pull down to retry.'
        : !data.bookingsAvailable
        ? 'Bookings unavailable. Pull down to retry.'
        : classes.isNotEmpty
        ? 'Your schedule is clear for the rest of today.'
        : 'Check campus updates.';
    final failed =
        data?.schedulesFailed == true || data?.bookingsFailed == true;
    final meaningfulStats = classes.isNotEmpty || bookings.isNotEmpty;
    final timeLabel = showBooking
        ? '${_time(nextBooking.startsAt)}–${_time(nextBooking.endsAt)}'
        : nextClass?.timeLabel ?? '';
    final location = showBooking
        ? '${nextBooking.block} · ${nextBooking.roomCode} · ${nextBooking.roomName}'
        : nextClass?.locationLabel ?? '';
    return UniEntrance(
      order: 0,
      child: UniCard(
        key: Key('atelier_day_hero'),
        warmLight: true,
        onTap: hasMoment
            ? null
            : () => widget.onAction(
                data?.schedulesAvailable == false
                    ? 'schedule'
                    : 'announcements',
              ),
        radius: UniTokens.heroRadius,
        enso: true,
        padding: EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('TODAY', style: context.uniTokens.caption),
            SizedBox(height: 18),
            if (hasMoment) ...[
              Wrap(
                spacing: 12,
                runSpacing: 4,
                children: [
                  Text(
                    timeLabel,
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                  ),
                  Text(
                    phase,
                    key: Key('atelier_day_countdown'),
                    style: TextStyle(
                      color: context.uniTokens.muted,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
              SizedBox(height: 10),
            ],
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: context.uniTokens.heading(28)),
                      SizedBox(height: 8),
                      Text(
                        hasMoment ? location : compactDetail,
                        style: TextStyle(
                          color: context.uniTokens.muted,
                          fontSize: 14,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
                if (!hasMoment) ...[
                  SizedBox(width: 12),
                  IconButton.outlined(
                    tooltip: data?.schedulesAvailable == false
                        ? 'View schedule'
                        : 'Campus updates',
                    onPressed: () => widget.onAction(
                      data?.schedulesAvailable == false
                          ? 'schedule'
                          : 'announcements',
                    ),
                    icon: Icon(LucideIcons.arrowRight, size: 22),
                  ),
                ],
              ],
            ),
            if (hasMoment) ...[
              SizedBox(height: 18),
              Align(
                alignment: Alignment.centerLeft,
                child: UniPrimaryButton(
                  key: Key('atelier_day_cta'),
                  label: showBooking ? 'View booking' : 'View schedule',
                  icon: LucideIcons.arrowRight,
                  onPressed: () =>
                      widget.onAction(showBooking ? 'booking' : 'schedule'),
                ),
              ),
            ],
            if (meaningfulStats) ...[
              SizedBox(height: 12),
              Wrap(
                spacing: 16,
                children: [
                  if (classes.isNotEmpty)
                    _dayLink(
                      '${classes.length} ${classes.length == 1 ? 'class' : 'classes'} today',
                      'schedule',
                    ),
                  if (bookings.isNotEmpty)
                    _dayLink(
                      '${bookings.length} ${bookings.length == 1 ? 'booking' : 'bookings'} today',
                      'booking',
                    ),
                ],
              ),
            ],
            if (failed && hasMoment) ...[
              SizedBox(height: 8),
              Text(
                'Some information could not update. Pull down to retry.',
                style: TextStyle(
                  color: context.uniTokens.muted,
                  fontSize: 13,
                  height: 1.35,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  String _time(DateTime value) =>
      MaterialLocalizations.of(context)
          .formatTimeOfDay(TimeOfDay.fromDateTime(value));

  Widget _dayLink(String label, String action) => TextButton(
    onPressed: () => widget.onAction(action),
    style: TextButton.styleFrom(
      foregroundColor: context.uniTokens.text,
      minimumSize: Size(48, 44),
      padding: EdgeInsets.zero,
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: TextStyle(fontSize: 13)),
        SizedBox(width: 4),
        Icon(Icons.chevron_right_rounded, size: 16),
      ],
    ),
  );

  Widget _quickActions() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        children: [
          Expanded(
            child: Text('QUICK ACTIONS', style: context.uniTokens.caption),
          ),
          TextButton(
            onPressed: widget.onOpenServices,
            child: Text(
              'See all',
              style: TextStyle(
                color: context.uniTokens.muted,
                decoration: TextDecoration.underline,
                fontSize: 14,
              ),
            ),
          ),
        ],
      ),
      SizedBox(height: 10),
      LayoutBuilder(
        builder: (context, constraints) {
          final scale = MediaQuery.textScalerOf(context).scale(15) / 15;
          final height = 210 + (scale - 1).clamp(0, 2) * 100;
          final book = UniEntrance(
            order: 1,
            child: UniCard(
              paper: true,
              enso: true,
              glow: true,
              radius: UniTokens.heroRadius,
              onTap: () => widget.onAction('booking'),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: height - 40),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CircleAvatar(
                      radius: 20,
                      backgroundColor: context.uniTokens.onPrimary,
                      child: Icon(
                        LucideIcons.doorOpen,
                        color: context.uniTokens.text,
                        size: 22,
                      ),
                    ),
                    SizedBox(height: 28),
                    Text(
                      widget.isStudent ? 'Book a\nspace' : 'Bookings',
                      style: context.uniTokens.heading(
                        28,
                        color: context.uniTokens.onPrimary,
                      ),
                    ),
                    SizedBox(height: 6),
                    Text(
                      'Find a room that fits',
                      style: TextStyle(
                        fontSize: 13,
                        color: context.uniTokens.onPrimaryMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
          final check = _bentoAction(
            LucideIcons.scanLine,
            widget.isStudent ? 'Check in' : 'Attendance',
            'attendance',
            (height - 10) / 2,
            2,
          );
          final report = _bentoAction(
            LucideIcons.alertTriangle,
            widget.isStudent ? 'Report' : 'Maintenance',
            'maintenance',
            (height - 10) / 2,
            3,
          );
          if (constraints.maxWidth < 330 && scale > 1.3) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                book,
                SizedBox(height: 10),
                check,
                SizedBox(height: 10),
                report,
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: book),
              SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [check, SizedBox(height: 10), report],
                ),
              ),
            ],
          );
        },
      ),
    ],
  );
  Widget _bentoAction(
    IconData icon,
    String label,
    String action,
    double height,
    int order,
  ) => UniEntrance(
    order: order,
    child: UniCard(
      onTap: () => widget.onAction(action),
      padding: EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: height - 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 23, color: context.uniTokens.text),
            SizedBox(height: 28),
            Text(
              label,
              style: TextStyle(
                fontSize: 15,
                height: 1.25,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _activity({
    required IconData icon,
    required String title,
    required String detail,
    required VoidCallback onTap,
  }) => _AtelierSurface(
    onTap: onTap,
    child: Row(
      children: [
        Icon(icon, color: context.uniTokens.text, size: 24),
        SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 16,
                  height: 1.3,
                  fontWeight: FontWeight.w600,
                ),
              ),
              SizedBox(height: 4),
              Text(
                detail,
                style: TextStyle(
                  color: context.uniTokens.muted,
                  fontSize: 13,
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
        SizedBox(width: 8),
        Icon(
          Icons.chevron_right_rounded,
          size: 20,
          color: context.uniTokens.text,
        ),
      ],
    ),
  );
}

class AtelierServices extends StatefulWidget {
  const AtelierServices({super.key, required this.items, this.onRefresh});
  final List<JournalServiceItem> items;
  final Future<void> Function()? onRefresh;
  @override
  State<AtelierServices> createState() => _AtelierServicesState();
}

class _AtelierServicesState extends State<AtelierServices> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final visible = widget.items
        .where(
          (item) => '${item.title} ${item.description}'.toLowerCase().contains(
            _query.toLowerCase(),
          ),
        )
        .toList();
    final featured =
        _query.isEmpty && visible.isNotEmpty && visible.first.kind == 'booking';
    final directory = featured ? visible.skip(1).toList() : visible;
    return ColoredBox(
      color: Colors.transparent,
      child: SafeArea(
        bottom: false,
        child: CampusEdgeRefresh(
          onRefresh: widget.onRefresh,
          child: ListView(
            physics: AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(20, 28, 20, 120),
            children: [
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(text: 'Campus '),
                    TextSpan(
                      text: 'services',
                      style: TextStyle(fontStyle: FontStyle.italic),
                    ),
                  ],
                ),
                style: context.uniTokens.heading(40),
              ),
              SizedBox(height: 6),
              Text(
                'Spaces, schedules and campus support',
                style: TextStyle(color: context.uniTokens.muted, fontSize: 14),
              ),
              SizedBox(height: 24),
              TextField(
                controller: _searchController,
                onChanged: (value) => setState(() => _query = value),
                decoration: InputDecoration(
                  prefixIcon: Icon(LucideIcons.search),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(28),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(28),
                    borderSide: BorderSide(color: context.uniTokens.hairline),
                  ),
                  hintText: 'Search services',
                  suffixIcon: _query.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Clear search',
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _query = '');
                          },
                          icon: Icon(Icons.close_rounded),
                        ),
                ),
              ),
              SizedBox(height: 26),
              if (featured) ...[
                _featuredService(visible.first),
                SizedBox(height: 24),
              ],
              Text(
                _query.isEmpty
                    ? 'MORE SERVICES · ${directory.length}'
                    : '${visible.length} matching services',
                style: TextStyle(
                  color: context.uniTokens.muted,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              SizedBox(height: 12),
              if (directory.isNotEmpty)
                UniCard(
                  padding: EdgeInsets.zero,
                  tilt: false,
                  child: Column(
                    children: [
                      for (
                        var index = 0;
                        index < directory.length;
                        index++
                      ) ...[
                        if (index > 0)
                          Divider(height: 1, indent: 70, endIndent: 18),
                        _serviceRow(directory[index]),
                      ],
                    ],
                  ),
                ),
              if (visible.isEmpty)
                Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Text(
                    'No matching service',
                    style: TextStyle(color: context.uniTokens.muted),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _featuredService(JournalServiceItem item) => UniEntrance(
    order: 0,
    child: UniCard(
      paper: true,
      enso: true,
      glow: true,
      radius: UniTokens.heroRadius,
      onTap: item.onTap,
      padding: EdgeInsets.all(22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 22,
            backgroundColor: context.uniTokens.onPrimary,
            child: Icon(
              LucideIcons.doorOpen,
              color: context.uniTokens.text,
              size: 24,
            ),
          ),
          SizedBox(height: 30),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      style: context.uniTokens.heading(
                        32,
                        color: context.uniTokens.onPrimary,
                      ),
                    ),
                    SizedBox(height: 6),
                    Text(
                      item.description,
                      style: TextStyle(
                        color: context.uniTokens.onPrimaryMuted,
                        fontSize: 15,
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(width: 12),
              Icon(
                LucideIcons.arrowRight,
                color: context.uniTokens.onPrimary,
                size: 26,
              ),
            ],
          ),
        ],
      ),
    ),
  );

  Widget _serviceRow(JournalServiceItem item) => InkWell(
    onTap: item.onTap,
    child: Padding(
      padding: EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: context.uniTokens.text.withValues(alpha: .10),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(
              _serviceIcon(item.kind),
              color: context.uniTokens.text,
              size: 22,
            ),
          ),
          SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                ),
                SizedBox(height: 3),
                Text(
                  item.description,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: context.uniTokens.muted,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
          if (item.unreadCount > 0)
            Padding(
              padding: EdgeInsets.only(right: 8),
              child: CircleAvatar(
                radius: 11,
                backgroundColor: context.uniTokens.accentText,
                child: Text(
                  '${item.unreadCount}',
                  style: TextStyle(
                    color: context.uniTokens.onPrimary,
                    fontSize: 11,
                  ),
                ),
              ),
            ),
          Icon(
            Icons.arrow_forward_ios_rounded,
            size: 14,
            color: context.uniTokens.muted,
          ),
        ],
      ),
    ),
  );
}

class _AtelierSurface extends StatelessWidget {
  const _AtelierSurface({required this.child, required this.onTap});
  final Widget child;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) =>
      UniCard(onTap: onTap, padding: EdgeInsets.all(16), child: child);
}

class _DayData {
  const _DayData({
    this.schedules = const [],
    this.bookings = const [],
    this.schedulesFailed = false,
    this.bookingsFailed = false,
    this.schedulesAvailable = true,
    this.bookingsAvailable = true,
  });
  final List<CampusSchedule> schedules;
  final List<CampusBooking> bookings;
  final bool schedulesFailed;
  final bool bookingsFailed;
  final bool schedulesAvailable;
  final bool bookingsAvailable;
}

int _minutes(String value) {
  final parts = value.split(':');
  if (parts.length < 2) return 0;
  return (int.tryParse(parts[0]) ?? 0) * 60 + (int.tryParse(parts[1]) ?? 0);
}

IconData _serviceIcon(String kind) => switch (kind) {
  'booking' => LucideIcons.doorOpen,
  'attendance' => LucideIcons.scanLine,
  'maintenance' => LucideIcons.alertTriangle,
  'schedule' => LucideIcons.calendar,
  'announcements' => LucideIcons.megaphone,
  'messages' => LucideIcons.messageSquare,
  _ => LucideIcons.layoutGrid,
};
