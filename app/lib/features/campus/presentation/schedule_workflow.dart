import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/adaptive_time_picker.dart';
import '../../../core/widgets/glass_action_sheet.dart';
import '../../../core/widgets/interactive_surface.dart';
import '../../../core/widgets/spring_pressable.dart';
import '../data/campus_service_repository.dart';

class CampusScheduleWorkflow extends ConsumerStatefulWidget {
  const CampusScheduleWorkflow({super.key, required this.isStaff});

  final bool isStaff;

  @override
  ConsumerState<CampusScheduleWorkflow> createState() =>
      _CampusScheduleWorkflowState();
}

class _CampusScheduleWorkflowState
    extends ConsumerState<CampusScheduleWorkflow> {
  static const _days = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  int? _weekday = DateTime.now().weekday;
  bool _loading = true;
  String? _error;
  List<CampusSchedule> _schedules = const [];
  List<CampusRoom> _rooms = const [];
  List<CampusStudent> _students = const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  Widget build(BuildContext context) {
    final selected = _weekday == null
        ? _schedules
        : _schedules.where((item) => item.weekday == _weekday).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Weekly schedule',
                style: Theme.of(context).textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
            ),
            if (widget.isStaff)
              FilledButton.icon(
                onPressed: _loading ? null : _addClass,
                icon: const Icon(Icons.add_rounded),
                label: const Text('Add class'),
              ),
          ],
        ),
        const SizedBox(height: AppPrimitives.space3),
        LayoutBuilder(
          builder: (context, constraints) {
            final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
            final fittingDays = (constraints.maxWidth / (48 * textScale))
                .floor()
                .clamp(1, 7);
            final daysPerRow = fittingDays == 7
                ? 7
                : fittingDays >= 4
                ? 4
                : fittingDays;
            if (daysPerRow == 7) return _daySegments([1, 2, 3, 4, 5, 6, 7]);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var start = 1; start <= 7; start += daysPerRow) ...[
                  if (start > 1) const SizedBox(height: AppPrimitives.space2),
                  _daySegments([
                    for (
                      var day = start;
                      day <= 7 && day < start + daysPerRow;
                      day++
                    )
                      day,
                  ]),
                ],
              ],
            );
          },
        ),
        const SizedBox(height: AppPrimitives.space5),
        Row(
          children: [
            Expanded(
              child: Text(
                _weekday == null ? 'All days' : _days[_weekday! - 1],
                style: Theme.of(context).textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
            ),
            FilterChip(
              label: const Text('All days'),
              selected: _weekday == null,
              onSelected: (selected) => setState(
                () => _weekday = selected ? null : DateTime.now().weekday,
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
                : 'No Class!! Enjoy your day',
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

  Widget _daySegments(List<int> days) => SegmentedButton<int>(
    showSelectedIcon: false,
    emptySelectionAllowed: true,
    style: const ButtonStyle(
      padding: WidgetStatePropertyAll(EdgeInsets.zero),
      minimumSize: WidgetStatePropertyAll(Size(48, 48)),
    ),
    segments: [
      for (final day in days)
        ButtonSegment(value: day, label: Text(_days[day - 1].substring(0, 3))),
    ],
    selected: _weekday != null && days.contains(_weekday) ? {_weekday!} : {},
    onSelectionChanged: (value) {
      if (value.isNotEmpty) setState(() => _weekday = value.first);
    },
  );

  List<Widget> _scheduleCards(List<CampusSchedule> schedules) => [
    for (var index = 0; index < schedules.length; index++) ...[
      _ScheduleCard(
        schedule: schedules[index],
        onEdit: schedules[index].canManage
            ? () => _editClass(schedules[index])
            : null,
        onDelete: schedules[index].canManage
            ? () => _deleteClass(schedules[index])
            : null,
      ),
      if (index != schedules.length - 1)
        const SizedBox(height: AppPrimitives.space3),
    ],
  ];

  Future<void> _load() async {
    final repository = ref.read(campusServiceRepositoryProvider);
    if (repository == null) {
      setState(() {
        _loading = false;
        _error = 'Supabase is not configured for this run.';
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final values = await Future.wait([
        repository.schedules(),
        repository.rooms(),
        if (widget.isStaff) repository.students(),
      ]);
      if (!mounted) return;
      setState(() {
        _schedules = values[0] as List<CampusSchedule>;
        _rooms = values[1] as List<CampusRoom>;
        _students = widget.isStaff
            ? values[2] as List<CampusStudent>
            : const [];
        _loading = false;
      });
    } on CampusServiceFailure catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.message;
      });
    }
  }

  Future<void> _addClass() async {
    if (_rooms.isEmpty) return;
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _CreateScheduleSheet(
        rooms: _rooms,
        students: _students,
        initialWeekday: _weekday ?? DateTime.now().weekday,
        repository: ref.read(campusServiceRepositoryProvider)!,
      ),
    );
    if (saved == true) await _load();
  }

  Future<void> _editClass(CampusSchedule schedule) async {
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
          'Enrolled students will no longer see it.',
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
  const _ScheduleCard({required this.schedule, this.onEdit, this.onDelete});

  final CampusSchedule schedule;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return InteractiveSurface(
      spotlight: Theme.of(context).brightness == Brightness.dark,
      semanticLabel:
          '${schedule.title}, ${schedule.timeLabel}, ${schedule.locationLabel}',
      child: Padding(
        padding: const EdgeInsets.all(AppPrimitives.space4),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: colors.primaryContainer,
                borderRadius: BorderRadius.circular(AppPrimitives.radiusMedium),
              ),
              child: Icon(
                Icons.menu_book_outlined,
                color: colors.onPrimaryContainer,
              ),
            ),
            const SizedBox(width: AppPrimitives.space3),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    schedule.timeLabel,
                    style: TextStyle(
                      color: colors.primary,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: AppPrimitives.space1),
                  Text(
                    schedule.title,
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: AppPrimitives.space1),
                  Text(
                    schedule.locationLabel,
                    style: TextStyle(color: colors.onSurfaceVariant),
                  ),
                  const SizedBox(height: AppPrimitives.space1),
                  Text(
                    'Teacher · ${schedule.teacherName}',
                    style: TextStyle(color: colors.onSurfaceVariant),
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
      ),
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
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(AppPrimitives.space6),
      child: Column(
        children: [
          Icon(icon, size: 38, color: Theme.of(context).colorScheme.primary),
          const SizedBox(height: AppPrimitives.space2),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          ?action,
        ],
      ),
    ),
  );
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
