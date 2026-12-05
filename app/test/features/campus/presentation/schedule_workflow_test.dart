import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uniserve_app/core/theme/app_theme.dart';
import 'package:uniserve_app/core/widgets/inline_date_calendar.dart';
import 'package:uniserve_app/features/campus/data/campus_service_repository.dart';
import 'package:uniserve_app/features/campus/presentation/schedule_workflow.dart';

void main() {
  for (final width in [320.0, 393.0]) {
    testWidgets(
      'all seven days and All days are reachable at ${width.toInt()}dp',
      (tester) async {
        tester.view.physicalSize = Size(width, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              home: Scaffold(
                body: ListView(
                  padding: const EdgeInsets.all(18),
                  children: const [CampusScheduleWorkflow(isStaff: false)],
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        expect(find.byType(SingleChildScrollView), findsNothing);
        for (final day in ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun']) {
          expect(find.text(day), findsOneWidget);
        }
        for (var day = 1; day <= 7; day++) {
          expect(
            tester.getSize(find.byKey(Key('schedule_day_$day'))).height,
            greaterThanOrEqualTo(48),
          );
        }
        final mondayY = tester.getTopLeft(find.text('Mon')).dy;
        final sundayY = tester.getTopLeft(find.text('Sun')).dy;
        if (width == 320) {
          expect(sundayY, greaterThan(mondayY));
        } else {
          expect(sundayY, mondayY);
        }

        await tester.tap(find.text('Sun'));
        await tester.pump();
        expect(find.byKey(const Key('schedule_day_7')), findsOneWidget);

        await tester.tap(find.byKey(const Key('schedule_next_week')));
        await tester.pump();
        expect(find.text('Mon'), findsOneWidget);
        expect(find.text('Sun'), findsOneWidget);

        await tester.tap(find.byType(FilterChip));
        await tester.pump();
        expect(
          tester.widget<FilterChip>(find.byType(FilterChip)).selected,
          isTrue,
        );

        await tester.tap(find.byKey(const Key('schedule_month_picker')));
        await tester.pumpAndSettle();
        expect(find.byType(InlineDateCalendar), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'private Staff timetable retains only own courses across event refreshes',
    (tester) async {
      final repo = _LiveScheduleRepository();
      addTearDown(repo.changes.close);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [campusServiceRepositoryProvider.overrideWithValue(repo)],
          child: MaterialApp(
            home: Scaffold(
              body: ListView(
                children: const [CampusScheduleWorkflow(isStaff: true)],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byType(FilterChip));
      await tester.pump();
      expect(find.text('Math'), findsOneWidget);
      expect(find.text('History'), findsNothing);
      expect(find.textContaining('Only classes you created'), findsOneWidget);
      expect(find.byTooltip('Class actions'), findsOneWidget);
      final before = repo.reads;
      repo.updated = true;
      repo.changes.add(null);
      repo.changes.add(null);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      expect(repo.reads, before + 1);
      expect(find.text('New own class'), findsOneWidget);
      expect(find.text('Teacher · Teacher B'), findsNothing);
      await tester.tap(find.byTooltip('Refresh schedule'));
      await tester.pumpAndSettle();
      expect(repo.reads, before + 2);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(repo.reads, before + 3);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      expect(repo.changes.hasListener, isFalse);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('All days groups the visible classes by weekday', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          campusServiceRepositoryProvider.overrideWithValue(
            _ScheduleRepository(),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(body: CampusScheduleWorkflow(isStaff: false)),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byType(FilterChip));
    await tester.pump();
    expect(find.text('Monday'), findsOneWidget);
    expect(find.text('Friday'), findsOneWidget);
    expect(find.text('Math'), findsOneWidget);
    expect(find.text('History'), findsOneWidget);

    await tester.tap(find.text('Fri'));
    await tester.pump();
    expect(find.text('History'), findsOneWidget);
    expect(find.text('Math'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'week navigation changes the selected date without losing class access',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            campusServiceRepositoryProvider.overrideWithValue(
              _ScheduleRepository(),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: Scaffold(
              body: ListView(
                children: const [CampusScheduleWorkflow(isStaff: false)],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final today = DateUtils.dateOnly(DateTime.now());
      final nextWeek = DateTime(today.year, today.month, today.day + 7);
      final localizations = MaterialLocalizations.of(
        tester.element(find.byType(CampusScheduleWorkflow)),
      );
      await tester.tap(find.byKey(const Key('schedule_next_week')));
      await tester.pump();
      expect(
        find.text(localizations.formatMediumDate(nextWeek)),
        findsOneWidget,
      );

      await tester.tap(find.byType(FilterChip));
      await tester.pump();
      expect(find.text('Math'), findsOneWidget);
      expect(find.text('History'), findsOneWidget);

      await tester.tap(find.byType(FilterChip));
      await tester.pump();
      await tester.tap(find.byKey(const Key('schedule_month_picker')));
      await tester.pumpAndSettle();
      expect(find.byType(InlineDateCalendar), findsOneWidget);

      final selectedDay = nextWeek.day == 1 ? 2 : 1;
      final selectedDate = DateTime(nextWeek.year, nextWeek.month, selectedDay);
      await tester.tap(
        find.descendant(
          of: find.byType(InlineDateCalendar),
          matching: find.text('$selectedDay'),
        ),
      );
      await tester.pump();
      expect(
        find.text(localizations.formatMediumDate(selectedDate)),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('schedule_month_picker')));
      await tester.pump();
      expect(find.byType(InlineDateCalendar), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}

class _ScheduleRepository extends CampusServiceRepository {
  _ScheduleRepository()
    : super(
        SupabaseClient(
          'https://example.supabase.co',
          'test-key',
          authOptions: const AuthClientOptions(autoRefreshToken: false),
        ),
      );

  @override
  Stream<void> watchScheduleChanges() => const Stream.empty();

  @override
  Future<List<CampusStudent>> students() async => const [];

  @override
  Future<List<CampusRoom>> rooms({String? block}) async => const [];

  @override
  Future<List<CampusSchedule>> schedules() async => const [
    CampusSchedule(
      id: 'monday',
      title: 'Math',
      roomId: 'a1',
      roomCode: 'A101',
      roomName: 'Classroom',
      block: 'A',
      weekday: 1,
      startsAt: '09:00',
      endsAt: '10:00',
      teacherName: 'Teacher A',
      createdBy: 'staff',
      canManage: false,
    ),
    CampusSchedule(
      id: 'friday',
      title: 'History',
      roomId: 'b1',
      roomCode: 'B101',
      roomName: 'Classroom',
      block: 'B',
      weekday: 5,
      startsAt: '11:00',
      endsAt: '12:00',
      teacherName: 'Teacher B',
      createdBy: 'staff',
      canManage: false,
    ),
  ];
}

class _LiveScheduleRepository extends _ScheduleRepository {
  // Reading the shared timetable must not depend on editor-only data.
  @override
  Future<List<CampusStudent>> students() async =>
      throw const CampusServiceFailure('Editor students unavailable');
  @override
  Future<List<CampusRoom>> rooms({String? block}) async =>
      throw const CampusServiceFailure('Editor rooms unavailable');
  final changes = StreamController<void>.broadcast();
  bool updated = false;
  int reads = 0;
  @override
  Stream<void> watchScheduleChanges() => changes.stream;
  @override
  Future<List<CampusSchedule>> schedules() async {
    reads++;
    final values = await super.schedules();
    return [
      for (final c in values.take(1))
        CampusSchedule(
          id: c.id,
          title: c.title,
          roomId: c.roomId,
          roomCode: c.roomCode,
          roomName: c.roomName,
          block: c.block,
          weekday: c.weekday,
          startsAt: c.startsAt,
          endsAt: c.endsAt,
          teacherName: c.teacherName,
          createdBy: 'staff-a',
          canManage: true,
        ),
      if (updated)
        const CampusSchedule(
          id: 'shared',
          title: 'New own class',
          roomId: 'a1',
          roomCode: 'A101',
          roomName: 'Seminar',
          block: 'A',
          weekday: 1,
          startsAt: '15:00',
          endsAt: '16:00',
          teacherName: 'Teacher A',
          createdBy: 'staff-a',
          canManage: true,
        ),
    ];
  }
}
