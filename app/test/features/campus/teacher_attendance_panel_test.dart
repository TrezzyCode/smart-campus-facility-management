import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uniserve_app/core/theme/ink_paper_theme.dart';
import 'package:uniserve_app/features/campus/data/campus_service_repository.dart';
import 'package:uniserve_app/features/campus/presentation/teacher_attendance_panel.dart';

import 'attendance_models_test.dart' show attendanceReportJson;

CampusSchedule course(String id) => CampusSchedule(
  id: id,
  title: id == 'a' ? 'Software design' : 'Database systems',
  roomId: 'A001',
  roomCode: 'A001',
  roomName: 'Seminar',
  block: 'A',
  weekday: 6,
  startsAt: '09:00',
  endsAt: '10:00',
  teacherName: 'Test teacher',
  createdBy: 'teacher',
  canManage: true,
);

class AttendanceRepository extends CampusServiceRepository {
  AttendanceRepository()
    : super(
        SupabaseClient(
          'https://example.supabase.co',
          'test',
          authOptions: const AuthClientOptions(autoRefreshToken: false),
        ),
      );
  List<CampusSchedule> courses = [course('a'), course('b')];
  bool fail = false;
  int reads = 0;
  bool editable = false, failSave = false;
  TeacherAttendanceReport? corrected;
  String? savedStatus, savedStudent, savedCourse;
  int saves = 0;
  @override
  Future<TeacherAttendanceReport> setStudentAttendanceStatus({
    required String scheduleId,
    required DateTime date,
    required String studentId,
    required String status,
    String note = '',
  }) async {
    saves++;
    savedStatus = status;
    savedStudent = studentId;
    savedCourse = scheduleId;
    if (failSave) throw const CampusServiceFailure('Test denied');
    final json = attendanceReportJson(id: scheduleId)..['can_adjust'] = true;
    for (final row in json['students'] as List<Map<String, dynamic>>) {
      if (row['student_id'] == studentId) {
        row['status'] = status;
        row['manual_status'] = status;
        row['adjusted_by_name'] = 'Teacher';
        row['adjustment_note'] = note;
      }
    }
    return corrected = TeacherAttendanceReport.fromJson(json);
  }

  final waiting = <String, Completer<TeacherAttendanceReport>>{};
  @override
  Future<List<CampusSchedule>> teacherAttendanceCourses() async => courses;
  @override
  Future<TeacherAttendanceReport> teacherAttendanceReport({
    required String scheduleId,
    required DateTime date,
  }) {
    reads++;
    if (fail) throw const CampusServiceFailure('Test connection unavailable');
    if (corrected != null) return Future.value(corrected);
    return waiting[scheduleId]?.future ??
        Future.value(
          TeacherAttendanceReport.fromJson(
            attendanceReportJson(
              id: scheduleId,
              title: scheduleId == 'a' ? 'Software design' : 'Database systems',
            )..['can_adjust'] = editable,
          ),
        );
  }
}

Widget panel(AttendanceRepository repo, {double scale = 1}) => ProviderScope(
  overrides: [campusServiceRepositoryProvider.overrideWithValue(repo)],
  child: MaterialApp(
    theme: InkPaperTheme.data,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: TextScaler.linear(scale)),
      child: child!,
    ),
    home: RepaintBoundary(
      key: const Key('attendance_capture'),
      child: TeacherAttendancePanel(initialDate: DateTime(2026, 12, 5)),
    ),
  ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'owner correction updates summary and preserves original scan evidence',
    (tester) async {
      tester.view.physicalSize = const Size(430, 1300);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repo = AttendanceRepository()..editable = true;
      await tester.pumpWidget(panel(repo));
      await tester.pumpAndSettle();
      final button = find.byKey(const ValueKey('edit_attendance_one'));
      await tester.scrollUntilVisible(
        button,
        350,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(button);
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownButtonFormField<String>).last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Absent').last);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Reason (optional)'),
        'Teacher correction',
      );
      await tester.tap(find.text('Save status'));
      await tester.pumpAndSettle();
      expect(repo.savedStatus, 'absent');
      expect(repo.savedStudent, 'one');
      expect(repo.savedCourse, 'a');
      expect(repo.corrected!.attended, 0);
      expect(repo.corrected!.absent, 2);
      expect(repo.corrected!.students.first.reportedIp, '192.168.1.15');
      expect(find.textContaining('Manually set to Absent'), findsOneWidget);
      expect(find.text('Attendance status saved.'), findsOneWidget);
    },
  );
  testWidgets(
    'denied correction reports failure without inventing a changed status',
    (tester) async {
      tester.view.physicalSize = const Size(430, 1300);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repo = AttendanceRepository()
        ..editable = true
        ..failSave = true;
      await tester.pumpWidget(panel(repo));
      await tester.pumpAndSettle();
      final button = find.byKey(const ValueKey('edit_attendance_one'));
      await tester.scrollUntilVisible(
        button,
        350,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(button);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save status'));
      await tester.pumpAndSettle();
      expect(repo.saves, 1);
      expect(repo.corrected, isNull);
      expect(find.text('Attendance status saved.'), findsNothing);
      await tester.scrollUntilVisible(
        find.text('Test denied'),
        -350,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Test denied'), findsOneWidget);
    },
  );
  setUpAll(() async {
    final icons = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await icons.load();
    for (final font in [
      'Inter',
      'Inter_regular',
      'Newsreader',
      'Newsreader_regular',
    ]) {
      final loader = FontLoader(font)
        ..addFont(
          rootBundle.load(
            'assets/fonts/${font.startsWith('Inter') ? 'Inter-Regular.ttf' : 'Newsreader-Regular.ttf'}',
          ),
        );
      await loader.load();
    }
  });
  setUp(() => GoogleFonts.config.allowRuntimeFetching = false);
  testWidgets('empty course list is helpful and does not crash dropdown', (
    tester,
  ) async {
    final repo = AttendanceRepository()..courses = [];
    await tester.pumpWidget(panel(repo));
    await tester.pumpAndSettle();
    expect(find.textContaining('No classes yet.'), findsOneWidget);
    expect(repo.reads, 0);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'summary, IP and student statuses render; filters and search work',
    (tester) async {
      tester.view.physicalSize = const Size(430, 1250);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repo = AttendanceRepository();
      await tester.pumpWidget(panel(repo));
      await tester.pumpAndSettle();
      expect(find.text('50.0% attendance'), findsOneWidget);
      if (const bool.fromEnvironment('CAPTURE_ATTENDANCE')) {
        await tester.runAsync(() async {
          final boundary = tester.renderObject<RenderRepaintBoundary>(
            find.byKey(const Key('attendance_capture')),
          );
          final image = await boundary.toImage(pixelRatio: 2);
          final data = await image.toByteData(format: ui.ImageByteFormat.png);
          await File('design/bug-review/teacher-attendance.png')
              .writeAsBytes(data!.buffer.asUint8List());
          image.dispose();
        });
      }
      await tester.scrollUntilVisible(
        find.text('Alex Tan'),
        200,
        scrollable: find
            .descendant(
              of: find.byKey(const Key('attendance_list')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(find.text('Reported local IP · 192.168.1.15'), findsOneWidget);
      await tester.ensureVisible(find.text('Absent').first);
      await tester.tap(find.text('Absent').first);
      await tester.pumpAndSettle();
      expect(find.text('1 students shown'), findsOneWidget);
      await tester.ensureVisible(find.byType(TextField));
      await tester.enterText(find.byType(TextField), 'missing student');
      await tester.pump();
      expect(find.text('0 students shown'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('failed refresh retains data with stale warning then recovers', (
    tester,
  ) async {
    final repo = AttendanceRepository();
    await tester.pumpWidget(panel(repo));
    await tester.pumpAndSettle();
    repo.fail = true;
    await tester.tap(find.byTooltip('Refresh attendance'));
    await tester.pumpAndSettle();
    expect(find.text('50.0% attendance'), findsOneWidget);
    expect(
      find.textContaining('Showing previously loaded data'),
      findsOneWidget,
    );
    repo.fail = false;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('attendance_error')), findsNothing);
  });
  testWidgets(
    'late response for previous class cannot replace selected class',
    (tester) async {
      final repo = AttendanceRepository();
      repo.waiting['a'] = Completer<TeacherAttendanceReport>();
      await tester.pumpWidget(panel(repo));
      await tester.pump();
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('Database systems').last);
      await tester.pump();
      repo.waiting['a']!.complete(
        TeacherAttendanceReport.fromJson(
          attendanceReportJson(title: 'STALE CLASS'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('STALE CLASS'), findsNothing);
      expect(find.text('Database systems'), findsWidgets);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'student card supports long multilingual identity at 320px and large text',
    (tester) async {
      tester.view.physicalSize = const Size(320, 1100);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          theme: InkPaperTheme.data,
          home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(2)),
            child: Scaffold(
              body: SingleChildScrollView(
                child: AttendanceStudentCard(
                  student: AttendanceStudentRow(
                    id: 'one',
                    name: '很长的学生姓名 Student With An Extremely Long Full Name',
                    email: 'averylongstudentidentifierwithoutspaces@example.university.test',
                    status: AttendanceStatus.absent,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );
}
