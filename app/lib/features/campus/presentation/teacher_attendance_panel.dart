import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/edge_refresh.dart';
import '../../../core/widgets/ink_paper.dart';
import '../../../core/widgets/inline_date_calendar.dart';
import '../data/campus_service_repository.dart';

class TeacherAttendancePanel extends ConsumerStatefulWidget {
  const TeacherAttendancePanel({
    super.key,
    this.initialScheduleId,
    this.initialDate,
  });
  final String? initialScheduleId;
  final DateTime? initialDate;
  @override
  ConsumerState<TeacherAttendancePanel> createState() =>
      _TeacherAttendancePanelState();
}

class _TeacherAttendancePanelState
    extends ConsumerState<TeacherAttendancePanel> {
  List<CampusSchedule> _courses = [];
  String? _courseId, _error;
  TeacherAttendanceReport? _report;
  late DateTime _date;
  bool _loading = true, _calendarOpen = false;
  int _request = 0;
  AttendanceStatus? _filter;
  String _query = '';
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _date = widget.initialDate ?? campusDate();
    _courseId = widget.initialScheduleId;
    _load(reloadCourses: true);
  }

  Future<void> _load({bool reloadCourses = false}) async {
    if (_saving) return;
    final request = ++_request;
    final repository = ref.read(campusServiceRepositoryProvider);
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      if (repository == null) {
        throw const CampusServiceFailure(
          'Supabase is not configured for this run.',
        );
      }
      if (reloadCourses) {
        final courses = await repository.teacherAttendanceCourses().timeout(
          const Duration(seconds: 20),
        );
        if (!mounted || request != _request) return;
        setState(() {
          _courses = courses;
          if (!_courses.any((c) => c.id == _courseId)) {
            _courseId = _courses.firstOrNull?.id;
            _report = null;
          }
        });
      }
      final id = _courseId;
      if (id != null) {
        final report = await repository
            .teacherAttendanceReport(scheduleId: id, date: _date)
            .timeout(const Duration(seconds: 20));
        if (!mounted || request != _request) return;
        _report = report;
      }
    } catch (error) {
      if (!mounted || request != _request) return;
      _error = error is CampusServiceFailure
          ? error.message
          : 'Could not load attendance. Check your connection and retry.';
    } finally {
      if (mounted && request == _request) setState(() => _loading = false);
    }
  }

  void _selectDate(DateTime value) {
    setState(() {
      _date = value;
      _report = null;
      _filter = null;
    });
    _load();
  }

  Future<void> _editStudent(AttendanceStudentRow student) async {
    final report = _report;
    final repository = ref.read(campusServiceRepositoryProvider);
    if (report == null ||
        !report.canAdjust ||
        _saving ||
        _loading ||
        repository == null) {
      return;
    }
    final draft = await showDialog<({String status, String note})>(
      context: context,
      builder: (_) => _AttendanceCorrectionDialog(student: student),
    );
    if (draft == null || !mounted) return;
    // The dialog captures its course/date; a refresh must not apply to a new view.
    if (_report != report || _saving) return;
    ++_request;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final result = await repository
          .setStudentAttendanceStatus(
            scheduleId: report.scheduleId,
            date: report.date,
            studentId: student.id,
            status: draft.status,
            note: draft.note,
          )
          .timeout(const Duration(seconds: 20));
      if (!mounted) return;
      setState(() => _report = result);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Attendance status saved.')));
    } catch (error) {
      if (!mounted) return;
      setState(
        () => _error = error is CampusServiceFailure ? error.message : 'Could not confirm the change. Refresh attendance before trying again.',
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final report = _report;
    final rows =
        report?.students
            .where(
              (s) =>
                  (_filter == null || s.status == _filter) &&
                  '${s.name} ${s.email} ${s.studentNumber ?? ''}'
                      .toLowerCase()
                      .contains(_query.toLowerCase()),
            )
            .toList() ??
        [];
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Course attendance',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh attendance',
            onPressed: _loading || _saving
                ? null
                : () => _load(reloadCourses: true),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: CampusEdgeRefresh(
        onRefresh: () => _load(reloadCourses: true),
        child: ListView.builder(
          key: const Key('attendance_list'),
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 40),
          itemCount: rows.length + 1,
          itemBuilder: (context, index) {
            if (index > 0) {
              return Padding(
                padding: const EdgeInsets.only(top: 12),
                child: AttendanceStudentCard(
                  student: rows[index - 1],
                  onEdit:
                      report?.canAdjust == true &&
                          !_loading &&
                          !_saving &&
                          _error == null
                      ? () => _editStudent(rows[index - 1])
                      : null,
                ),
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('Campus time · Malaysia (UTC+8)'),
                const SizedBox(height: 8),
                const Text(
                  'Only classes you created. Other staff and administrators cannot view these attendance records.',
                ),
                const SizedBox(height: 16),
                if (_courses.isNotEmpty)
                  DropdownButtonFormField<String>(
                    key: ValueKey(_courseId),
                    initialValue: _courseId,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Class'),
                    items: _courses
                        .map(
                          (c) => DropdownMenuItem(
                            value: c.id,
                            child: Text(
                              '${c.title}${c.isActive ? '' : ' · Archived'}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: _saving
                        ? null
                        : (id) {
                            setState(() {
                              _courseId = id;
                              _report = null;
                              _filter = null;
                            });
                            _load();
                          },
                  ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _saving
                      ? null
                      : () => setState(() => _calendarOpen = !_calendarOpen),
                  icon: const Icon(Icons.calendar_month_outlined),
                  label: Text(attendanceDateLabel(_date)),
                ),
                if (_calendarOpen)
                  InlineDateCalendar(
                    value: _date,
                    firstDate: DateTime(2020),
                    lastDate: DateTime(2100),
                    onChanged: (value) {
                      if (!_saving) _selectDate(value);
                    },
                  ),
                if (_loading || _saving)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 20),
                    child: LinearProgressIndicator(),
                  ),
                if (_error != null) ...[
                  const SizedBox(height: 16),
                  Text(
                    _error!,
                    key: const Key('attendance_error'),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                  if (report != null)
                    const Text(
                      'Showing previously loaded data. Counts may have changed.',
                    ),
                  TextButton(
                    onPressed: () => _load(reloadCourses: _courses.isEmpty),
                    child: const Text('Try again'),
                  ),
                ],
                if (!_loading && _error == null && _courses.isEmpty)
                  const UniCard(
                    tilt: false,
                    child: Text(
                      'No classes yet. Create a scheduled class and enrol students to start taking attendance.',
                    ),
                  ),
                if (report != null) ...[
                  const SizedBox(height: 20),
                  Text(
                    report.title,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  if (report.startsAt != null)
                    Text(
                      '${campusTimeLabel(report.startsAt!)}–${campusTimeLabel(report.endsAt!)} · ${report.location ?? ''}',
                    ),
                  const SizedBox(height: 12),
                  UniCard(
                    tilt: false,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          report.attendanceRate == null
                              ? 'Final rate unavailable'
                              : '${(report.attendanceRate! * 100).toStringAsFixed(1)}% attendance',
                          key: const Key('attendance_rate'),
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 18,
                          runSpacing: 8,
                          children: [
                            Text('${report.attended} Attended'),
                            Text('${report.absent} Absent'),
                            Text('${report.pending} Pending'),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Text(
                          !report.scheduledDay
                              ? 'No class is scheduled for this date.'
                              : !report.hasOccurrence
                              ? 'Attendance was not opened. No student is marked absent and this date has no attendance rate.'
                              : report.cancelled
                              ? 'Class archived before it ended. Remaining students are not marked absent; no final attendance rate is calculated.'
                              : !report.rosterComplete
                              ? 'Legacy record: the original enrolled roster is unavailable. Only known attendees are shown; absences and percentages cannot be reconstructed.'
                              : !report.closed
                              ? 'Class has not ended. Unscanned students remain pending unless you set their status manually.'
                              : 'Effective Attended ÷ saved class roster. Manual corrections update the result; later enrolment changes do not rewrite this roster.',
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Updated ${campusTimeLabel(report.serverNow)} MYT · Pull to refresh',
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'IP is device-reported, not proof of presence. Shared IPs are allowed.',
                  ),
                  const SizedBox(height: 20),
                  TextField(
                    onChanged: (value) => setState(() => _query = value),
                    decoration: const InputDecoration(
                      labelText: 'Find a student',
                      prefixIcon: Icon(Icons.search),
                      hintText: 'Name, student ID or email',
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      ChoiceChip(
                        label: const Text('All'),
                        selected: _filter == null,
                        onSelected: (_) => setState(() => _filter = null),
                      ),
                      for (final status in [
                        AttendanceStatus.attended,
                        AttendanceStatus.absent,
                        AttendanceStatus.pending,
                      ])
                        ChoiceChip(
                          label: Text(status.label),
                          selected: _filter == status,
                          onSelected: (_) => setState(() => _filter = status),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    '${rows.length} students shown',
                    key: const Key('attendance_student_count'),
                  ),
                  if (rows.isEmpty)
                    const Padding(
                      padding: EdgeInsets.only(top: 12),
                      child: Text('No matching students.'),
                    ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

class AttendanceStudentCard extends StatelessWidget {
  const AttendanceStudentCard({super.key, required this.student, this.onEdit});
  final AttendanceStudentRow student;
  final VoidCallback? onEdit;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final statusColor = student.status == AttendanceStatus.absent
        ? colors.error
        : colors.onSurface;
    return UniCard(
      tilt: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(student.name, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(student.studentNumber ?? 'Student ID not set'),
          Text(student.email),
          const SizedBox(height: 12),
          Text(
            student.status.label,
            style: TextStyle(color: statusColor, fontWeight: FontWeight.w700),
          ),
          if (student.checkedInAt != null)
            Text('Checked in · ${campusTimeLabel(student.checkedInAt!)} MYT'),
          const SizedBox(height: 8),
          SelectableText(
            'Reported local IP · ${student.reportedIp ?? 'Unavailable'}',
          ),
          Text('Device · ${student.deviceName ?? 'Not recorded'}'),
          if (student.manualStatus != null) ...[
            const SizedBox(height: 10),
            Text(
              'Manually set to ${AttendanceStatus.parse(student.manualStatus).label}',
            ),
            if (student.adjustedAt != null)
              Text(
                '${student.adjustedByName ?? 'Course teacher'} · ${attendanceDateLabel(campusDate(student.adjustedAt))} ${campusTimeLabel(student.adjustedAt!)} MYT',
              ),
            if (student.adjustmentNote?.isNotEmpty == true)
              Text(student.adjustmentNote!),
            const Text('Original scan evidence is preserved above.'),
          ],
          if (onEdit != null) ...[
            const SizedBox(height: 10),
            OutlinedButton.icon(
              key: ValueKey('edit_attendance_${student.id}'),
              onPressed: onEdit,
              icon: const Icon(Icons.edit_outlined),
              label: const Text('Change attendance'),
            ),
          ],
        ],
      ),
    );
  }
}

class _AttendanceCorrectionDialog extends StatefulWidget {
  const _AttendanceCorrectionDialog({required this.student});
  final AttendanceStudentRow student;
  @override
  State<_AttendanceCorrectionDialog> createState() =>
      _AttendanceCorrectionDialogState();
}

class _AttendanceCorrectionDialogState
    extends State<_AttendanceCorrectionDialog> {
  late String _status =
      widget.student.manualStatus ??
      (widget.student.status == AttendanceStatus.attended
          ? 'attended'
          : 'absent');
  final _note = TextEditingController();
  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Change attendance'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(widget.student.name),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: _status,
            decoration: const InputDecoration(labelText: 'Attendance status'),
            items: const [
              DropdownMenuItem(value: 'attended', child: Text('Attended')),
              DropdownMenuItem(value: 'absent', child: Text('Absent')),
              DropdownMenuItem(
                value: 'automatic',
                child: Text('Use original scan status'),
              ),
            ],
            onChanged: (value) => setState(() => _status = value!),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _note,
            maxLength: 500,
            maxLines: 3,
            decoration: const InputDecoration(labelText: 'Reason (optional)'),
          ),
          const Text(
            'This changes the effective status. Original check-in time and IP are kept. The change is recorded with your account and time.',
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () =>
            Navigator.pop(context, (status: _status, note: _note.text.trim())),
        child: const Text('Save status'),
      ),
    ],
  );
}
