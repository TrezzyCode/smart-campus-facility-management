import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uniserve_app/features/campus/data/messaging_repository.dart';
import 'package:uniserve_app/features/campus/presentation/campus_shell.dart';

void main() {
  testWidgets('overlay notification swipes away in both directions', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold()));
    final overlay = Overlay.of(tester.element(find.byType(Scaffold)));
    OverlayEntry? entry;
    var dismissals = 0;

    void showNotification(String id) {
      entry = OverlayEntry(
        builder: (_) => Center(
          child: SizedBox(
            width: 320,
            child: NotificationToast(
              notification: AppNotification(
                id: id,
                kind: 'direct_message',
                title: 'New message',
                body: 'Hello',
                entityId: id,
                isRead: false,
                createdAt: DateTime(2026),
              ),
              onOpen: () {},
              onDismiss: () {
                dismissals++;
                entry?.remove();
                entry?.dispose();
                entry = null;
              },
            ),
          ),
        ),
      );
      overlay.insert(entry!);
    }

    for (final delta in const [Offset(170, 0), Offset(-170, 0)]) {
      showNotification('message-$dismissals');
      await tester.pumpAndSettle();
      expect(find.byType(NotificationToast), findsOneWidget);

      await tester.drag(find.byType(NotificationToast), delta);
      await tester.pumpAndSettle();

      expect(find.byType(NotificationToast), findsNothing);
      expect(tester.takeException(), isNull);
    }
    expect(dismissals, 2);
  });
}
