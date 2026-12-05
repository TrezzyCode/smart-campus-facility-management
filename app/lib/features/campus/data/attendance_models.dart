/// Status is decided by the campus database clock, never by the handset clock.
enum AttendanceStatus {
  attended('Attended'),
  absent('Absent'),
  pending('Pending'),
  cancelled('Cancelled'),
  notOpened('Not opened'),
  unknown('Unknown');

  const AttendanceStatus(this.label);
  final String label;
  static AttendanceStatus parse(Object? value) => switch (value) {
    'attended' => attended,
    'absent' => absent,
    'pending' => pending,
    'cancelled' => cancelled,
    'not_opened' => notOpened,
    _ => unknown,
  };
}

DateTime campusDate([DateTime? instant]) {
  final local = (instant ?? DateTime.now()).toUtc().add(
    const Duration(hours: 8),
  );
  return DateTime(local.year, local.month, local.day);
}

String attendanceDateLabel(DateTime date) =>
    '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

String campusTimeLabel(DateTime instant) {
  final local = instant.toUtc().add(const Duration(hours: 8));
  return '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
}

/// QR data must be the exact six-digit payload produced by this app.
String? parseAttendanceCode(String? raw) {
  final code = raw?.trim();
  return code != null && RegExp(r'^[0-9]{6}$').hasMatch(code) ? code : null;
}

class AttendanceStudentRow {
  const AttendanceStudentRow({
    required this.id,
    required this.name,
    required this.email,
    required this.status,
    this.studentNumber,
    this.checkedInAt,
    this.reportedIp,
    this.deviceName,
    this.manualStatus,
    this.adjustedAt,
    this.adjustedByName,
    this.adjustmentNote,
  });
  factory AttendanceStudentRow.fromJson(Map<String, dynamic> json) =>
      AttendanceStudentRow(
        id: json['student_id'] as String,
        name: json['full_name'] as String,
        email: json['email'] as String,
        studentNumber: json['student_number'] as String?,
        status: AttendanceStatus.parse(json['status']),
        checkedInAt: DateTime.tryParse(json['checked_in_at'] as String? ?? ''),
        reportedIp: json['reported_ip'] as String?,
        deviceName: json['device_name'] as String?,
        manualStatus: json['manual_status'] as String?,
        adjustedAt: DateTime.tryParse(json['adjusted_at'] as String? ?? ''),
        adjustedByName: json['adjusted_by_name'] as String?,
        adjustmentNote: json['adjustment_note'] as String?,
      );
  final String id, name, email;
  final String? studentNumber, reportedIp, deviceName;
  final AttendanceStatus status;
  final DateTime? checkedInAt;
  final String? manualStatus, adjustedByName, adjustmentNote;
  final DateTime? adjustedAt;
}

class TeacherAttendanceReport {
  TeacherAttendanceReport.fromJson(Map<String, dynamic> json)
    : scheduleId = json['schedule_id'] as String,
      title = json['title'] as String,
      date = DateTime.parse(json['class_date'] as String),
      serverNow = DateTime.parse(json['server_now'] as String),
      hasOccurrence = json['has_occurrence'] as bool,
      rosterComplete = json['roster_complete'] as bool,
      closed = json['closed'] as bool,
      cancelled = json['cancelled'] as bool? ?? false,
      canAdjust = json['can_adjust'] as bool? ?? false,
      scheduledDay = json['scheduled_day'] as bool,
      startsAt = DateTime.tryParse(json['starts_at'] as String? ?? ''),
      endsAt = DateTime.tryParse(json['ends_at'] as String? ?? ''),
      location = json['location'] as String?,
      students = List.unmodifiable(
        (json['students'] as List<dynamic>).map(
          (row) => AttendanceStudentRow.fromJson(row as Map<String, dynamic>),
        ),
      );
  final String scheduleId, title;
  final DateTime date, serverNow;
  final DateTime? startsAt, endsAt;
  final String? location;
  final bool hasOccurrence, rosterComplete, closed, scheduledDay, cancelled;
  final bool canAdjust;
  final List<AttendanceStudentRow> students;
  int count(AttendanceStatus status) =>
      students.where((s) => s.status == status).length;
  int get attended => count(AttendanceStatus.attended);
  int get absent => count(AttendanceStatus.absent);
  int get pending => count(AttendanceStatus.pending);
  // A missing roster, ongoing class or empty class has no final percentage.
  double? get attendanceRate =>
      hasOccurrence &&
          !cancelled &&
          rosterComplete &&
          closed &&
          students.isNotEmpty &&
          attended + absent == students.length
      ? attended / students.length
      : null;
}
