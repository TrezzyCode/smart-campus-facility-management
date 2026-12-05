import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uniserve_app/features/campus/data/campus_service_repository.dart';

import 'attendance_models_test.dart' show attendanceReportJson;

void main() {
  test(
    'recover and rotate are separate RPCs and preserve leading-zero QR payload',
    () async {
      final paths = <String>[];
      final client = SupabaseClient(
        'https://example.test',
        'test',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
        httpClient: MockClient((request) async {
          paths.add(request.url.path.split('/').last);
          final row = {
            'id': 'session',
            'schedule_id': 'class',
            'code': '000123',
            'location': 'Frozen room',
            'schedule_label': 'Design',
            'expires_at': '2026-12-05T02:00:00Z',
            'server_now': '2026-12-05T01:00:00Z',
          };
          if (paths.last == 'rotate_attendance_session') {
            expect(jsonDecode(request.body), {'target_schedule_id': 'class'});
          }
          return http.Response(
            jsonEncode(
              paths.last == 'get_active_attendance_sessions' ? [row] : row,
            ),
            200,
            headers: {'content-type': 'application/json'},
            request: request,
          );
        }),
      );
      addTearDown(client.dispose);
      final repo = CampusServiceRepository(client);
      final recovered = await repo.activeAttendanceSessions();
      expect(recovered.single.code, '000123');
      expect(recovered.single.scheduleId, 'class');
      expect(
        recovered.single.expiresAt
            .difference(recovered.single.serverNow!)
            .inMinutes,
        60,
      );
      await repo.rotateAttendanceSession('class');
      expect(paths, [
        'get_active_attendance_sessions',
        'rotate_attendance_session',
      ]);
    },
  );
  test('correction RPC sends fixed class date and parses effective status without fake scan evidence', () async {
    final client = SupabaseClient(
      'https://example.test',
      'test',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((request) async {
        expect(request.url.path, endsWith('set_student_attendance_status'));
        expect(jsonDecode(request.body), {
          'target_schedule_id': 'class',
          'target_date': '2026-12-05',
          'target_student_id': 'student',
          'next_status': 'attended',
          'adjustment_note': 'Verified in class',
        });
        final report = attendanceReportJson(
          students: [
            {
              'student_id': 'student',
              'full_name': 'Student',
              'email': 's@example.test',
              'status': 'attended',
              'manual_status': 'attended',
              'adjusted_at': '2026-12-05T03:00:00Z',
              'adjusted_by_name': 'Teacher',
              'adjustment_note': 'Verified in class',
            },
          ],
        )..['can_adjust'] = true;
        return http.Response(
          jsonEncode(report),
          200,
          headers: {'content-type': 'application/json'},
          request: request,
        );
      }),
    );
    addTearDown(client.dispose);
    final report = await CampusServiceRepository(client)
        .setStudentAttendanceStatus(
          scheduleId: 'class',
          date: DateTime(2026, 12, 5, 23, 59),
          studentId: 'student',
          status: 'attended',
          note: '  Verified in class  ',
        );
    expect(report.canAdjust, isTrue);
    expect(report.attendanceRate, 1);
    expect(report.students.single.reportedIp, isNull);
    expect(report.students.single.checkedInAt, isNull);
    expect(report.students.single.manualStatus, 'attended');
  });
  test(
    'missing 030 fails explicitly instead of returning empty active sessions',
    () async {
      final client = SupabaseClient(
        'https://example.test',
        'test',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
        httpClient: MockClient(
          (request) async => http.Response(
            jsonEncode({'code': 'PGRST202', 'message': 'Missing function'}),
            404,
            headers: {'content-type': 'application/json'},
            request: request,
          ),
        ),
      );
      addTearDown(client.dispose);
      await expectLater(
        CampusServiceRepository(client).activeAttendanceSessions(),
        throwsA(
          isA<CampusServiceFailure>().having(
            (e) => e.message,
            'migration',
            contains('030'),
          ),
        ),
      );
    },
  );
}
