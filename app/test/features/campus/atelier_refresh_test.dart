import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uniserve_app/core/widgets/edge_refresh.dart';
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
  bool stall = false;
  Completer<List<CampusSchedule>>? nextSchedules;
  int scheduleReads = 0;
  int bookingReads = 0;

  @override
  Future<List<CampusSchedule>> schedules() {
    scheduleReads++;
    return nextSchedules?.future ??
        (stall ? Completer<List<CampusSchedule>>().future : Future.value([]));
  }

  @override
  Future<List<CampusBooking>> myBookings() async {
    bookingReads++;
    return [];
  }
}

Widget _home(
  _Repository repository, {
  Future<void> Function()? onRefresh,
  int announcements = 0,
}) => ProviderScope(
  overrides: [campusServiceRepositoryProvider.overrideWithValue(repository)],
  child: MaterialApp(
    home: Scaffold(
      body: AtelierHome(
        name: 'Alex',
        isStudent: true,
        messageCount: 0,
        announcementCount: announcements,
        logo: const Icon(Icons.school),
        avatar: const Icon(Icons.person),
        onOpenAccount: () {},
        onOpenServices: () {},
        onOpenMessages: () {},
        onAction: (_) {},
        onRefresh: onRefresh,
      ),
    ),
  ),
);

void main() {
  testWidgets('booking mutations invalidate Home without pull-to-refresh', (
    tester,
  ) async {
    final repository = _Repository();
    await tester.pumpWidget(_home(repository));
    await tester.pumpAndSettle();
    expect(repository.bookingReads, 1);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(AtelierHome)),
    );
    container.read(bookingRevisionProvider.notifier).changed();
    await tester.pumpAndSettle();
    expect(repository.bookingReads, 2);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets(
    'refresh retains content, full-width hero and geometry on success and failure',
    (tester) async {
      tester.view.physicalSize = const Size(393, 950);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repository = _Repository();
      await tester.pumpWidget(_home(repository));
      await tester.pumpAndSettle();
      final hero = find.byKey(const Key('atelier_day_hero'));
      final before = tester.getRect(hero);
      expect(before.width, closeTo(353, .1));
      final actionsY = tester.getTopLeft(find.text('QUICK ACTIONS')).dy;
      repository.nextSchedules = Completer<List<CampusSchedule>>();
      final refresh = tester
          .widget<CampusEdgeRefresh>(find.byType(CampusEdgeRefresh))
          .onRefresh!;
      final pending = refresh();
      final duplicate = refresh();
      await tester.pump();
      expect(repository.scheduleReads, 2);
      expect(find.text('Preparing your day'), findsNothing);
      expect(find.text('No classes today'), findsOneWidget);
      expect(find.text('—'), findsNothing);
      expect(tester.getRect(hero), before);
      expect(tester.getTopLeft(find.text('QUICK ACTIONS')).dy, actionsY);
      repository.nextSchedules!.complete([]);
      await Future.wait([pending, duplicate]);
      await tester.pumpAndSettle();
      expect(tester.getRect(hero), before);
      repository.nextSchedules = Completer<List<CampusSchedule>>();
      final failed = expectLater(
        refresh(),
        throwsA(isA<CampusServiceFailure>()),
      );
      repository.nextSchedules!.completeError(StateError('offline'));
      await failed;
      await tester.pumpAndSettle();
      expect(find.text('No classes today'), findsOneWidget);
      expect(find.text('—'), findsNothing);
      expect(tester.getRect(hero), before);
      expect(tester.getTopLeft(find.text('QUICK ACTIONS')).dy, actionsY);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('announcement count is singular and included in the bell badge', (
    tester,
  ) async {
    await tester.pumpWidget(_home(_Repository(), announcements: 1));
    await tester.pumpAndSettle();
    expect(find.text('1 new announcement'), findsOneWidget);
    expect(find.byTooltip('Open announcements'), findsOneWidget);
    expect(tester.widget<Badge>(find.byType(Badge)).isLabelVisible, isTrue);
  });

  testWidgets('notification failure does not prevent refreshing day data', (
    tester,
  ) async {
    final repository = _Repository();
    await tester.pumpWidget(
      _home(
        repository,
        onRefresh: () async {
          throw TimeoutException('notifications');
        },
      ),
    );
    await tester.pumpAndSettle();
    final refresh = tester
        .widget<CampusEdgeRefresh>(find.byType(CampusEdgeRefresh))
        .onRefresh!;
    await expectLater(refresh(), throwsA(isA<TimeoutException>()));
    await tester.pumpAndSettle();
    expect(repository.scheduleReads, 2);
    expect(repository.bookingReads, 2);
    expect(find.text('No classes today'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'stalled schedules time out without blocking bookings; retry recovers',
    (tester) async {
      final repository = _Repository()..stall = true;
      await tester.pumpWidget(_home(repository));
      await tester.pump();
      expect(repository.bookingReads, 1);
      await tester.pump(const Duration(seconds: 13));
      await tester.pump();
      expect(find.text('Preparing your day'), findsNothing);
      expect(find.text('Schedule unavailable'), findsOneWidget);
      expect(find.text('Pull down to retry.'), findsOneWidget);
      repository.stall = false;
      await tester
          .widget<CampusEdgeRefresh>(find.byType(CampusEdgeRefresh))
          .onRefresh!();
      await tester.pumpAndSettle();
      expect(find.text('No classes today'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
