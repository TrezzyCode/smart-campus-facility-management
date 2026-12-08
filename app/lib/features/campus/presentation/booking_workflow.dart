import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/adaptive_time_picker.dart';
import '../../../core/widgets/inline_date_calendar.dart';
import '../../../core/widgets/interactive_surface.dart';
import '../../../core/widgets/card_tilt_surface.dart';
import '../../../core/widgets/pearl_action_button.dart';
import '../data/campus_service_repository.dart';

class CampusBookingWorkflow extends ConsumerStatefulWidget {
  const CampusBookingWorkflow({super.key});

  @override
  ConsumerState<CampusBookingWorkflow> createState() =>
      _CampusBookingWorkflowState();
}

class _CampusBookingWorkflowState extends ConsumerState<CampusBookingWorkflow> {
  static const _blocks = ['Block A', 'Block B', 'Block C'];
  late Future<List<CampusRoom>> _roomsFuture;

  @override
  void initState() {
    super.initState();
    _roomsFuture = _loadRooms();
  }

  CampusServiceRepository? get _repository =>
      ref.read(campusServiceRepositoryProvider);

  Future<List<CampusRoom>> _loadRooms() async {
    final repository = _repository;
    if (repository == null) {
      throw const CampusServiceFailure(
        'Supabase is not configured for this run.',
      );
    }
    return repository.rooms();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<CampusRoom>>(
      future: _roomsFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator.adaptive());
        }
        if (snapshot.hasError) {
          return _BookingError(
            message: _errorText(snapshot.error),
            onRetry: () => setState(() => _roomsFuture = _loadRooms()),
          );
        }
        final rooms = snapshot.data ?? const <CampusRoom>[];
        if (AppTheme.journalLayoutEnabled.value ||
            AppTheme.atelierLayoutEnabled.value) {
          return _journalRooms(rooms);
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _OpeningHoursBanner(roomCount: rooms.length),
            const SizedBox(height: 10),
            _MyBookingsTiltCard(onTap: _showMyBookings),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Campus blocks',
                    style: Theme.of(context).textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
                Text(
                  '${_blocks.length} BLOCKS',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    letterSpacing: 1.2,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            LayoutBuilder(
              builder: (context, constraints) {
                final columns = constraints.maxWidth >= 680 ? 3 : 1;
                final width =
                    (constraints.maxWidth - (columns - 1) * 12) / columns;
                return Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: _blocks.map((block) {
                    final blockRooms = rooms
                        .where((room) => room.block == block)
                        .toList();
                    return SizedBox(
                      width: width,
                      child: _BlockCard(
                        block: block,
                        rooms: blockRooms,
                        onStatus: () => _showRoomStatus(block, blockRooms),
                      ),
                    );
                  }).toList(),
                );
              },
            ),
          ],
        );
      },
    );
  }

  Widget _journalRooms(List<CampusRoom> rooms) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Semantics(
                selected: true,
                child: Container(
                  height: 44,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: colors.primaryContainer,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Text(
                    'Browse rooms',
                    style: TextStyle(
                      color: colors.onPrimaryContainer,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton(
                onPressed: _showMyBookings,
                child: const Text('My bookings'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          'Choose a room, then select the date and time.',
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: colors.onSurfaceVariant),
        ),
        const SizedBox(height: 15),
        for (final block in _blocks) ...[
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 9),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    block,
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                Text(
                  '${rooms.where((room) => room.block == block).length} rooms',
                  style: Theme.of(context).textTheme.labelMedium
                      ?.copyWith(color: colors.primary),
                ),
              ],
            ),
          ),
          if (rooms.every((room) => room.block != block))
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                'No rooms in this block.',
                style: TextStyle(color: colors.onSurfaceVariant),
              ),
            )
          else
            for (final room in rooms.where((room) => room.block == block))
              Padding(
                padding: const EdgeInsets.only(bottom: 9),
                child: CardTiltSurface(
                  radius: 13,
                  child: Material(
                    color: AppTheme.atelierLayoutEnabled.value
                        ? colors.surfaceContainer
                        : colors.surface,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(13),
                      side: BorderSide(color: colors.outlineVariant),
                    ),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(13),
                      onTap: () => _showRoomStatus(block, [room]),
                      child: Padding(
                        padding: const EdgeInsets.all(15),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${room.code} · ${room.name}',
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleSmall
                                        ?.copyWith(fontWeight: FontWeight.w700),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Capacity ${room.capacity} · Check availability',
                                    style: Theme.of(context).textTheme.bodySmall
                                        ?.copyWith(
                                          color: colors.onSurfaceVariant,
                                        ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Icon(
                              Icons.arrow_forward_rounded,
                              color: colors.primary,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          const SizedBox(height: 9),
        ],
      ],
    );
  }

  Future<void> _showRoomStatus(String block, List<CampusRoom> rooms) async {
    final repository = _repository;
    if (repository == null) return;
    final booked = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) =>
          _RoomStatusSheet(block: block, rooms: rooms, repository: repository),
    );
    if (booked == true && mounted) {
      _showMessage('Room booked. It is now listed under My bookings.');
    }
  }

  Future<void> _showMyBookings() async {
    final repository = _repository;
    if (repository == null) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _MyBookingsSheet(repository: repository),
    );
  }

  String _errorText(Object? error) => error is CampusServiceFailure
      ? error.message
      : 'Room information could not be loaded.';

  void _showMessage(String message) =>
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
}

class _OpeningHoursBanner extends StatelessWidget {
  const _OpeningHoursBanner({required this.roomCount});

  final int roomCount;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      decoration: BoxDecoration(
        color: colors.primaryContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Icon(Icons.access_time_rounded, color: colors.onPrimaryContainer),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Open daily · 8:00 AM–8:00 PM',
                  style: TextStyle(
                    color: colors.onPrimaryContainer,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '$roomCount rooms · Maximum 2 hours per booking',
                  style: TextStyle(
                    color: colors.onPrimaryContainer.withValues(alpha: 0.78),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _BlockCard extends StatelessWidget {
  const _BlockCard({
    required this.block,
    required this.rooms,
    required this.onStatus,
  });

  final String block;
  final List<CampusRoom> rooms;
  final VoidCallback onStatus;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final clean = AppTheme.isClean(context);
    return InteractiveSurface(
      spotlight: Theme.of(context).brightness == Brightness.dark,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: clean
                        ? AppTheme.cleanIconColor('booking')
                              .withValues(alpha: 0.10)
                        : colors.secondaryContainer,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    Icons.apartment_rounded,
                    color: clean
                        ? AppTheme.cleanIconColor('booking')
                        : colors.onSecondaryContainer,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        block,
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      Text(
                        '${rooms.length} rooms',
                        style: TextStyle(color: colors.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: PearlActionButton(
                onPressed: rooms.isEmpty ? null : onStatus,
                icon: Icons.arrow_forward_rounded,
                label: 'Browse rooms',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RoomStatusTile extends StatelessWidget {
  const _RoomStatusTile({
    required this.room,
    required this.booked,
    required this.selectedWindow,
    required this.dayWindows,
    required this.onBook,
  });

  final CampusRoom room;
  final bool booked;
  final String selectedWindow;
  final List<CampusRoomBookingWindow> dayWindows;
  final VoidCallback? onBook;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final color = booked ? colors.error : context.appTokens.positive;
    final bookedToday = dayWindows.isEmpty
        ? 'No bookings that day'
        : 'Booked today: ${dayWindows.map(_formatBookingWindow).join(', ')}';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            backgroundColor: color.withValues(alpha: 0.12),
            child: Icon(
              booked
                  ? Icons.event_busy_outlined
                  : Icons.event_available_outlined,
              color: color,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${room.code} · ${room.name}',
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
                const SizedBox(height: 2),
                Text(
                  'Capacity ${room.capacity} · $selectedWindow',
                  style: TextStyle(color: colors.onSurfaceVariant),
                ),
                const SizedBox(height: 3),
                Text(
                  bookedToday,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: colors.onSurfaceVariant),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                booked ? 'Booked' : 'Available',
                style: Theme.of(context).textTheme.labelMedium
                    ?.copyWith(color: color, fontWeight: FontWeight.w800),
              ),
              PearlActionButton(onPressed: onBook, label: 'Book'),
            ],
          ),
        ],
      ),
    );
  }
}

String _formatBookingWindow(CampusRoomBookingWindow window) =>
    '${formatTime12h(TimeOfDay.fromDateTime(window.startsAt))}–'
    '${formatTime12h(TimeOfDay.fromDateTime(window.endsAt))}';

class _RoomStatusSheet extends StatefulWidget {
  const _RoomStatusSheet({
    required this.block,
    required this.rooms,
    required this.repository,
  });
  final String block;
  final List<CampusRoom> rooms;
  final CampusServiceRepository repository;

  @override
  State<_RoomStatusSheet> createState() => _RoomStatusSheetState();
}

class _RoomStatusSheetState extends State<_RoomStatusSheet> {
  late DateTime _date;
  bool _calendarOpen = false;
  TimeOfDay _time = const TimeOfDay(hour: 9, minute: 0);
  int _duration = 1;
  bool _loading = true;
  String? _error;
  Set<String> _booked = const {};
  List<CampusRoomBookingWindow> _dayWindows = const [];

  @override
  void initState() {
    super.initState();
    _setInitialTime(DateTime.now());
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadCampusTime());
  }

  void _setInitialTime(DateTime now) {
    _date = DateTime(now.year, now.month, now.day);
    if (now.hour >= 8 && now.hour < 19) {
      _time = TimeOfDay(hour: now.hour + 1, minute: 0);
    } else if (now.hour >= 19) {
      final tomorrow = now.add(const Duration(days: 1));
      _date = DateTime(tomorrow.year, tomorrow.month, tomorrow.day);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
  }

  Future<void> _loadCampusTime() async {
    try {
      final now = await widget.repository.campusNow();
      if (!mounted) return;
      setState(() => _setInitialTime(now));
    } on CampusServiceFailure {
      // Migration 5 may not be installed yet; use device time as fallback.
    }
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.82,
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${widget.block} room status',
              style: Theme.of(context).textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            Text(
              'Choose when you plan to use the room.',
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            Expanded(
              child: ListView(
                children: [
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: Tooltip(
                          message: _calendarOpen
                              ? 'Hide calendar'
                              : 'Choose date',
                          child: OutlinedButton.icon(
                            onPressed: () =>
                                setState(() => _calendarOpen = !_calendarOpen),
                            icon: const Icon(Icons.calendar_today_outlined),
                            label: Text(_formatDate(_date)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _pickTime,
                          icon: const Icon(Icons.schedule_outlined),
                          label: Text(formatTime12h(_time)),
                        ),
                      ),
                    ],
                  ),
                  if (_calendarOpen) ...[
                    const SizedBox(height: 12),
                    InlineDateCalendar(
                      value: _date,
                      firstDate: DateUtils.dateOnly(DateTime.now()),
                      lastDate: DateUtils.dateOnly(DateTime.now())
                          .add(const Duration(days: 30)),
                      onChanged: (value) {
                        if (DateUtils.isSameDay(value, _date)) return;
                        setState(() => _date = value);
                        _refresh();
                      },
                    ),
                  ],
                  const SizedBox(height: 10),
                  SegmentedButton<int>(
                    segments: const [
                      ButtonSegment(value: 1, label: Text('1 hour')),
                      ButtonSegment(value: 2, label: Text('2 hours')),
                    ],
                    selected: {_duration},
                    onSelectionChanged: (value) {
                      setState(() => _duration = value.first);
                      _refresh();
                    },
                  ),
                  const SizedBox(height: 14),
                  if (_loading)
                    const SizedBox(
                      height: 180,
                      child: Center(
                        child: CircularProgressIndicator.adaptive(),
                      ),
                    )
                  else if (_error != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 24),
                      child: Center(
                        child: Text(_error!, textAlign: TextAlign.center),
                      ),
                    )
                  else
                    for (final room in widget.rooms)
                      _RoomStatusTile(
                        room: room,
                        booked: _booked.contains(room.id),
                        onBook: _booked.contains(room.id)
                            ? null
                            : () => _bookRoom(room),
                        selectedWindow:
                            '${formatTime12h(TimeOfDay.fromDateTime(_start))}–'
                            '${formatTime12h(TimeOfDay.fromDateTime(_start.add(Duration(hours: _duration))))}',
                        dayWindows: _dayWindows
                            .where((window) => window.roomId == room.id)
                            .toList(),
                      ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );

  DateTime get _start =>
      DateTime(_date.year, _date.month, _date.day, _time.hour, _time.minute);

  Future<void> _refresh() async {
    final start = _start;
    final end = start.add(Duration(hours: _duration));
    if (start.hour < 8 || end.hour > 20 || (end.hour == 20 && end.minute > 0)) {
      setState(() {
        _loading = false;
        _error = 'Choose a complete time window between 8:00 AM and 8:00 PM.';
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait<Object>([
        widget.repository.bookedRoomIds(startsAt: start, endsAt: end),
        widget.repository.roomBookingWindows(_date),
      ]);
      if (mounted) {
        setState(() {
          _booked = results[0] as Set<String>;
          _dayWindows = results[1] as List<CampusRoomBookingWindow>;
          _loading = false;
        });
      }
    } on CampusServiceFailure catch (error) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = error.message;
        });
      }
    }
  }

  Future<void> _pickTime() async {
    final latestStart = TimeOfDay(hour: 20 - _duration, minute: 0);
    final value = await showAdaptiveCampusTimePicker(
      context: context,
      initialTime: _time,
      helpText: 'Select booking start time',
      minTime: const TimeOfDay(hour: 8, minute: 0),
      maxTime: latestStart,
    );
    if (mounted && value != null) {
      setState(() => _time = value);
      await _refresh();
    }
  }

  Future<void> _bookRoom(CampusRoom room) async {
    final booked = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _BookingSheet(
        block: widget.block,
        rooms: widget.rooms,
        repository: widget.repository,
        initialRoom: room,
        initialDate: _date,
        initialTime: _time,
        initialDuration: _duration,
      ),
    );
    if (booked == true && mounted) Navigator.of(context).pop(true);
  }
}

class _BookingSheet extends StatefulWidget {
  const _BookingSheet({
    required this.block,
    required this.rooms,
    required this.repository,
    this.initialRoom,
    this.initialDate,
    this.initialTime,
    this.initialDuration,
  });

  final String block;
  final List<CampusRoom> rooms;
  final CampusServiceRepository repository;
  final CampusRoom? initialRoom;
  final DateTime? initialDate;
  final TimeOfDay? initialTime;
  final int? initialDuration;

  @override
  State<_BookingSheet> createState() => _BookingSheetState();
}

class _BookingSheetState extends State<_BookingSheet> {
  late CampusRoom _room = widget.initialRoom ?? widget.rooms.first;
  late DateTime _date;
  bool _calendarOpen = false;
  TimeOfDay _time = const TimeOfDay(hour: 9, minute: 0);
  int _durationHours = 1;
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _setInitialTime(DateTime.now());
    if (widget.initialDate != null) {
      _date = widget.initialDate!;
      _time = widget.initialTime ?? _time;
      _durationHours = widget.initialDuration ?? _durationHours;
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) => _loadCampusTime());
    }
  }

  void _setInitialTime(DateTime now) {
    _date = DateTime(now.year, now.month, now.day);
    if (now.hour >= 8 && now.hour < 19) {
      _time = TimeOfDay(hour: now.hour + 1, minute: 0);
    } else if (now.hour >= 19) {
      final tomorrow = now.add(const Duration(days: 1));
      _date = DateTime(tomorrow.year, tomorrow.month, tomorrow.day);
    }
  }

  Future<void> _loadCampusTime() async {
    try {
      final now = await widget.repository.campusNow();
      if (!mounted) return;
      setState(() => _setInitialTime(now));
    } on CampusServiceFailure {
      // Migration 5 may not be installed yet; database validation still wins.
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 4, 20, 20 + bottomInset),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Book ${widget.block}',
              style: Theme.of(context).textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            const Text('Opening hours 8:00 AM–8:00 PM · Maximum 2 hours'),
            const SizedBox(height: 18),
            DropdownButtonFormField<CampusRoom>(
              initialValue: _room,
              decoration: const InputDecoration(
                labelText: 'Room',
                prefixIcon: Icon(Icons.meeting_room_outlined),
              ),
              items: widget.rooms
                  .map(
                    (room) => DropdownMenuItem(
                      value: room,
                      child: Text('${room.code} · ${room.name}'),
                    ),
                  )
                  .toList(),
              onChanged: _submitting
                  ? null
                  : (room) => setState(() => _room = room ?? _room),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Tooltip(
                    message: _calendarOpen ? 'Hide calendar' : 'Choose date',
                    child: OutlinedButton.icon(
                      onPressed: _submitting
                          ? null
                          : () =>
                                setState(() => _calendarOpen = !_calendarOpen),
                      icon: const Icon(Icons.calendar_today_outlined),
                      label: Text(_formatDate(_date)),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _submitting ? null : _pickTime,
                    icon: const Icon(Icons.schedule_outlined),
                    label: Text(formatTime12h(_time)),
                  ),
                ),
              ],
            ),
            if (_calendarOpen) ...[
              const SizedBox(height: 12),
              InlineDateCalendar(
                value: _date,
                firstDate: DateUtils.dateOnly(DateTime.now()),
                lastDate: DateUtils.dateOnly(DateTime.now())
                    .add(const Duration(days: 30)),
                onChanged: (value) {
                  if (_submitting) return;
                  setState(() {
                    _date = value;
                    _error = null;
                  });
                },
              ),
            ],
            const SizedBox(height: 12),
            SegmentedButton<int>(
              segments: const [
                ButtonSegment(value: 1, label: Text('1 hour')),
                ButtonSegment(value: 2, label: Text('2 hours')),
              ],
              selected: {_durationHours},
              onSelectionChanged: _submitting
                  ? null
                  : (selection) =>
                        setState(() => _durationHours = selection.first),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
            const SizedBox(height: 18),
            SizedBox(
              height: 52,
              child: FilledButton(
                onPressed: _submitting ? null : _submit,
                child: Text(_submitting ? 'Booking…' : 'Confirm booking'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickTime() async {
    final latestStart = TimeOfDay(hour: 20 - _durationHours, minute: 0);
    final selected = await showAdaptiveCampusTimePicker(
      context: context,
      initialTime: _time,
      helpText: 'Select booking start time',
      minTime: const TimeOfDay(hour: 8, minute: 0),
      maxTime: latestStart,
    );
    if (mounted && selected != null) setState(() => _time = selected);
  }

  Future<void> _submit() async {
    final start = DateTime(
      _date.year,
      _date.month,
      _date.day,
      _time.hour,
      _time.minute,
    );
    final end = start.add(Duration(hours: _durationHours));
    if (start.hour < 8 || end.hour > 20 || (end.hour == 20 && end.minute > 0)) {
      setState(
        () => _error =
            'The complete booking must be between 8:00 AM and 8:00 PM.',
      );
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await widget.repository.createBooking(
        roomId: _room.id,
        startsAt: start,
        endsAt: end,
      );
      if (mounted) Navigator.of(context).pop(true);
    } on CampusServiceFailure catch (error) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = error.message;
      });
    }
  }
}

class _MyBookingsTiltCard extends StatefulWidget {
  const _MyBookingsTiltCard({required this.onTap});

  final VoidCallback onTap;

  @override
  State<_MyBookingsTiltCard> createState() => _MyBookingsTiltCardState();
}

class _MyBookingsTiltCardState extends State<_MyBookingsTiltCard> {
  double _x = 0;
  double _y = 0;
  double _pointerX = 0.5;
  double _pointerY = 0.5;
  bool _hovered = false;
  bool _touching = false;
  int? _touchPointer;

  void _track(Offset position, Size size) {
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    setState(() {
      _pointerX = (position.dx / size.width).clamp(0, 1);
      _pointerY = (position.dy / size.height).clamp(0, 1);
      _x = reducedMotion ? 0 : (_pointerY - 0.5) * -0.10;
      _y = reducedMotion ? 0 : (_pointerX - 0.5) * 0.10;
    });
  }

  void _reset() => setState(() {
    _x = 0;
    _y = 0;
  });

  void _endTouch(PointerEvent event) {
    if (_touchPointer != event.pointer) return;
    _touchPointer = null;
    setState(() {
      _touching = false;
      _x = 0;
      _y = 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final clean = AppTheme.isClean(context);
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final active = _hovered || _touching;
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = Size(constraints.maxWidth, 76);
        return Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: (event) {
            if (_touchPointer != null) return;
            _touchPointer = event.pointer;
            setState(() => _touching = true);
            _track(event.localPosition, size);
          },
          onPointerMove: (event) {
            if (_touchPointer == event.pointer) {
              _track(event.localPosition, size);
            }
          },
          onPointerUp: _endTouch,
          onPointerCancel: _endTouch,
          child: MouseRegion(
            onEnter: (event) {
              setState(() => _hovered = true);
              _track(event.localPosition, size);
            },
            onHover: (event) => _track(event.localPosition, size),
            onExit: (_) {
              setState(() => _hovered = false);
              if (!_touching) _reset();
            },
            child: Semantics(
              button: true,
              label: 'My bookings. Review your room schedule.',
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: widget.onTap,
                child: AnimatedContainer(
                  duration: reducedMotion
                      ? Duration.zero
                      : const Duration(milliseconds: 150),
                  curve: Curves.easeOutCubic,
                  transformAlignment: Alignment.center,
                  transform: Matrix4.identity()
                    ..setEntry(3, 2, 0.0012)
                    ..setTranslationRaw(0, active && !reducedMotion ? -4 : 0, 0)
                    ..rotateX(_x)
                    ..rotateY(_y),
                  constraints: const BoxConstraints(minHeight: 76),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: clean ? colors.primary : null,
                    gradient: clean
                        ? null
                        : LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [colors.primary, colors.secondary],
                          ),
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(
                      color: Colors.white.withValues(
                        alpha: active ? 0.60 : 0.20,
                      ),
                    ),
                    boxShadow: clean
                        ? CleanDepth.raised(pressed: _touching)
                        : [
                            BoxShadow(
                              color: colors.primary.withValues(alpha: 0.22),
                              blurRadius: 24,
                              offset: const Offset(0, 10),
                            ),
                          ],
                  ),
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: IgnorePointer(
                          child: AnimatedOpacity(
                            opacity: active ? 1 : 0,
                            duration: AppPrimitives.fast,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: RadialGradient(
                                  center: Alignment(
                                    _pointerX * 2 - 1,
                                    _pointerY * 2 - 1,
                                  ),
                                  radius: 0.75,
                                  colors: [
                                    Colors.white.withValues(alpha: 0.24),
                                    Colors.transparent,
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      Row(
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(17),
                            ),
                            child: const Icon(
                              Icons.event_note_rounded,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(width: 14),
                          const Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'My bookings',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 17,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                SizedBox(height: 3),
                                Text(
                                  'Tap to review your room schedule',
                                  style: TextStyle(color: Colors.white70),
                                ),
                              ],
                            ),
                          ),
                          const Icon(
                            Icons.arrow_forward_rounded,
                            color: Colors.white,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _MyBookingsSheet extends StatefulWidget {
  const _MyBookingsSheet({required this.repository});
  final CampusServiceRepository repository;

  @override
  State<_MyBookingsSheet> createState() => _MyBookingsSheetState();
}

class _MyBookingsSheetState extends State<_MyBookingsSheet> {
  List<CampusBooking>? _bookings;
  String? _error;
  String? _busyId;
  bool _submitting = false;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final generation = ++_generation;
    try {
      final bookings = await widget.repository.bookingHistory();
      if (!mounted || generation != _generation) return;
      setState(() {
        _bookings = bookings;
        _error = null;
      });
    } catch (error) {
      if (!mounted || generation != _generation) return;
      setState(
        () => _error = error is CampusServiceFailure
            ? error.message
            : 'Bookings could not be refreshed. Try again.',
      );
    }
  }

  Future<void> _cancel(CampusBooking booking) async {
    if (_busyId != null) return;
    setState(() => _busyId = booking.id);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Cancel this booking?'),
        content: Text(
          '${booking.roomCode} · ${booking.roomName}\n'
          '${_formatDateTime(booking.startsAt)}–${_formatTime(booking.endsAt)}\n\n'
          'Your reserved time will be released. This booking will stay in history.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep booking'),
          ),
          PearlActionButton(
            label: 'Cancel booking',
            destructive: true,
            onPressed: () => Navigator.pop(context, true),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (confirmed != true) {
      setState(() => _busyId = null);
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    ++_generation; // Discard a refresh started before this mutation.
    try {
      await widget.repository.cancelBooking(booking.id);
      if (!mounted) return;
      setState(() {
        _bookings = _bookings
            ?.map(
              (item) => item.id == booking.id
                  ? CampusBooking(
                      id: item.id,
                      roomCode: item.roomCode,
                      roomName: item.roomName,
                      block: item.block,
                      startsAt: item.startsAt,
                      endsAt: item.endsAt,
                      status: 'cancelled',
                    )
                  : item,
            )
            .toList();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Booking cancelled. Your time slot has been released.'),
        ),
      );
      await _load();
    } catch (error) {
      if (!mounted) return;
      final message = error is CampusServiceFailure
          ? error.message
          : 'Could not cancel the booking. Refresh and try again.';
      await _load();
      if (mounted) setState(() => _error = message);
    } finally {
      if (mounted) {
        setState(() {
          _busyId = null;
          _submitting = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: SizedBox(
      height: MediaQuery.sizeOf(context).height * .78,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'My bookings',
              style: Theme.of(context).textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            const Text(
              'You can cancel your own booking before it starts. Times shown in your device time zone.',
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
              TextButton(
                onPressed: _busyId == null ? _load : null,
                child: const Text('Retry'),
              ),
            ],
            const SizedBox(height: 12),
            Expanded(
              child: _bookings == null && _error == null
                  ? const Center(child: CircularProgressIndicator.adaptive())
                  : RefreshIndicator(
                      onRefresh: () async {
                        if (_busyId == null) await _load();
                      },
                      child: ListView.separated(
                        physics: const AlwaysScrollableScrollPhysics(),
                        itemCount: _bookings?.isEmpty != false
                            ? 1
                            : _bookings!.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          if (_bookings == null) {
                            return const SizedBox.shrink();
                          }
                          if (_bookings!.isEmpty) {
                            return const _EmptyBookings();
                          }
                          final booking = _bookings![index];
                          return _BookingTile(
                            booking: booking,
                            busy: _submitting && _busyId == booking.id,
                            onCancel: _busyId == null
                                ? () => _cancel(booking)
                                : null,
                          );
                        },
                      ),
                    ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _BookingTile extends StatelessWidget {
  const _BookingTile({required this.booking, this.onCancel, this.busy = false});
  final CampusBooking booking;
  final VoidCallback? onCancel;
  final bool busy;

  @override
  Widget build(BuildContext context) => InteractiveSurface(
    spotlight: Theme.of(context).brightness == Brightness.dark,
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '${booking.roomCode} · ${booking.roomName}',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 6),
          Text(
            '${_formatDateTime(booking.startsAt)}–${_formatTime(booking.endsAt)}\n'
            '${booking.block} · ${booking.status.toUpperCase()}',
          ),
          if (booking.canCancel) ...[
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerRight,
              child: PearlActionButton(
                key: ValueKey('cancel-booking-${booking.id}'),
                label: busy ? 'Cancelling…' : 'Cancel',
                destructive: true,
                onPressed: onCancel,
              ),
            ),
          ],
        ],
      ),
    ),
  );
}

class _EmptyBookings extends StatelessWidget {
  const _EmptyBookings();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 32),
    child: Column(
      children: [
        Icon(
          Icons.event_busy_outlined,
          size: 42,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
        const SizedBox(height: 10),
        const Text('Choose a campus block to make your first booking.'),
      ],
    ),
  );
}

class _BookingError extends StatelessWidget {
  const _BookingError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          Icon(
            Icons.cloud_off_outlined,
            size: 36,
            color: Theme.of(context).colorScheme.error,
          ),
          const SizedBox(height: 10),
          Text(message, textAlign: TextAlign.center),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Try again'),
          ),
        ],
      ),
    ),
  );
}

String _formatDate(DateTime value) =>
    '${value.day.toString().padLeft(2, '0')}/${value.month.toString().padLeft(2, '0')}/${value.year}';

String _formatTime(DateTime value) =>
    formatTime12h(TimeOfDay.fromDateTime(value));

String _formatDateTime(DateTime value) =>
    '${_formatDate(value)} ${_formatTime(value)}';
