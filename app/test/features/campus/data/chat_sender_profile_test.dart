import 'package:flutter_test/flutter_test.dart';
import 'package:uniserve_app/features/campus/data/messaging_repository.dart';

void main() {
  test('chat history orders old messages before recent messages', () {
    ChatMessage message(String id, String createdAt) => ChatMessage.fromJson({
      'id': id,
      'sender_id': 'sender-1',
      'sender_name': 'Jie',
      'body': id,
      'created_at': createdAt,
      'updated_at': createdAt,
    });

    final recent = message('recent', '2026-11-24T14:19:00Z');
    final old = message('old', '2026-11-09T10:53:00Z');
    final sameTimeB = message('b', '2026-11-24T14:19:00Z');
    final sameTimeA = message('a', '2026-11-24T14:19:00Z');

    expect(
      chatMessagesOldestFirst([recent, sameTimeB, old, sameTimeA])
          .map((message) => message.id),
      ['old', 'a', 'b', 'recent'],
    );
  });

  test('historical chat uses current profile name with snapshot fallback', () {
    final message = ChatMessage.fromJson({
      'id': 'message-1',
      'sender_id': 'sender-1',
      'sender_name': 'test123',
      'body': 'Hello',
      'created_at': '2026-11-16T00:00:00Z',
      'updated_at': '2026-11-16T00:00:00Z',
    });

    expect(message.displaySenderName(const {}), 'test123');
    expect(
      message.displaySenderName({
        'sender-1': const ChatSenderProfile(fullName: 'hawai'),
      }),
      'hawai',
    );
    expect(
      message.displaySenderName({
        'sender-1': const ChatSenderProfile(fullName: ''),
      }),
      'test123',
    );
  });
}
