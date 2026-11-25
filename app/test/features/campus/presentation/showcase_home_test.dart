import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uniserve_app/core/theme/app_theme.dart';
import 'package:uniserve_app/features/campus/presentation/showcase_home.dart';

void main() {
  final themes = <String, ThemeData>{
    'Light': AppTheme.light,
    'Dark': AppTheme.dark,
    'UniServe': AppTheme.uniserve,
    'Rose Gold': AppTheme.roseGold,
    'Clean': AppTheme.clean,
  };
  for (final theme in themes.entries) {
    for (final width in [320.0, 393.0]) {
      testWidgets('${theme.key} beta Home fits ${width.toInt()}dp', (
        tester,
      ) async {
        tester.view.physicalSize = Size(width, 850);
        tester.view.devicePixelRatio = 1;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });
        String? selected;
        await tester.pumpWidget(
          MaterialApp(
            theme: theme.value,
            home: Scaffold(
              body: ShowcaseHome(
                name: 'littleCat',
                isStudent: true,
                messageCount: 0,
                announcementCount: 0,
                avatar: const CircleAvatar(child: Text('LC')),
                logo: const SizedBox.square(dimension: 44),
                onOpenAccount: () {},
                onOpenServices: () {},
                onOpenMessages: () {},
                onAction: (kind) => selected = kind,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('No unread messages'), findsOneWidget);
        expect(find.text('Quick actions'), findsOneWidget);
        final firstY = tester.getTopLeft(find.text('Book a\nspace')).dy;
        final lastY = tester.getTopLeft(find.text('Messages')).dy;
        expect((lastY - firstY).abs() < 30, width == 393);
        await tester.tap(find.text('View schedule'));
        expect(selected, 'schedule');
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('showcase light follows touch and clears on release', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(393, 850);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.uniserve,
        home: Scaffold(
          body: ShowcaseHome(
            name: 'littleCat',
            isStudent: true,
            messageCount: 0,
            announcementCount: 0,
            avatar: const CircleAvatar(child: Text('LC')),
            logo: const SizedBox.square(dimension: 44),
            onOpenAccount: () {},
            onOpenServices: () {},
            onOpenMessages: () {},
            onAction: (_) {},
          ),
        ),
      ),
    );
    bool hasTouchLight() => tester
        .widgetList<CustomPaint>(find.byType(CustomPaint))
        .any(
          (paint) =>
              paint.painter?.runtimeType.toString() ==
                  '_MaterialLightPainter' &&
              (paint.painter as dynamic).spot != null,
        );
    expect(hasTouchLight(), isFalse);
    final finger = await tester.startGesture(
      tester.getCenter(find.text('No unread messages')),
    );
    await finger.moveBy(const Offset(12, 8));
    await tester.pump();
    expect(hasTouchLight(), isTrue);
    await finger.up();
    await tester.pump();
    expect(hasTouchLight(), isFalse);
    expect(tester.takeException(), isNull);
  });
}
