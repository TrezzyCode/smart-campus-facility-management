import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uniserve_app/features/campus/data/campus_service_repository.dart';
import 'package:uniserve_app/features/campus/presentation/announcement_workflow.dart';

void main() {
  test('read receipt clears only matching notification records; failed writes can retry', () async {
    const userId = '00000000-0000-0000-0000-000000000001';
    var receipts = 0;
    var failRead = false;
    var versionMatches = true;
    var reconciled = 0;
    String encode(Object json) =>
        base64Url.encode(utf8.encode(jsonEncode(json))).replaceAll('=', '');
    final token =
        '${encode({'alg': 'HS256', 'typ': 'JWT'})}.${encode({'sub': userId, 'exp': 4102444800})}.signature';
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((request) async {
        if (request.url.path == '/auth/v1/token') {
          return http.Response(
            jsonEncode({
              'access_token': token,
              'refresh_token': 'fake-refresh',
              'token_type': 'bearer',
              'expires_in': 3600,
              'user': {
                'id': userId,
                'aud': 'authenticated',
                'email': 'reader@example.test',
                'app_metadata': {},
                'user_metadata': {},
                'created_at': '2026-12-01T00:00:00Z',
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
            request: request,
          );
        }
        if (request.url.path.endsWith('/rpc/mark_announcement_version_read')) {
          expect(
            jsonDecode(request.body)['target_announcement_id'],
            'announcement-a',
          );
          receipts++;
          return http.Response(
            failRead
                ? '{"message":"offline","code":"TEST"}'
                : jsonEncode(versionMatches),
            failRead ? 500 : 200,
            request: request,
            headers: {'content-type': 'application/json'},
          );
        }
        throw StateError('Unexpected request: ${request.url.path}');
      }),
    );
    addTearDown(client.dispose);
    await client.auth.signInWithPassword(
      email: 'reader@example.test',
      password: 'fake-password',
    );
    final repository = CampusServiceRepository(
      client,
      onReadStateChanged: () async {
        reconciled++;
      },
    );
    await repository.markAnnouncementRead('announcement-a');
    expect(reconciled, 1);
    failRead = true;
    await expectLater(
      repository.markAnnouncementRead('announcement-a'),
      throwsA(isA<CampusServiceFailure>()),
    );
    expect(reconciled, 1);
    failRead = false;
    versionMatches = false;
    await expectLater(
      repository.markAnnouncementRead(
        'announcement-a',
        expectedVersion: DateTime.utc(2026, 12, 1),
      ),
      throwsA(isA<CampusServiceFailure>()),
    );
    expect(reconciled, 1);
    versionMatches = true;
    await repository.markAnnouncementRead('announcement-a');
    expect(receipts, 4);
    expect(reconciled, 2);
  });

  testWidgets(
    'opening full announcement marks that item; failure remains visible and retry works',
    (tester) async {
      final repository = _Announcements()..fail = true;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            campusServiceRepositoryProvider.overrideWithValue(repository),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: CampusAnnouncementsWorkflow(isStaff: false),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      // Displaying the directory does not read every announcement.
      expect(repository.reads, isEmpty);
      await tester.tap(find.text('Announcement A'));
      await tester.pumpAndSettle();
      expect(repository.reads, ['a']);
      expect(
        find.text('Could not save read status. Try again.'),
        findsOneWidget,
      );
      expect(find.text('Done'), findsNothing);
      repository.fail = false;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(repository.reads, ['a', 'a']);
      expect(find.text('Done'), findsOneWidget);
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.text('Announcement B'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'stale announcement modal can close and reload the corrected version',
    (tester) async {
      final repository = _Announcements()..changed = true;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            campusServiceRepositoryProvider.overrideWithValue(repository),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: CampusAnnouncementsWorkflow(isStaff: false),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Announcement A'));
      await tester.pumpAndSettle();
      expect(find.text('Close and refresh'), findsOneWidget);
      expect(find.text('Done'), findsNothing);
      await tester.tap(find.text('Close and refresh'));
      await tester.pumpAndSettle();
      expect(repository.reads, ['a']);
      expect(find.text('Announcement A (updated)'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}

class _Announcements extends CampusServiceRepository {
  _Announcements()
    : super(
        SupabaseClient(
          'https://example.supabase.co',
          'test',
          authOptions: const AuthClientOptions(autoRefreshToken: false),
        ),
      );
  final reads = <String>[];
  bool fail = false;
  bool changed = false;
  List<CampusAnnouncement> get items => ['a', 'b']
      .map(
        (id) => CampusAnnouncement(
          id: id,
          title:
              'Announcement ${id.toUpperCase()}${changed && reads.isNotEmpty ? ' (updated)' : ''}',
          message: 'Campus update for students.',
          priority: 'important',
          publishedAt: DateTime(2026, 12, 1),
          updatedAt: DateTime(2026, 12, 1),
        ),
      )
      .toList();
  @override
  Future<List<CampusAnnouncement>> announcements() async => items;
  @override
  Stream<List<CampusAnnouncement>> watchAnnouncements() => Stream.value(items);
  @override
  Future<void> markAnnouncementRead(
    String id, {
    DateTime? expectedVersion,
  }) async {
    reads.add(id);
    if (changed) throw const AnnouncementVersionChanged();
    if (fail) throw const CampusServiceFailure('offline');
  }
}
