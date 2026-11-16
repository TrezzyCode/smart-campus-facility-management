import 'package:flutter_test/flutter_test.dart';
import 'package:uniserve_app/features/campus/data/messaging_repository.dart';

void main() {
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
