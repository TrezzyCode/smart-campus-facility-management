import 'package:flutter_test/flutter_test.dart';
import 'package:uniserve_app/features/campus/data/attendance_models.dart';

Map<String, dynamic> attendanceReportJson({
  String id = 'course-a',
  String title = 'Software design',
  bool closed = true,
  bool complete = true,
  bool opened = true,
  List<Map<String, dynamic>>? students,
}) => {
  'schedule_id': id,
  'title': title,
  'class_date': '2026-12-05',
  'server_now': '2026-12-05T04:30:00Z',
  'has_occurrence': opened,
  'roster_complete': complete,
  'closed': closed,
  'scheduled_day': true,
  'starts_at': opened ? '2026-12-05T01:00:00Z' : null,
  'ends_at': opened ? '2026-12-05T02:00:00Z' : null,
  'location': 'Block A · Room A001',
  'students':
      students ??
      [
        {
          'student_id': 'one',
          'full_name': 'Alex Tan',
          'email': 'alex@example.test',
          'student_number': 'STU-001',
          'status': 'attended',
          'checked_in_at': '2026-12-05T01:02:00Z',
          'reported_ip': '192.168.1.15',
          'device_name': 'Test phone',
        },
        {
          'student_id': 'two',
          'full_name': 'Mei Chen',
          'email': 'mei@example.test',
          'status': closed ? 'absent' : 'pending',
        },
      ],
};

void main() {
  test(
    'campus dates respect Malaysian midnight independently of device zone',
    () {
      expect(
        attendanceDateLabel(campusDate(DateTime.parse('2026-12-04T15:59:59Z'))),
        '2026-12-04',
      );
      expect(
        attendanceDateLabel(campusDate(DateTime.parse('2026-12-04T16:00:00Z'))),
        '2026-12-05',
      );
      expect(campusTimeLabel(DateTime.parse('2026-12-04T16:02:00Z')), '00:02');
    },
  );
  test('QR parser preserves leading zeros and rejects URLs, extra characters and Unicode digits', () {
    expect(parseAttendanceCode(' 000123 '), '000123');
    for (final value in [
      null,
      '',
      '12345',
      '1234567',
      'https://example.test/123456',
      '12 3456',
      '１２３４５６',
    ]) {
      expect(parseAttendanceCode(value), isNull);
    }
  });
  test(
    'completed exact roster rate is attended divided by all eligible students',
    () {
      final report = TeacherAttendanceReport.fromJson(attendanceReportJson());
      expect(report.attended, 1);
      expect(report.absent, 1);
      expect(report.pending, 0);
      expect(report.attendanceRate, .5);
      expect(report.students.last.reportedIp, isNull);
    },
  );
  test(
    'no final percentage for ongoing, legacy, unopened or empty classes',
    () {
      for (final json in [
        attendanceReportJson(closed: false),
        attendanceReportJson(complete: false),
        attendanceReportJson(opened: false),
        attendanceReportJson(students: []),
        {...attendanceReportJson(), 'cancelled': true},
      ]) {
        expect(TeacherAttendanceReport.fromJson(json).attendanceRate, isNull);
      }
    },
  );
  test('unknown server status never silently becomes absence', () {
    expect(AttendanceStatus.parse('excused'), AttendanceStatus.unknown);
    expect(AttendanceStatus.parse(null), AttendanceStatus.unknown);
    final report = TeacherAttendanceReport.fromJson(
      attendanceReportJson(
        students: [
          {
            'student_id': 'one',
            'full_name': 'Test',
            'email': 'test@example.test',
            'status': 'excused',
          },
        ],
      ),
    );
    expect(report.attendanceRate, isNull);
  });
}
