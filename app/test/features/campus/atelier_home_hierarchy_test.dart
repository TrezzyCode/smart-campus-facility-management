import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uniserve_app/core/theme/app_theme.dart';
import 'package:uniserve_app/features/campus/data/campus_service_repository.dart';
import 'package:uniserve_app/features/campus/presentation/atelier_layout.dart';

class _Repository extends CampusServiceRepository {
  _Repository()
    : super(
        SupabaseClient(
          'https://example.supabase.co',
          'test',
          authOptions: const AuthClientOptions(autoRefreshToken: false),
        ),
      );
  List<CampusSchedule> classes = [];
  List<CampusBooking> bookings = [];
  bool failBookings = false;
  int reads = 0;
  @override
  Future<List<CampusSchedule>> schedules() async {
    reads++;
    return classes;
  }

  @override
  Future<List<CampusBooking>> myBookings() async {
    if (failBookings) throw StateError('offline');
    return bookings;
  }
}

CampusSchedule _class(
  String start,
  String end, {
  String title = 'Software Paradigm',
}) => CampusSchedule(
  id: start,
  title: title,
  roomId: 'room',
  roomCode: 'A001',
  roomName: 'Seminar Room',
  block: 'Block A',
  weekday: DateTime.tuesday,
  startsAt: start,
  endsAt: end,
  teacherName: 'Teacher',
  createdBy: 'teacher',
  canManage: false,
);

void main() {
  const fontPath = String.fromEnvironment('CAPTURE_FONT');
  setUpAll(() async {
    if (fontPath.isEmpty) return;
    final font = FontLoader('HomeReview');
    font.addFont(
      File(fontPath).readAsBytes().then((bytes) => ByteData.sublistView(bytes)),
    );
    await font.load();
    final icons = FontLoader('MaterialIcons');
    icons.addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await icons.load();
  });
  Future<void> mount(
    WidgetTester tester,
    _Repository repo, {
    DateTime Function()? clock,
    bool staff = false,
    double scale = 1,
    ValueChanged<String>? onAction,
    bool active = true,
  }) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [campusServiceRepositoryProvider.overrideWithValue(repo)],
        child: MaterialApp(
          theme: AppTheme.withAtelier(AppTheme.dark, enabled: true).copyWith(
            textTheme: AppTheme.dark.textTheme.apply(
              fontFamily: fontPath.isEmpty ? null : 'HomeReview',
            ),
          ),
          home: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(scale)),
            child: RepaintBoundary(
              key: const Key('home_capture'),
              child: Scaffold(
                body: AtelierHome(
                  name: 'littleCat.',
                  isStudent: !staff,
                  active: active,
                  clock: clock ?? () => DateTime(2026, 12, 1, 10),
                  messageCount: 2,
                  announcementCount: 1,
                  logo: const SizedBox(
                    width: 36,
                    height: 36,
                    child: Icon(Icons.school),
                  ),
                  avatar: const Icon(Icons.person),
                  onOpenAccount: () {},
                  onOpenServices: () {},
                  onOpenMessages: () => onAction?.call('messages'),
                  onAction: onAction ?? (_) {},
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  // Optional visual review fixtures, never production or live-backend demo data.
  Future<void> capture(WidgetTester tester, String name) async {
    if (!const bool.fromEnvironment('CAPTURE_HOME')) return;
    final boundary = tester.renderObject<RenderRepaintBoundary>(
      find.byKey(const Key('home_capture')),
    );
    await tester.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: 1);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      await File('design/bug-review/$name.png')
          .writeAsBytes(bytes!.buffer.asUint8List());
      image.dispose();
    });
  }

  testWidgets('empty day is compact, no duplicate zero stats or hero logo', (
    tester,
  ) async {
    String? opened;
    await mount(tester, _Repository(), onAction: (value) => opened = value);
    expect(find.text('Hi,\nLittle Cat'), findsOneWidget);
    expect(find.text('No classes today'), findsOneWidget);
    expect(find.text('0'), findsNothing);
    expect(find.text('At a glance'), findsNothing);
    expect(find.byType(AppBrandLogo), findsNothing);
    expect(
      tester.getSize(find.byKey(const Key('atelier_day_hero'))).height,
      // Ahem's deliberately square glyphs wrap more than the app's real font.
      lessThanOrEqualTo(fontPath.isEmpty ? 260 : 210),
    );
    await capture(tester, 'home-hierarchy-empty-fixture');
    await tester.tap(find.text('No classes today'));
    expect(opened, 'announcements');
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'next class shows time, location, countdown and a full-sized schedule action',
    (tester) async {
      final repo = _Repository()..classes = [_class('10:30', '11:30')];
      var now = DateTime(2026, 12, 1, 10);
      String? opened;
      await mount(
        tester,
        repo,
        clock: () => now,
        onAction: (value) => opened = value,
      );
      expect(find.text('Software Paradigm'), findsOneWidget);
      expect(find.text('Starts in 30 min'), findsOneWidget);
      expect(find.text('Block A · A001 · Seminar Room'), findsOneWidget);
      expect(find.text('1 class today'), findsOneWidget);
      expect(
        tester.getSize(find.byKey(const Key('atelier_day_cta'))).height,
        greaterThanOrEqualTo(48),
      );
      await capture(tester, 'home-hierarchy-class-fixture');
      await tester.tap(find.text('View schedule'));
      expect(opened, 'schedule');
      now = now.add(const Duration(minutes: 1));
      await tester.pump(const Duration(minutes: 1));
      expect(find.text('Starts in 29 min'), findsOneWidget);
      expect(
        repo.reads,
        1,
      ); // Clock changes cannot trigger another backend load.
      now = DateTime(2026, 12, 1, 10, 30);
      await tester.pump(const Duration(minutes: 1));
      expect(find.text('In progress'), findsOneWidget);
      now = DateTime(2026, 12, 1, 11, 30);
      await tester.pump(const Duration(minutes: 1));
      expect(find.text('Classes finished for today'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'a booking before the next class is actionable; cancelled bookings stay out',
    (tester) async {
      final repo = _Repository()
        ..classes = [_class('10:30', '11:30')]
        ..bookings = [
          CampusBooking(
            id: 'cancelled',
            roomCode: 'X001',
            roomName: 'Cancelled',
            block: 'Block X',
            startsAt: DateTime(2026, 12, 1, 9),
            endsAt: DateTime(2026, 12, 1, 11),
            status: 'cancelled',
          ),
          CampusBooking(
            id: 'booking',
            roomCode: 'B002',
            roomName: 'Study Room',
            block: 'Block B',
            startsAt: DateTime(2026, 12, 1, 10, 15),
            endsAt: DateTime(2026, 12, 1, 11),
            status: 'confirmed',
          ),
        ];
      String? opened;
      await mount(tester, repo, onAction: (value) => opened = value);
      expect(find.text('Room B002'), findsOneWidget);
      expect(find.text('Starts in 15 min'), findsOneWidget);
      expect(find.text('1 booking today'), findsOneWidget);
      await tester.tap(find.text('View booking'));
      expect(opened, 'booking');
    },
  );

  testWidgets(
    'partial failure preserves class metadata and never reports unknown counts as zero',
    (tester) async {
      final repo = _Repository()
        ..classes = [_class('09:00', '11:30')]
        ..failBookings = true;
      await mount(tester, repo);
      expect(find.text('Software Paradigm'), findsOneWidget);
      expect(find.text('In progress'), findsOneWidget);
      expect(find.text('Block A · A001 · Seminar Room'), findsOneWidget);
      expect(
        find.text('Some information could not update. Pull down to retry.'),
        findsOneWidget,
      );
      expect(find.text('0 bookings today'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'staff labels and class content reflow at large text without overflow',
    (tester) async {
      final repo = _Repository()
        ..classes = [
          _class(
            '10:30',
            '11:30',
            title: 'Software Engineering and Internationalisation 软件工程',
          ),
        ];
      await mount(tester, repo, staff: true, scale: 1.6);
      await capture(tester, 'home-hierarchy-large-text-fixture');
      await tester.scrollUntilVisible(
        find.text('Maintenance'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Attendance'), findsOneWidget);
      expect(find.text('Maintenance'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Maintenance')).dy,
        greaterThan(tester.getTopLeft(find.text('Attendance')).dy),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('an inactive home does not tick its clock or reload data', (
    tester,
  ) async {
    var reads = 0;
    final repo = _Repository()..classes = [_class('10:30', '11:30')];
    await mount(
      tester,
      repo,
      active: false,
      clock: () {
        reads++;
        return DateTime(2026, 12, 1, 10);
      },
    );
    final before = reads;
    await tester.pump(const Duration(minutes: 3));
    expect(reads, before);
    expect(repo.reads, 1);
  });
}
