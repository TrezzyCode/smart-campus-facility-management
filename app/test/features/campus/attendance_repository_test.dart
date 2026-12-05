import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uniserve_app/features/campus/data/campus_service_repository.dart';

import 'attendance_models_test.dart' show attendanceReportJson;

void main() {
  test('student scheduling conflict has actionable copy without revealing another course', () async {
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient(
        (request) async => http.Response(
          jsonEncode({
            'code': 'P0001',
            'message': 'Students already have a class during that time',
          }),
          400,
          request: request,
          headers: {'content-type': 'application/json'},
        ),
      ),
    );
    addTearDown(client.dispose);
    await expectLater(
      CampusServiceRepository(client).createSchedule(
        title: 'Design',
        roomId: 'A001',
        weekday: 1,
        startsAt: '09:00',
        endsAt: '10:00',
        studentIds: ['one', 'two'],
      ),
      throwsA(
        isA<CampusServiceFailure>().having(
          (e) => e.message,
          'generic student conflict',
          contains('selected students already have a class'),
        ),
      ),
    );
  });

  test('report uses scoped RPC and date-only selected day; preserves server states', () async {
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((request) async {
        expect(request.url.path, '/rest/v1/rpc/get_teacher_attendance_report');
        expect(jsonDecode(request.body), {
          'target_schedule_id': 'course-a',
          'target_date': '2026-12-05',
        });
        return http.Response(
          jsonEncode(attendanceReportJson()),
          200,
          headers: {'content-type': 'application/json'},
          request: request,
        );
      }),
    );
    addTearDown(client.dispose);
    final result = await CampusServiceRepository(client)
        .teacherAttendanceReport(
          scheduleId: 'course-a',
          date: DateTime(2026, 12, 5, 23, 59),
        );
    expect(result.attendanceRate, .5);
    expect(result.students.first.reportedIp, '192.168.1.15');
  });
  test('missing migration is reported instead of showing fabricated empty attendance', () async {
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient(
        (request) async => http.Response(
          jsonEncode({'code': 'PGRST202', 'message': 'RPC missing'}),
          404,
          headers: {'content-type': 'application/json'},
          request: request,
        ),
      ),
    );
    addTearDown(client.dispose);
    await expectLater(
      CampusServiceRepository(client).teacherAttendanceReport(
        scheduleId: 'course-a',
        date: DateTime(2026, 12, 5),
      ),
      throwsA(
        isA<CampusServiceFailure>().having(
          (e) => e.message,
          'migration hint',
          contains('025'),
        ),
      ),
    );
  });
  test(
    'student status uses v2 RPC and unavailable IP remains null on check-in',
    () async {
      final client = SupabaseClient(
        'https://example.supabase.co',
        'test',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
        httpClient: MockClient((request) async {
          if (request.url.path.endsWith('get_student_attendance_today_v2')) {
            return http.Response(
              jsonEncode([
                {
                  'schedule_id': 'course-a',
                  'title': 'Design',
                  'room_code': 'A001',
                  'room_name': 'Seminar',
                  'block': 'A',
                  'starts_at': '09:00',
                  'ends_at': '10:00',
                  'attended': false,
                  'status': 'pending',
                  'location': 'Frozen original room',
                },
              ]),
              200,
              request: request,
            );
          }
          expect(jsonDecode(request.body), {
            'session_code': '000123',
            'student_device_name': 'Test device',
            'student_local_ip': null,
          });
          return http.Response(
            jsonEncode([
              {'location': 'Test room', 'schedule_label': 'Design'},
            ]),
            200,
            request: request,
          );
        }),
      );
      addTearDown(client.dispose);
      final repo = CampusServiceRepository(client);
      expect(
        (await repo.attendanceToday()).single.status,
        AttendanceStatus.pending,
      );
      expect(
        (await repo.attendanceToday()).single.locationLabel,
        'Frozen original room',
      );
      await repo.checkInAttendance(
        code: ' 000123 ',
        deviceName: 'Test device',
        localIp: 'Unavailable',
      );
    },
  );
}
