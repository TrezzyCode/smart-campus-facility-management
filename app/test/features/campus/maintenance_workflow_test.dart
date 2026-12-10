import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uniserve_app/features/campus/data/campus_service_repository.dart';
import 'package:uniserve_app/features/campus/presentation/maintenance_workflow.dart';

class Reports extends CampusServiceRepository {
  Reports()
    : super(
        SupabaseClient(
          'https://example.test',
          'test',
          authOptions: const AuthClientOptions(autoRefreshToken: false),
        ),
      );
  bool deleted = false, fail = false, failRead = false;
  int deletes = 0, edits = 0;
  Completer<void>? pending;
  String location = 'Block A · Laboratory';
  @override
  Future<List<MaintenanceRequestItem>> maintenanceRequests() async {
    if (failRead) throw const CampusServiceFailure('Could not refresh reports');
    return [
      if (!deleted)
        MaintenanceRequestItem(
          id: 'own',
          location: location,
          description: 'Broken light',
          photoPath: null,
          status: 'submitted',
          createdAt: DateTime(2026),
        ),
      MaintenanceRequestItem(
        id: 'handled',
        location: 'Library',
        description: 'Repair in progress',
        photoPath: null,
        status: 'progress',
        createdAt: DateTime(2026),
      ),
    ];
  }

  @override
  Future<void> deleteMaintenanceRequest(String id) async {
    deletes++;
    await pending?.future;
    if (fail) throw const CampusServiceFailure('Deletion denied');
    deleted = true;
  }

  @override
  Future<void> updateMaintenanceRequest({
    required String id,
    required String location,
    required String description,
    String? photoPath,
  }) async {
    edits++;
    if (fail) throw const CampusServiceFailure('Save unavailable');
    this.location = location;
  }
}

Widget page(Reports repo, {bool staff = false}) => ProviderScope(
  overrides: [campusServiceRepositoryProvider.overrideWithValue(repo)],
  child: MaterialApp(
    home: Scaffold(
      body: SingleChildScrollView(
        child: CampusMaintenanceWorkflow(isStaff: staff),
      ),
    ),
  ),
);

void main() {
  testWidgets(
    'delete confirms, guards duplicates, keeps success if refresh fails',
    (tester) async {
      final repo = Reports();
      await tester.pumpWidget(page(repo));
      await tester.pumpAndSettle();
      expect(
        find.byTooltip('Report actions'),
        findsOneWidget,
        reason: 'Handled reports must not expose delete/edit',
      );
      await tester.ensureVisible(find.byTooltip('Report actions'));
      await tester.tap(find.byTooltip('Report actions'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(repo.deletes, 0);
      repo.pending = Completer<void>();
      await tester.tap(find.byTooltip('Report actions'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await tester.pumpAndSettle();
      expect(repo.deletes, 1);
      expect(find.byTooltip('Report actions'), findsNothing);
      repo.failRead = true;
      repo.pending!.complete();
      await tester.pumpAndSettle();
      expect(find.text('Block A · Laboratory'), findsNothing);
      expect(find.text('Maintenance report deleted.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'edit preserves entered data on failure and safely closes on retry',
    (tester) async {
      final repo = Reports()..fail = true;
      await tester.pumpWidget(page(repo));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byTooltip('Report actions'));
      await tester.tap(find.byTooltip('Report actions'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      final details = find.widgetWithText(TextField, 'Exact location').last;
      await tester.enterText(details, 'Updated laboratory');
      await tester.tap(find.text('Save changes'));
      await tester.pumpAndSettle();
      expect(find.text('Save unavailable'), findsOneWidget);
      expect(find.text('Updated laboratory'), findsOneWidget);
      repo.fail = false;
      await tester.tap(find.text('Save changes'));
      await tester.pumpAndSettle();
      expect(repo.edits, 2);
      expect(find.text('Edit report'), findsNothing);
      expect(find.text('Block A · Updated laboratory'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('Staff read errors are visible outside the Student form', (
    tester,
  ) async {
    final repo = Reports()..failRead = true;
    await tester.pumpWidget(page(repo, staff: true));
    await tester.pumpAndSettle();
    expect(find.text('Could not refresh reports'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
