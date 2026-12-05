import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uniserve_app/core/backend/backend_providers.dart';
import 'package:uniserve_app/features/campus/data/messaging_repository.dart';

void main() {
  test(
    'bounded reads batch IDs and force server reconciliation without Realtime',
    () async {
      final fixture = _Server();
      addTearDown(fixture.client.dispose);
      await fixture.login('a');
      final repository = MessagingRepository(fixture.client);
      addTearDown(repository.dispose);
      await repository.markVisibleNotificationsRead(
        Set.from(List.generate(1201, (i) => '$i')),
      );
      expect(fixture.batches.map((batch) => batch.length), [500, 500, 201]);
      expect(fixture.fetches, 1);
      fixture.fail = true;
      await expectLater(
        repository.markVisibleNotificationsRead({'new'}),
        throwsA(isA<MessagingFailure>()),
      );
      expect(
        fixture.fetches,
        1,
        reason: 'Failed writes are never acknowledged locally',
      );
      fixture.fail = false;
      await repository.markVisibleNotificationsRead({'new'});
      expect(fixture.fetches, 2);
    },
  );

  test(
    'account switch rebuilds repository and rejects late old-account writes',
    () async {
      final fixture = _Server();
      addTearDown(fixture.client.dispose);
      await fixture.login('a');
      final container = ProviderContainer(
        overrides: [supabaseClientProvider.overrideWithValue(fixture.client)],
      );
      addTearDown(container.dispose);
      final before = container.read(messagingRepositoryProvider)!;
      await fixture.login('b');
      await Future<void>.delayed(Duration.zero);
      final after = container.read(messagingRepositoryProvider)!;
      expect(identical(before, after), isFalse);
      await expectLater(
        before.markVisibleNotificationsRead({'stale'}),
        throwsA(isA<MessagingFailure>()),
      );
      expect(fixture.batches, isEmpty);
      await after.markVisibleNotificationsRead({'current'});
      expect(fixture.batches, [
        ['current'],
      ]);
    },
  );

  test(
    'large unread set uses stable cursor instead of shifting offsets',
    () async {
      final fixture = _Server()..large = true;
      addTearDown(fixture.client.dispose);
      await fixture.login('a');
      final repository = MessagingRepository(fixture.client);
      addTearDown(repository.dispose);
      await repository.refreshNotifications();
      expect(fixture.fetches, 2);
      expect(fixture.cursors.first['before_id'], isNull);
      expect(fixture.cursors.last['before_id'], '999');
      expect(fixture.cursors.last['before_created_at'], '2026-12-01T00:00:00Z');
    },
  );
}

class _Server {
  _Server() {
    client = SupabaseClient(
      'https://example.supabase.co',
      'test',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((request) async {
        final body = jsonDecode(
          request.body.isEmpty ? '{}' : request.body,
        ) as Map<String, dynamic>;
        Object value = [];
        if (request.url.path == '/auth/v1/token') {
          final id = body['email'].toString().startsWith('b') ? 'b' : 'a';
          String part(Object json) => base64Url
              .encode(utf8.encode(jsonEncode(json)))
              .replaceAll('=', '');
          value = {
            'access_token':
                '${part({'alg': 'HS256', 'typ': 'JWT'})}.${part({'sub': id, 'exp': 4102444800})}.signature',
            'refresh_token': 'fake',
            'token_type': 'bearer',
            'expires_in': 3600,
            'user': {
              'id': id,
              'aud': 'authenticated',
              'email': '$id@test.local',
              'app_metadata': {},
              'user_metadata': {},
              'created_at': '2026-12-01T00:00:00Z',
            },
          };
        } else if (request.url.path.endsWith(
          '/mark_visible_chat_notifications_read',
        )) {
          if (fail) {
            return http.Response(
              '{"message":"offline","code":"TEST"}',
              500,
              headers: {'content-type': 'application/json'},
              request: request,
            );
          }
          batches.add(
            List<String>.from(body['target_notification_ids'] as List),
          );
          return http.Response('', 204, request: request);
        } else if (request.url.path.endsWith('/get_my_notifications')) {
          fetches++;
          cursors.add(body);
          value = large && body['before_id'] == null
              ? List.generate(
                  1000,
                  (i) => {
                    'id': '$i',
                    'entity_id': '$i',
                    'kind': 'community_message',
                    'title': 'Sender',
                    'body': 'Message',
                    'is_read': false,
                    'created_at': '2026-12-01T00:00:00Z',
                  },
                )
              : [];
        } else {
          throw StateError('Unexpected ${request.url.path}');
        }
        return http.Response(
          jsonEncode(value),
          200,
          headers: {'content-type': 'application/json'},
          request: request,
        );
      }),
    );
  }
  late final SupabaseClient client;
  final batches = <List<String>>[];
  final cursors = <Map<String, dynamic>>[];
  int fetches = 0;
  bool fail = false;
  bool large = false;
  Future<void> login(String id) => client.auth.signInWithPassword(
    email: '$id@test.local',
    password: 'fake-password',
  );
}
