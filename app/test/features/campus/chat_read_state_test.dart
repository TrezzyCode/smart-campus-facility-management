import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uniserve_app/features/authentication/domain/campus_profile.dart';
import 'package:uniserve_app/features/campus/data/messaging_repository.dart';
import 'package:uniserve_app/features/campus/presentation/chat_contact_picker.dart';
import 'package:uniserve_app/features/campus/presentation/messaging_workflow.dart';

void main() {
  for (final role in CampusAccountRole.values) {
    testWidgets(
      '${role.name}: only loaded active chat is read; failed write retries',
      (tester) async {
        final repository = _Messaging();
        addTearDown(() async {
          await tester.pumpWidget(const SizedBox());
          repository.close();
        });
        var active = false;
        late StateSetter update;
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              messagingRepositoryProvider.overrideWithValue(repository),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: StatefulBuilder(
                  builder: (context, setState) {
                    update = setState;
                    return CampusMessagingWorkflow(
                      profile: CampusProfile(
                        id: 'reader',
                        email: 'reader@test.local',
                        fullName: 'Reader',
                        role: role,
                        isActive: true,
                      ),
                      active: active,
                    );
                  },
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        final direct = role == CampusAccountRole.staff;
        if (direct) {
          tester
              .widget<ChatContactPicker>(find.byType(ChatContactPicker))
              .onSelected(_Messaging.contact);
          await tester.pump();
          await tester.pump();
        }
        final notices = [
          notice('visible', direct: direct),
          notice('not-loaded', direct: direct),
          notice('other-topic', direct: true, topic: 'unrelated'),
        ];
        repository.notices.add(notices);
        repository.messages.add([message('visible')]);
        await tester.pumpAndSettle();
        expect(
          repository.reads,
          isEmpty,
          reason: 'IndexedStack hidden page must not read',
        );
        repository.fail = true;
        update(() => active = true);
        await tester.pumpAndSettle();
        expect(
          repository.reads,
          isEmpty,
          reason: 'Failure must not fake a confirmed read',
        );
        repository.fail = false;
        repository.notices.add(notices);
        await tester.pumpAndSettle();
        expect(repository.reads, [
          {'visible'},
        ]);
        // The failed/confirmed notification refresh must not resubscribe message
        // streams and flash an old loading state on every badge update.
        expect(repository.messageSubscriptions, 1);
        update(() => active = false);
        repository.messages.add([message('visible'), message('not-loaded')]);
        await tester.pumpAndSettle();
        expect(repository.reads.length, 1);
        update(() => active = true);
        await tester.pumpAndSettle();
        expect(repository.reads.last, {'not-loaded'});
        expect(
          repository.reads.expand((ids) => ids),
          isNot(contains('other-topic')),
        );
        await tester.pumpWidget(const SizedBox());
        await tester.pumpAndSettle();
      },
    );
  }
}

AppNotification notice(
  String id, {
  required bool direct,
  String topic = 'current',
}) => AppNotification(
  id: id,
  entityId: id,
  kind: direct ? 'direct_message' : 'community_message',
  title: 'Sender',
  body: 'Message',
  isRead: false,
  createdAt: DateTime(2026),
  conversationId: direct ? topic : null,
);

ChatMessage message(String id) => ChatMessage(
  id: id,
  senderId: 'sender',
  senderName: 'Sender',
  body: 'A message',
  createdAt: DateTime(2026),
  updatedAt: DateTime(2026),
);

class _Messaging extends MessagingRepository {
  _Messaging()
    : this._(
        SupabaseClient(
          'https://example.supabase.co',
          'test',
          authOptions: const AuthClientOptions(autoRefreshToken: false),
        ),
      );
  _Messaging._(this.client) : super(client) {
    messages.onListen = () => messageSubscriptions++;
  }
  final SupabaseClient client;
  bool direct = false;
  static const contact = ChatContact(
    id: 'sender',
    fullName: 'Sender',
    email: 'sender@test.local',
    role: 'student',
  );
  final notices = StreamController<List<AppNotification>>.broadcast();
  final messages = StreamController<List<ChatMessage>>.broadcast();
  final reads = <Set<String>>[];
  bool fail = false;
  int messageSubscriptions = 0;
  @override
  String get currentUserId => 'reader';
  @override
  Stream<List<AppNotification>> notifications() => notices.stream;
  @override
  Stream<List<ChatMessage>> communityMessages() {
    return messages.stream;
  }

  @override
  Stream<List<ChatMessage>> directMessages(String conversationId) {
    direct = true;
    return messages.stream;
  }

  @override
  Stream<List<ChatReaction>> reactions({String? conversationId}) =>
      Stream.value([]);
  @override
  Future<Map<String, ChatSenderProfile>> visibleChatSenders(
    List<String> senderIds,
  ) async => {};
  @override
  Future<List<ChatContact>> contacts() async => [contact];
  @override
  Future<List<AiReviewDraft>> pendingAiReviews() async => [];
  @override
  Future<String> openConversation(String contactId) async => 'current';
  @override
  Future<String?> conversationSubject(String conversationId) async =>
      'Current topic';
  @override
  TypingSession typingSession(String topic) => _Typing();
  @override
  Future<void> markVisibleNotificationsRead(Set<String> ids) async {
    if (fail) throw const MessagingFailure('offline');
    reads.add(ids.toSet());
    // Acknowledge echo: the authoritative feed no longer contains these IDs.
    notices.add(
      [
        notice('not-loaded', direct: direct),
        notice('other-topic', direct: true, topic: 'unrelated'),
      ].where((n) => !reads.any((ids) => ids.contains(n.id))).toList(),
    );
  }

  void close() {
    unawaited(notices.close());
    unawaited(messages.close());
    dispose();
    unawaited(client.dispose());
  }
}

class _Typing implements TypingSession {
  @override
  String get userId => 'reader';
  @override
  Stream<String?> get remoteTyping => const Stream.empty();
  @override
  Future<void> send({required String name, required bool typing}) async {}
  @override
  Future<void> dispose() async {}
}
