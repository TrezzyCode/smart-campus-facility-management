import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uniserve_app/core/theme/app_theme.dart';
import 'package:uniserve_app/features/campus/data/messaging_repository.dart';
import 'package:uniserve_app/features/campus/presentation/chat_contact_picker.dart';

void main() {
  testWidgets(
    'compact chat picker switches one contact and keeps unread counts',
    (tester) async {
      tester.view.physicalSize = const Size(320, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const contacts = [
        ChatContact(
          id: 'adam',
          fullName: 'Adam Marsh',
          email: 'adam@example.edu',
          role: 'staff',
          unreadCount: 2,
        ),
        ChatContact(
          id: 'priya',
          fullName: 'Priya Raman',
          email: 'priya@example.edu',
          role: 'staff',
        ),
      ];
      ChatContact? selected;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 240,
                child: StatefulBuilder(
                  builder: (context, setState) => ChatContactPicker(
                    contacts: contacts,
                    selected: selected,
                    label: 'Select staff account',
                    avatarUrl: (_) => null,
                    compact: true,
                    onSelected: (contact) => setState(() => selected = contact),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Select staff account'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('chat-contact-adam')), findsOneWidget);
      expect(find.text('2'), findsOneWidget);
      await tester.tap(find.text('Adam Marsh'));
      await tester.pumpAndSettle();
      expect(selected?.id, 'adam');

      await tester.tap(find.text('Adam Marsh'));
      await tester.pumpAndSettle();
      final adamRow = find.byKey(const ValueKey('chat-contact-adam'));
      expect(
        find.descendant(of: adamRow, matching: find.byIcon(Icons.check)),
        findsOneWidget,
      );
      await tester.tap(find.text('Priya Raman'));
      await tester.pumpAndSettle();
      expect(selected?.id, 'priya');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('full picker keeps long contact details inside a phone width', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const contact = ChatContact(
      id: 'long-name',
      fullName: 'Alexandria Very Long Campus Account Name',
      email: 'alexandria.very.long.campus.account@example.edu',
      role: 'student',
      unreadCount: 128,
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 280,
              child: ChatContactPicker(
                contacts: const [contact],
                selected: contact,
                label: 'Select student',
                avatarUrl: (_) => null,
                onSelected: (_) {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('99+'));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('chat-contact-long-name')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
}
