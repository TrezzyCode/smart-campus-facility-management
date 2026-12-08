import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uniserve_app/core/theme/app_theme.dart';
import 'package:uniserve_app/core/widgets/pearl_action_button.dart';
import 'package:uniserve_app/features/campus/data/campus_service_repository.dart';
import 'package:uniserve_app/features/campus/presentation/booking_workflow.dart';

class _Bookings extends CampusServiceRepository {
  _Bookings()
    : super(
        SupabaseClient(
          'https://example.test',
          'test',
          authOptions: const AuthClientOptions(autoRefreshToken: false),
        ),
      );
  int calls = 0;
  bool fail = false;
  bool failReload = false;
  bool cancelled = false;
  Completer<void>? pending;

  @override
  Future<List<CampusRoom>> rooms({String? block}) async => [];
  @override
  Future<List<CampusBooking>> bookingHistory() async {
    if (failReload) throw const CampusServiceFailure('Refresh unavailable');
    return [
      for (final id in ['future', 'started', 'cancelled'])
        CampusBooking(
          id: id,
          roomCode: id,
          roomName: 'Study room',
          block: 'Block A',
          startsAt: DateTime(2099, 1, 1, 10),
          endsAt: DateTime(2099, 1, 1, 11),
          status: id == 'cancelled' || (id == 'future' && cancelled)
              ? 'cancelled'
              : 'confirmed',
          canCancel: id == 'future' && !cancelled,
        ),
    ];
  }

  @override
  Future<void> cancelBooking(String bookingId) async {
    calls++;
    expect(bookingId, 'future');
    await pending?.future;
    if (fail) throw const CampusServiceFailure('Cancellation denied');
    cancelled = true;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    for (final font in [
      'Inter',
      'Inter_regular',
      'Newsreader',
      'Newsreader_regular',
      'MaterialIcons',
    ]) {
      final loader = FontLoader(font);
      loader.addFont(
        rootBundle.load(
          font == 'MaterialIcons'
              ? 'fonts/MaterialIcons-Regular.otf'
              : 'assets/fonts/${font.startsWith('Inter') ? 'Inter-Regular.ttf' : 'Newsreader-Regular.ttf'}',
        ),
      );
      await loader.load();
    }
  });
  Future<void> capture(WidgetTester tester, String name) async {
    if (!const bool.fromEnvironment('CAPTURE_BOOKING')) return;
    await tester.runAsync(() async {
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(const Key('booking-capture')),
      );
      final image = await boundary.toImage(pixelRatio: 2);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      await File('design/bug-review/booking-cancel-$name.png')
          .writeAsBytes(bytes!.buffer.asUint8List());
      image.dispose();
    });
  }

  for (final (name, theme) in [
    ('Light', AppTheme.light),
    ('Dark', AppTheme.dark),
    ('UniServe', AppTheme.uniserve),
  ]) {
    testWidgets(
      '$name: narrow large-text cancellation keeps history and retries safely',
      (tester) async {
        tester.view.physicalSize = const Size(320, 950);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final repo = _Bookings();
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              campusServiceRepositoryProvider.overrideWithValue(repo),
            ],
            child: RepaintBoundary(
              key: const Key('booking-capture'),
              child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: theme,
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context)
                      .copyWith(textScaler: const TextScaler.linear(1.5)),
                  child: child!,
                ),
                home: const Scaffold(
                  body: SingleChildScrollView(child: CampusBookingWorkflow()),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('My bookings'));
        await tester.pumpAndSettle();
        final cancel = find.byKey(const ValueKey('cancel-booking-future'));
        expect(cancel, findsOneWidget);
        expect(
          find.byKey(const ValueKey('cancel-booking-started')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('cancel-booking-cancelled')),
          findsNothing,
        );
        expect(tester.widget<PearlActionButton>(cancel).destructive, isTrue);
        await capture(tester, name);
        await tester.tap(cancel);
        await tester.pumpAndSettle();
        await capture(tester, '$name-confirm');
        await tester.tap(find.text('Keep booking'));
        await tester.pumpAndSettle();
        expect(repo.calls, 0);
        repo.fail = true;
        await tester.tap(cancel);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Cancel booking'));
        await tester.pumpAndSettle();
        expect(find.text('Cancellation denied'), findsOneWidget);
        expect(cancel, findsOneWidget);
        repo.fail = false;
        repo.pending = Completer<void>();
        await tester.ensureVisible(cancel);
        await tester.tap(cancel);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Cancel booking'));
        await tester.pump();
        expect(find.text('Cancelling…'), findsOneWidget);
        await tester.tap(find.text('Cancelling…'));
        expect(
          repo.calls,
          2,
          reason: 'Duplicate taps must not issue duplicate writes',
        );
        repo.failReload = true;
        repo.pending!.complete();
        await tester.pumpAndSettle();
        expect(
          cancel,
          findsNothing,
          reason: 'A failed refresh must not restore Cancel after success',
        );
        expect(find.textContaining('future · Study room'), findsOneWidget);
        expect(find.text('Refresh unavailable'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  test('RPC is owner-scoped, account-bound and emits booking updates even if badge refresh fails', () async {
    final paths = <String>[];
    final client = SupabaseClient(
      'https://example.test',
      'test',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((request) async {
        if (request.url.path == '/auth/v1/token') {
          final email = jsonDecode(request.body)['email'] as String;
          final id = email.split('@').first;
          String part(Object value) => base64Url
              .encode(utf8.encode(jsonEncode(value)))
              .replaceAll('=', '');
          return http.Response(
            jsonEncode({
              'access_token':
                  '${part({'alg': 'HS256'})}.${part({'sub': id, 'exp': 4102444800})}.test',
              'refresh_token': 'fake',
              'token_type': 'bearer',
              'expires_in': 3600,
              'user': {
                'id': id,
                'aud': 'authenticated',
                'email': email,
                'created_at': '2026-12-01T00:00:00Z',
                'app_metadata': {},
                'user_metadata': {},
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        paths.add(request.url.path.split('/').last);
        if (paths.last == 'get_my_room_booking_history') {
          return http.Response(
            jsonEncode([
              {
                'id': 'owned',
                'starts_at': '2099-01-01T02:00:00Z',
                'ends_at': '2099-01-01T03:00:00Z',
                'status': 'confirmed',
                'can_cancel': true,
                'campus_rooms': {
                  'block': 'Block A',
                  'code': 'A001',
                  'name': 'Seminar',
                },
              },
            ]),
            200,
            headers: {'content-type': 'application/json'},
            request: request,
          );
        }
        expect(paths.last, 'cancel_room_booking');
        expect(jsonDecode(request.body), {'target_booking_id': 'owned'});
        return http.Response('', 204, request: request);
      }),
    );
    addTearDown(client.dispose);
    await client.auth.signInWithPassword(
      email: 'a@example.test',
      password: 'fake',
    );
    var changed = 0;
    final repo = CampusServiceRepository(
      client,
      onBookingsChanged: () => changed++,
      onReadStateChanged: () async => throw StateError('badge offline'),
    );
    expect((await repo.bookingHistory()).single.canCancel, isTrue);
    await repo.cancelBooking('owned');
    expect(changed, 1);
    await client.auth.signInWithPassword(
      email: 'b@example.test',
      password: 'fake',
    );
    await expectLater(
      repo.cancelBooking('owned'),
      throwsA(isA<CampusServiceFailure>()),
    );
    await expectLater(
      repo.bookingHistory(),
      throwsA(isA<CampusServiceFailure>()),
    );
    expect(paths, ['get_my_room_booking_history', 'cancel_room_booking']);
  });
}
