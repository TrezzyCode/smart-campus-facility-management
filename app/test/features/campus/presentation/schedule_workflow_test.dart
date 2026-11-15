import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uniserve_app/core/theme/app_theme.dart';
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
          const ProviderScope(
            child: MaterialApp(
              home: Scaffold(
                body: Padding(
                  padding: EdgeInsets.all(18),
                  child: CampusScheduleWorkflow(isStaff: false),
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        expect(find.byType(SingleChildScrollView), findsNothing);
        final segmentRows = find.byType(SegmentedButton<int>);
        expect(segmentRows, width == 320 ? findsNWidgets(2) : findsOneWidget);
        for (final row in tester.widgetList<SegmentedButton<int>>(
          segmentRows,
        )) {
          expect(
            tester.getSize(find.byWidget(row)).height,
            greaterThanOrEqualTo(48),
          );
        }
        for (final day in ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun']) {
          expect(find.text(day), findsOneWidget);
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
        expect(find.text('Sunday'), findsOneWidget);

        await tester.tap(find.byType(FilterChip));
        await tester.pump();
        expect(
          tester.widget<FilterChip>(find.byType(FilterChip)).selected,
          isTrue,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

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
