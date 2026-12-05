import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uniserve_app/core/theme/app_theme.dart';
import 'package:uniserve_app/features/campus/presentation/journal_layout.dart';

void main() {
  test('Journal theme can be enabled without altering the original theme', () {
    final original = AppTheme.light;
    final journal = AppTheme.withJournal(original, enabled: true);
    expect(journal.colorScheme.surface, AppTheme.light.colorScheme.surface);
    expect(journal.colorScheme.primary, AppTheme.light.colorScheme.primary);
    expect(AppTheme.withJournal(original, enabled: false), same(original));
    expect(
      AppTheme.withJournal(AppTheme.light, enabled: true).colorScheme.primary,
      AppTheme.light.colorScheme.primary,
    );
  });

  testWidgets('Journal Home uses live empty state and keeps schedule action', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var opened = '';
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.withJournal(AppTheme.light, enabled: true),
          home: Scaffold(
            body: JournalHome(
              name: 'Alex',
              isStudent: true,
              messageCount: 0,
              announcementCount: 0,
              logo: const Icon(Icons.school),
              avatar: const Icon(Icons.person),
              onOpenAccount: () {},
              onOpenServices: () {},
              onOpenMessages: () {},
              onAction: (kind) => opened = kind,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('No classes ahead'), findsOneWidget);
    expect(find.textContaining('Nothing scheduled today'), findsOneWidget);
    await tester.tap(find.textContaining('View schedule').first);
    expect(opened, 'schedule');
  });

  testWidgets('Journal Services filters actions and opens the selected flow', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var opened = '';
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.withJournal(AppTheme.light, enabled: true),
        home: Scaffold(
          body: JournalServices(
            items: [
              JournalServiceItem(
                title: 'Book a space',
                description: 'Rooms and availability',
                kind: 'booking',
                icon: Icons.meeting_room_outlined,
                onTap: () => opened = 'booking',
              ),
              JournalServiceItem(
                title: 'Messages',
                description: 'Community and staff',
                kind: 'messages',
                icon: Icons.chat_outlined,
                onTap: () => opened = 'messages',
              ),
            ],
          ),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), 'room');
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('Book a space'), findsOneWidget);
    expect(find.text('Messages'), findsNothing);
    await tester.tap(find.text('Book a space'));
    expect(opened, 'booking');
  });
}
