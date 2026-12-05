import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uniserve_app/core/theme/app_theme.dart';
import 'package:uniserve_app/core/theme/app_tokens.dart';
import 'package:uniserve_app/core/theme/atelier_palette.dart';
import 'package:uniserve_app/features/campus/presentation/atelier_layout.dart';
import 'package:uniserve_app/features/campus/presentation/atelier_motion.dart';
import 'package:uniserve_app/features/campus/presentation/journal_layout.dart';

void main() {
  test('Atelier action and category colours retain readable contrast', () {
    double contrast(Color a, Color b) {
      final first = a.computeLuminance();
      final second = b.computeLuminance();
      return first > second
          ? (first + .05) / (second + .05)
          : (second + .05) / (first + .05);
    }

    for (final background in [
      AtelierPalette.action,
      AtelierPalette.actionLight,
      AtelierPalette.actionShade,
    ]) {
      expect(
        contrast(AtelierPalette.onAction, background),
        greaterThanOrEqualTo(4.5),
      );
    }
    for (final kind in ['booking', 'attendance', 'maintenance', 'schedule']) {
      expect(AtelierPalette.serviceAccent(kind), AtelierPalette.accent);
      expect(
        contrast(AtelierPalette.serviceAccent(kind), AtelierPalette.surface),
        greaterThanOrEqualTo(4.5),
      );
    }
    for (final surface in [
      AtelierPalette.canvas,
      AtelierPalette.surface,
      AtelierPalette.raised,
      AtelierPalette.accentContainer,
      // Worst-case fully white shader pixel underneath the static scrim.
      Color.alphaBlend(AtelierPalette.atmosphereScrim, Colors.white),
    ]) {
      for (final foreground in [
        AtelierPalette.text,
        AtelierPalette.secondaryText,
        AtelierPalette.accent,
      ]) {
        expect(contrast(foreground, surface), greaterThanOrEqualTo(4.5));
      }
    }
    for (final background in [
      AtelierPalette.heroTop,
      AtelierPalette.heroMiddle,
      AtelierPalette.heroBottom,
    ]) {
      expect(
        contrast(AtelierPalette.heroText, background),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        contrast(AtelierPalette.heroSecondary, background),
        greaterThanOrEqualTo(4.5),
      );
    }
    expect(
      contrast(AtelierPalette.onHeroAction, AtelierPalette.heroAction),
      greaterThanOrEqualTo(4.5),
    );
  });

  test('legacy layout helpers preserve each selected appearance palette', () {
    for (final original in [AppTheme.uniserve, AppTheme.dark, AppTheme.light]) {
      final atelier = AppTheme.withAtelier(original, enabled: true);
      expect(atelier, same(original));
      expect(atelier.colorScheme.surface, original.colorScheme.surface);
      expect(atelier.colorScheme.primary, original.colorScheme.primary);
      expect(
        atelier.extension<AppSemanticTokens>()!.glassBorder,
        original.extension<AppSemanticTokens>()!.glassBorder,
      );
      expect(AppTheme.withAtelier(original, enabled: false), same(original));
      expect(AppTheme.withJournal(original, enabled: true), same(original));
      expect(
        AppTheme.withShowcaseEffects(original, enabled: true),
        same(original),
      );
    }
    expect(
      AppTheme.accountKey(AppTheme.atelierLayoutKey, 'one'),
      isNot(AppTheme.accountKey(AppTheme.atelierLayoutKey, 'two')),
    );
  });

  testWidgets('Narrow home keeps live empty state and schedule navigation', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    String? opened;
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.withAtelier(AppTheme.dark, enabled: true),
          home: Scaffold(
            body: AtelierHome(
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
    expect(find.text('No classes today'), findsOneWidget);
    expect(
      tester.getSize(find.byKey(const Key('atelier_day_hero'))).width,
      closeTo(280, .1),
    );
    await tester.tap(find.text('No classes today'));
    expect(opened, 'announcements');
    await tester.scrollUntilVisible(
      find.text('Report'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Report'));
    expect(opened, 'maintenance');
  });

  testWidgets('Service search retains the original action', (tester) async {
    tester.view.physicalSize = const Size(320, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    String? opened;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.withAtelier(AppTheme.dark, enabled: true),
        home: Scaffold(
          body: AtelierServices(
            items: [
              JournalServiceItem(
                title: 'Book a space',
                description: 'Find a room',
                kind: 'booking',
                icon: Icons.meeting_room_outlined,
                onTap: () => opened = 'booking',
              ),
              JournalServiceItem(
                title: 'Messages',
                description: 'Community',
                kind: 'messages',
                icon: Icons.forum_outlined,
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
    expect(find.text('Messages'), findsNothing);
    await tester.tap(find.text('Book a space'));
    expect(opened, 'booking');
  });

  testWidgets('Narrow large-text home keeps the hero and actions usable', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    String? opened;
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.withAtelier(AppTheme.dark, enabled: true),
          home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.6)),
            child: Scaffold(
              body: AtelierHome(
                name: 'Alexandra Very Long Name',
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
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('No classes today'));
    expect(opened, 'announcements');
    expect(tester.takeException(), isNull);
  });

  testWidgets('Touch reflection preserves the card action and reduced motion', (
    tester,
  ) async {
    var taps = 0;
    Widget card({required bool reduceMotion}) => MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: reduceMotion),
        child: Scaffold(
          body: Center(
            child: SizedBox(
              width: 240,
              height: 140,
              child: AtelierSpecularSurface(
                child: Material(
                  child: InkWell(
                    onTap: () => taps++,
                    child: const Center(child: Text('Open schedule')),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.pumpWidget(card(reduceMotion: false));
    final gesture = await tester.startGesture(
      tester.getCenter(find.text('Open schedule')),
    );
    await tester.pump(const Duration(milliseconds: 90));
    await gesture.moveBy(const Offset(20, 0));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();
    expect(taps, 0);
    await tester.tap(find.text('Open schedule'));
    await tester.pumpAndSettle();
    expect(taps, 1);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(card(reduceMotion: true));
    await tester.tap(find.text('Open schedule'));
    expect(taps, 2);
    expect(tester.takeException(), isNull);
  });
}
