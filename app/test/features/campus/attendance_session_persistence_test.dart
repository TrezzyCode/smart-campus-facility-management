import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uniserve_app/core/theme/app_theme.dart';
import 'package:uniserve_app/features/campus/data/campus_service_repository.dart';
import 'package:uniserve_app/features/campus/presentation/teacher_attendance_code_panel.dart';

const course = CampusSchedule(
  id: 'course',
  title: 'Design',
  roomId: 'room',
  roomCode: 'A001',
  roomName: 'Seminar',
  block: 'A',
  weekday: 6,
  startsAt: '09:00',
  endsAt: '10:00',
  teacherName: 'Teacher',
  createdBy: 'owner',
  canManage: true,
);
AttendanceSessionResult session(String code) => AttendanceSessionResult(
  id: 'session-$code',
  code: code,
  location: 'Original room',
  schedule: 'Design',
  scheduleId: 'course',
  expiresAt: DateTime.utc(2026, 12, 5, 2),
  serverNow: DateTime.utc(2026, 12, 5, 1),
);

class Repo extends CampusServiceRepository {
  Repo()
    : super(
        SupabaseClient(
          'https://example.test',
          'test',
          authOptions: const AuthClientOptions(autoRefreshToken: false),
        ),
      );
  AttendanceSessionResult? saved = session('000123');
  int creates = 0, rotates = 0, reads = 0, ends = 0;
  bool failRead = false;
  Completer<AttendanceSessionResult>? pendingCreate;
  Completer<List<AttendanceSessionResult>>? pendingRead;
  @override
  Future<List<CampusSchedule>> schedules() async => [course];
  @override
  Future<List<AttendanceSessionResult>> activeAttendanceSessions() async {
    reads++;
    if (failRead) throw const CampusServiceFailure('Test offline');
    return pendingRead?.future ?? Future.value(saved == null ? [] : [saved!]);
  }

  @override
  Future<AttendanceSessionResult> createAttendanceSession({
    required String scheduleId,
  }) async {
    creates++;
    return pendingCreate?.future ?? (saved ??= session('000123'));
  }

  @override
  Future<AttendanceSessionResult> rotateAttendanceSession(
    String scheduleId,
  ) async {
    rotates++;
    return saved = session('456789');
  }

  @override
  Future<void> endAttendanceSession(String id) async {
    ends++;
    saved = null;
  }
}

void main() {
  Future<void> mount(
    WidgetTester tester,
    Repo repo, {
    double width = 430,
    double scale = 1,
    Key? key,
  }) async {
    tester.view.physicalSize = Size(width, 1100);
    tester.view.devicePixelRatio = 1;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [campusServiceRepositoryProvider.overrideWithValue(repo)],
        child: MaterialApp(
          theme: AppTheme.dark,
          home: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(scale)),
            child: Scaffold(
              body: SingleChildScrollView(
                child: TeacherAttendanceCodePanel(key: key),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
  }

  testWidgets(
    'remount restores exact persisted QR; refresh reads and New code alone rotates',
    (tester) async {
      final repo = Repo();
      await mount(tester, repo, key: const ValueKey('first'));
      expect(find.text('000123'), findsOneWidget);
      expect(
        tester.widget<QrImageView>(find.byType(QrImageView)).semanticsLabel,
        'Attendance code 000123',
      );
      expect(repo.creates, 0);
      await mount(tester, repo, key: const ValueKey('reopened'));
      expect(find.text('000123'), findsOneWidget);
      await tester.tap(find.byTooltip('Refresh attendance code'));
      await tester.pump();
      await tester.pump();
      expect(find.text('000123'), findsOneWidget);
      expect(repo.rotates, 0);
      expect(repo.creates, 0);
      await tester.tap(find.text('New code'));
      await tester.pump();
      await tester.pump();
      expect(find.text('456789'), findsOneWidget);
      expect(repo.rotates, 1);
      await tester.tap(find.text('End session'));
      await tester.pump();
      await tester.pump();
      expect(find.byType(QrImageView), findsNothing);
      expect(repo.ends, 1);
      await tester.pumpWidget(const SizedBox());
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    },
  );
  testWidgets(
    'resume reconciles server end and offline retry never creates or rotates code',
    (tester) async {
      final repo = Repo();
      await mount(tester, repo);
      repo.failRead = true;
      await tester.tap(find.byTooltip('Refresh attendance code'));
      await tester.pump();
      await tester.pump();
      expect(find.text('Test offline'), findsOneWidget);
      expect(find.byType(QrImageView), findsNothing);
      expect(repo.creates, 0);
      repo.failRead = false;
      await tester.tap(find.text('Retry loading active code'));
      await tester.pump();
      await tester.pump();
      expect(find.text('000123'), findsOneWidget);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      repo.saved = null;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      await tester.pump();
      expect(find.byType(QrImageView), findsNothing);
      expect(repo.rotates, 0);
      await tester.pumpWidget(const SizedBox());
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    },
  );
  testWidgets(
    'double Generate submits once and preserves server-provided code',
    (tester) async {
      final repo = Repo()..saved = null;
      await mount(tester, repo);
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Design ·').last);
      await tester.pump();
      await tester.pumpAndSettle();
      repo.pendingCreate = Completer<AttendanceSessionResult>();
      await tester.tap(find.text('Generate attendance code'));
      await tester.pump();
      final buttons = tester.widgetList<FilledButton>(
        find.byType(FilledButton),
      );
      expect(buttons.every((b) => b.onPressed == null), isTrue);
      expect(repo.creates, 1);
      repo.saved = session('000123');
      repo.pendingCreate!.complete(repo.saved);
      await tester.pump();
      await tester.pump();
      expect(find.text('000123'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    },
  );
  testWidgets('narrow large text QR panel has no overflow', (tester) async {
    await mount(tester, Repo(), width: 320, scale: 2);
    await tester.drag(
      find.byType(SingleChildScrollView),
      const Offset(0, -700),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}
