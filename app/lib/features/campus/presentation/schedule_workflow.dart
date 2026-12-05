import 'dart:async';

import 'teacher_attendance_panel.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/adaptive_time_picker.dart';
import '../../../core/widgets/glass_action_sheet.dart';
import '../../../core/widgets/inline_date_calendar.dart';
import '../../../core/widgets/interactive_surface.dart';
import '../../../core/widgets/card_tilt_surface.dart';
import '../../../core/widgets/spring_pressable.dart';
import '../data/campus_service_repository.dart';

class CampusScheduleWorkflow extends ConsumerStatefulWidget {
  const CampusScheduleWorkflow({super.key, required this.isStaff});

  final bool isStaff;

  @override
  ConsumerState<CampusScheduleWorkflow> createState() =>
      _CampusScheduleWorkflowState();
}

class _CampusScheduleWorkflowState extends ConsumerState<CampusScheduleWorkflow>
    with WidgetsBindingObserver {
  static const _days = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  late DateTime _selectedDate;
  int? _weekday;
  bool _calendarOpen = false;
  bool _loading = true;
  String? _error;
  List<CampusSchedule> _schedules = const [];
  List<CampusRoom> _rooms = const [];
  List<CampusStudent> _students = const [];
  StreamSubscription<void>? _scheduleChanges;
  Timer? _scheduleDebounce;
  int _loadEpoch = 0;
  bool _editorLoading = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _selectedDate = DateUtils.dateOnly(DateTime.now());
    _weekday = _selectedDate.weekday;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _load();
      _scheduleChanges = ref
          .read(campusServiceRepositoryProvider)
          ?.watchScheduleChanges()
          .listen(
            (_) {
              _scheduleDebounce?.cancel();
              _scheduleDebounce = Timer(const Duration(milliseconds: 250), () {
                if (mounted) _load(showLoading: false);
              });
            },
            onError: (Object error) {
              // Keep the last successful RPC result; manual refresh remains available.
            },
          );
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _load(showLoading: false);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _scheduleDebounce?.cancel();
    _scheduleChanges?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final journal =
        AppTheme.journalLayoutEnabled.value ||
        AppTheme.atelierLayoutEnabled.value;
    final localizations = MaterialLocalizations.of(context);
    final weekStart = DateTime(
      _selectedDate.year,
      _selectedDate.month,
      _selectedDate.day - _selectedDate.weekday + DateTime.monday,
    );
    final selected = _weekday == null
        ? _schedules
        : _schedules.where((item) => item.weekday == _weekday).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.isStaff)
          const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: Text(
              'Only classes you created are shown, including in All days.',
            ),
          ),
        Align(
          alignment: Alignment.centerRight,
          child: IconButton(
            tooltip: 'Refresh schedule',
            onPressed: _loading ? null : () => _load(showLoading: false),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ),
        if (!journal) ...[
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.isStaff
                          ? 'Weekly classes'
                          : 'Your week, at a glance',
                      style: Theme.of(context).textTheme.titleLarge
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: AppPrimitives.space1),
                    Text(
                      'Classes repeat each week',
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: colors.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              if (widget.isStaff)
                IconButton.filledTonal(
                  tooltip: 'Add class',
                  onPressed: _loading || _editorLoading ? null : _addClass,
                  icon: const Icon(Icons.add_rounded),
                ),
            ],
          ),
          const SizedBox(height: AppPrimitives.space5),
        ],
        Row(
          children: [
            Expanded(
              child: Tooltip(
                message: _calendarOpen ? 'Hide calendar' : 'Choose date',
                child: OutlinedButton.icon(
                  key: const Key('schedule_month_picker'),
                  onPressed: () =>
                      setState(() => _calendarOpen = !_calendarOpen),
                  icon: const Icon(Icons.calendar_today_outlined),
                  label: Text(
                    localizations.formatMonthYear(_selectedDate),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ),
            if (journal && widget.isStaff)
              IconButton.filledTonal(
                tooltip: 'Add class',
                onPressed: _loading || _editorLoading ? null : _addClass,
                icon: const Icon(Icons.add_rounded),
              ),
            IconButton(
              key: const Key('schedule_previous_week'),
              tooltip: 'Previous week',
              onPressed: () => _changeWeek(-1),
              icon: const Icon(Icons.chevron_left_rounded),
            ),
            IconButton(
              key: const Key('schedule_next_week'),
              tooltip: 'Next week',
              onPressed: () => _changeWeek(1),
              icon: const Icon(Icons.chevron_right_rounded),
            ),
          ],
        ),
        if (_calendarOpen) ...[
          const SizedBox(height: AppPrimitives.space3),
          InlineDateCalendar(
            value: _selectedDate,
            firstDate: DateTime(2020),
            lastDate: DateTime(2100),
            onChanged: (date) => setState(() {
              _selectedDate = date;
              if (_weekday != null) _weekday = date.weekday;
            }),
          ),
        ],
        const SizedBox(height: AppPrimitives.space2),
        _weekStrip(weekStart),
        const SizedBox(height: AppPrimitives.space5),
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _weekday == null
                        ? 'All days'
                        : localizations.formatMediumDate(_selectedDate),
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  if (_weekday == null)
                    Text(
                      'Weekly classes by day',
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: colors.onSurfaceVariant),
                    ),
                ],
              ),
            ),
            FilterChip(
              label: const Text('All days'),
              selected: _weekday == null,
              onSelected: (selected) => setState(
                () => _weekday = selected ? null : _selectedDate.weekday,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppPrimitives.space3),
        if (_loading)
          const Center(child: CircularProgressIndicator.adaptive())
        else if (_error != null)
          _ScheduleMessage(
            icon: Icons.cloud_off_outlined,
            message: _error!,
            action: TextButton(
              onPressed: _load,
              child: const Text('Try again'),
            ),
          )
        else if (selected.isEmpty)
          _ScheduleMessage(
            icon: Icons.wb_sunny_outlined,
            message: _weekday == null
                ? 'No classes scheduled this week.'
                : 'No classes on this day.',
          )
        else if (_weekday != null)
          ..._scheduleCards(selected)
        else
          for (var day = 1; day <= _days.length; day++)
            if (_schedules.any((schedule) => schedule.weekday == day)) ...[
              if (_schedules.any((schedule) => schedule.weekday < day))
                const SizedBox(height: AppPrimitives.space5),
              Text(
                _days[day - 1],
                style: Theme.of(context).textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: AppPrimitives.space3),
              ..._scheduleCards(
                _schedules
                    .where((schedule) => schedule.weekday == day)
                    .toList(),
              ),
            ],
      ],
    );
  }

  Widget _weekStrip(DateTime weekStart) => LayoutBuilder(
    builder: (context, constraints) {
      final textScale = MediaQuery.textScalerOf(context).scale(13) / 13;
      final columns = (constraints.maxWidth / (48 * textScale)).floor().clamp(
        1,
        7,
      );
      final daysPerRow = columns >= 7
          ? 7
          : columns >= 4
          ? 4
          : columns;
      final dayWidth = constraints.maxWidth / daysPerRow;
      return Wrap(
        spacing: 0,
        runSpacing: AppPrimitives.space2,
        children: [
          for (var index = 0; index < 7; index++)
            SizedBox(
              width: dayWidth,
              child: _dayCell(
                DateTime(
                  weekStart.year,
                  weekStart.month,
                  weekStart.day + index,
                ),
              ),
            ),
        ],
      );
    },
  );

  Widget _dayCell(DateTime date) {
    final colors = Theme.of(context).colorScheme;
    final journal =
        AppTheme.journalLayoutEnabled.value ||
        AppTheme.atelierLayoutEnabled.value;
    final selected = _weekday == date.weekday;
    final today = DateUtils.isSameDay(date, DateTime.now());
    return Semantics(
      label: MaterialLocalizations.of(context).formatMediumDate(date),
      selected: selected,
      button: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: Material(
          color: selected
              ? journal
                    ? colors.primary
                    : colors.primaryContainer
              : Colors.transparent,
          borderRadius: BorderRadius.circular(AppPrimitives.radiusMedium),
          child: InkWell(
            key: Key('schedule_day_${date.weekday}'),
            borderRadius: BorderRadius.circular(AppPrimitives.radiusMedium),
            onTap: () => setState(() {
              _selectedDate = date;
              _weekday = date.weekday;
            }),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 56),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    _days[date.weekday - 1].substring(0, 3),
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: selected
                          ? journal
                                ? colors.onPrimary
                                : colors.onPrimaryContainer
                          : colors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${date.day}',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: selected
                          ? journal
                                ? colors.onPrimary
                                : colors.onPrimaryContainer
                          : colors.onSurface,
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Container(
                    width: 4,
                    height: 4,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: today ? colors.primary : Colors.transparent,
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

  void _changeWeek(int direction) => setState(() {
    _selectedDate = DateTime(
      _selectedDate.year,
      _selectedDate.month,
      _selectedDate.day + direction * 7,
    );
  });

  List<Widget> _scheduleCards(List<CampusSchedule> schedules) {
    final sorted = [...schedules]
      ..sort((a, b) => a.startsAt.compareTo(b.startsAt));
    return [
      for (var index = 0; index < sorted.length; index++) ...[
        _ScheduleCard(
          schedule: sorted[index],
          onAttendance: widget.isStaff && sorted[index].canManage
              ? () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => TeacherAttendancePanel(
                      initialScheduleId: sorted[index].id,
                      initialDate: _selectedDate,
                    ),
                  ),
                )
              : null,
          onEdit: sorted[index].canManage
              ? () => _editClass(sorted[index])
              : null,
          onDelete: sorted[index].canManage
              ? () => _deleteClass(sorted[index])
              : null,
        ),
        if (index != sorted.length - 1)
          const SizedBox(height: AppPrimitives.space3),
      ],
    ];
  }

  Future<void> _load({bool showLoading = true}) async {
    final epoch = ++_loadEpoch;
    final repository = ref.read(campusServiceRepositoryProvider);
    if (repository == null) {
      setState(() {
        _loading = false;
        _error = 'Supabase is not configured for this run.';
      });
      return;
    }
    setState(() {
      _loading = showLoading;
      _error = null;
    });
    try {
      final schedules = await repository.schedules().timeout(
        const Duration(seconds: 20),
      );
      if (!mounted || epoch != _loadEpoch) return;
      setState(() {
        _schedules = schedules;
        _loading = false;
      });
    } catch (error) {
      if (!mounted || epoch != _loadEpoch) return;
      setState(() {
        _loading = false;
        _error = error is CampusServiceFailure
            ? error.message
            : 'Could not load the schedule. Check your connection and retry.';
      });
    }
  }

  Future<bool> _prepareScheduleEditor() async {
    if (_editorLoading) return false;
    final repository = ref.read(campusServiceRepositoryProvider);
    if (repository == null) return false;
    setState(() => _editorLoading = true);
    try {
      final options = await Future.wait([
        repository.rooms(),
        repository.students(),
      ]).timeout(const Duration(seconds: 20));
      if (!mounted) return false;
      _rooms = options[0] as List<CampusRoom>;
      _students = options[1] as List<CampusStudent>;
      if (_rooms.isEmpty) {
        throw const CampusServiceFailure(
          'No active rooms are available for this class.',
        );
      }
      return true;
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              error is CampusServiceFailure
                  ? error.message
                  : 'Could not load class editor options. Try again.',
            ),
          ),
        );
      }
      return false;
    } finally {
      if (mounted) setState(() => _editorLoading = false);
    }
  }

  Future<void> _addClass() async {
    if (!await _prepareScheduleEditor() || !mounted) return;
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _CreateScheduleSheet(
        rooms: _rooms,
        students: _students,
        initialWeekday: _weekday ?? _selectedDate.weekday,
        repository: ref.read(campusServiceRepositoryProvider)!,
      ),
    );
    if (saved == true) await _load();
  }

  Future<void> _editClass(CampusSchedule schedule) async {
    if (!await _prepareScheduleEditor() || !mounted) return;
    final repository = ref.read(campusServiceRepositoryProvider)!;
    try {
      final studentIds = await repository.scheduleStudentIds(schedule.id);
      if (!mounted) return;
      final saved = await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (_) => _CreateScheduleSheet(
          rooms: _rooms,
          students: _students,
          initialWeekday: schedule.weekday,
          repository: repository,
          schedule: schedule,
          initialStudentIds: studentIds,
        ),
      );
      if (saved == true) await _load();
    } on CampusServiceFailure catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    }
  }

  Future<void> _deleteClass(CampusSchedule schedule) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete this class?'),
        content: Text(
          '${schedule.title}\n${schedule.timeLabel} · ${schedule.locationLabel}\n\n'
          'It will be removed from the timetable. Attendance history remains available in Course attendance.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await ref
          .read(campusServiceRepositoryProvider)!
          .deleteSchedule(schedule.id);
      await _load();
    } on CampusServiceFailure catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    }
  }
}

class _ScheduleCard extends StatelessWidget {
  const _ScheduleCard({
    required this.schedule,
    this.onEdit,
    this.onDelete,
    this.onAttendance,
  });

  final CampusSchedule schedule;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;
  final VoidCallback? onAttendance;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final journal =
        AppTheme.journalLayoutEnabled.value ||
        AppTheme.atelierLayoutEnabled.value;
    final content = Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppPrimitives.space4,
        vertical: AppPrimitives.space3,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!journal)
            Container(
              width: 3,
              height: 76,
              decoration: BoxDecoration(
                color: colors.primary,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          if (!journal) const SizedBox(width: AppPrimitives.space3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  schedule.title,
                  style: Theme.of(context).textTheme.titleSmall
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: AppPrimitives.space1),
                Text(
                  schedule.timeLabel,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: colors.onSurfaceVariant),
                ),
                const SizedBox(height: AppPrimitives.space1),
                Row(
                  children: [
                    Icon(
                      Icons.location_on_outlined,
                      size: 14,
                      color: colors.onSurfaceVariant,
                    ),
                    const SizedBox(width: AppPrimitives.space1),
                    Expanded(
                      child: Text(
                        schedule.locationLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(color: colors.onSurfaceVariant),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppPrimitives.space1),
                Text(
                  'Teacher · ${schedule.teacherName}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: colors.onSurfaceVariant),
                ),
              ],
            ),
          ),
          if (onEdit != null && onDelete != null)
            IconButton(
              tooltip: 'Class actions',
              onPressed: () => showGlassActionSheet(
                context: context,
                title: schedule.title,
                actions: [
                  if (onAttendance != null)
                    GlassAction(
                      label: 'Course attendance',
                      icon: Icons.fact_check_outlined,
                      onSelected: onAttendance!,
                    ),
                  GlassAction(
                    label: 'Edit class',
                    icon: Icons.edit_outlined,
                    onSelected: onEdit!,
                  ),
                  GlassAction(
                    label: 'Delete class',
                    icon: Icons.delete_outline_rounded,
                    destructive: true,
                    onSelected: onDelete!,
                  ),
                ],
              ),
              icon: const Icon(Icons.more_horiz_rounded),
            ),
        ],
      ),
    );
    if (journal) {
      return CardTiltSurface(
        radius: 13,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: colors.surfaceContainerLow,
            borderRadius: BorderRadius.circular(13),
            border: Border(left: BorderSide(color: colors.primary, width: 3)),
          ),
          child: content,
        ),
      );
    }
    return InteractiveSurface(
      spotlight: Theme.of(context).brightness == Brightness.dark,
      semanticLabel:
          '${schedule.title}, ${schedule.timeLabel}, ${schedule.locationLabel}',
      child: content,
    );
  }
}

class _ScheduleMessage extends StatelessWidget {
  const _ScheduleMessage({
    required this.icon,
    required this.message,
    this.action,
  });
  final IconData icon;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(AppPrimitives.space4),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppPrimitives.radiusMedium),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Row(
        children: [
          Icon(icon, size: 24, color: colors.primary),
          const SizedBox(width: AppPrimitives.space3),
          Expanded(
            child: Text(
              message,
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: colors.onSurfaceVariant),
            ),
          ),
          ?action,
        ],
      ),
    );
  }
}

class _CreateScheduleSheet extends StatefulWidget {
  const _CreateScheduleSheet({
    required this.rooms,
    required this.students,
    required this.initialWeekday,
    required this.repository,
    this.schedule,
    this.initialStudentIds = const [],
  });
  final List<CampusRoom> rooms;
  final List<CampusStudent> students;
  final int initialWeekday;
  final CampusServiceRepository repository;
  final CampusSchedule? schedule;
  final List<String> initialStudentIds;

  @override
  State<_CreateScheduleSheet> createState() => _CreateScheduleSheetState();
}

class _CreateScheduleSheetState extends State<_CreateScheduleSheet> {
  final _title = TextEditingController();
  late CampusRoom _room = widget.rooms.firstWhere(
    (room) => room.id == widget.schedule?.roomId,
    orElse: () => widget.rooms.first,
  );
  late int _weekday = widget.initialWeekday;
  late TimeOfDay _start = _storedTime(
    widget.schedule?.startsAt,
    const TimeOfDay(hour: 9, minute: 0),
  );
  late TimeOfDay _end = _storedTime(
    widget.schedule?.endsAt,
    const TimeOfDay(hour: 10, minute: 0),
  );
  bool _saving = false;
  String? _error;
  late final Set<String> _studentIds = widget.initialStudentIds.toSet();

  @override
  void initState() {
    super.initState();
    _title.text = widget.schedule?.title ?? '';
  }

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        4,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.schedule == null ? 'Create class' : 'Edit class',
            style: Theme.of(context).textTheme.titleLarge
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
          if (widget.schedule != null)
            const Padding(
              padding: EdgeInsets.only(top: 12),
              child: Text(
                'Attendance already opened for a day keeps its original time and student roster. These changes apply to future unopened classes.',
              ),
            ),
          const SizedBox(height: 16),
          TextField(
            controller: _title,
            decoration: const InputDecoration(labelText: 'Course / class name'),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<int>(
            initialValue: _weekday,
            decoration: const InputDecoration(labelText: 'Day'),
            items: [
              for (
                var i = 0;
                i < _CampusScheduleWorkflowState._days.length;
                i++
              )
                DropdownMenuItem(
                  value: i + 1,
                  child: Text(_CampusScheduleWorkflowState._days[i]),
                ),
            ],
            onChanged: _saving
                ? null
                : (value) => setState(() => _weekday = value ?? _weekday),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<CampusRoom>(
            initialValue: _room,
            decoration: const InputDecoration(labelText: 'Building and room'),
            items: widget.rooms
                .map(
                  (room) => DropdownMenuItem(
                    value: room,
                    child: Text('${room.block} · ${room.code}'),
                  ),
                )
                .toList(),
            onChanged: _saving
                ? null
                : (value) => setState(() => _room = value ?? _room),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _saving ? null : () => _pickTime(true),
                  icon: const Icon(Icons.schedule_outlined),
                  label: Text('Start ${formatTime12h(_start)}'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _saving ? null : () => _pickTime(false),
                  icon: const Icon(Icons.schedule_outlined),
                  label: Text('End ${formatTime12h(_end)}'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Text(
            'Add students',
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(
            'Only selected students will see this class and be able to check in.',
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 10),
          if (widget.students.isEmpty)
            const Text('No active student accounts are available.')
          else
            Container(
              constraints: const BoxConstraints(maxHeight: 220),
              decoration: BoxDecoration(
                border: Border.all(
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
                borderRadius: BorderRadius.circular(16),
              ),
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: widget.students.length,
                itemBuilder: (context, index) {
                  final student = widget.students[index];
                  final selected = _studentIds.contains(student.id);
                  return SpringPressable(
                    enabled: !_saving,
                    child: CheckboxListTile(
                      value: selected,
                      title: Text(student.fullName),
                      subtitle: Text(student.email),
                      onChanged: _saving
                          ? null
                          : (value) => setState(() {
                              if (value == true) {
                                _studentIds.add(student.id);
                              } else {
                                _studentIds.remove(student.id);
                              }
                            }),
                    ),
                  );
                },
              ),
            ),
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(
              _error!,
              textAlign: TextAlign.center,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
          const SizedBox(height: 18),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: Text(_saving ? 'Saving…' : 'Save class'),
          ),
        ],
      ),
    ),
  );

  Future<void> _pickTime(bool start) async {
    final value = await showAdaptiveCampusTimePicker(
      context: context,
      initialTime: start ? _start : _end,
      helpText: start ? 'Select class start time' : 'Select class end time',
    );
    if (mounted && value != null) {
      setState(() => start ? _start = value : _end = value);
    }
  }

  Future<void> _save() async {
    if (_title.text.trim().length < 2) {
      setState(() => _error = 'Enter a course or class name.');
      return;
    }
    final startMinutes = _start.hour * 60 + _start.minute;
    final endMinutes = _end.hour * 60 + _end.minute;
    if (endMinutes <= startMinutes) {
      setState(() => _error = 'End time must be later than start time.');
      return;
    }
    if (_studentIds.isEmpty) {
      setState(() => _error = 'Add at least one student to this class.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final schedule = widget.schedule;
      if (schedule == null) {
        await widget.repository.createSchedule(
          title: _title.text,
          roomId: _room.id,
          weekday: _weekday,
          startsAt: _sqlTime(_start),
          endsAt: _sqlTime(_end),
          studentIds: _studentIds.toList(),
        );
      } else {
        await widget.repository.updateSchedule(
          scheduleId: schedule.id,
          title: _title.text,
          roomId: _room.id,
          weekday: _weekday,
          startsAt: _sqlTime(_start),
          endsAt: _sqlTime(_end),
          studentIds: _studentIds.toList(),
        );
      }
      if (mounted) Navigator.of(context).pop(true);
    } on CampusServiceFailure catch (error) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = error.message;
        });
      }
    }
  }
}

String _sqlTime(TimeOfDay value) => '${formatTime24h(value)}:00';

TimeOfDay _storedTime(String? value, TimeOfDay fallback) {
  if (value == null) return fallback;
  final parts = value.split(':');
  if (parts.length < 2) return fallback;
  return TimeOfDay(
    hour: int.tryParse(parts[0]) ?? fallback.hour,
    minute: int.tryParse(parts[1]) ?? fallback.minute,
  );
}
