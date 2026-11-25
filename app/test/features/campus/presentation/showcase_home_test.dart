import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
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
        if (width == 393) {
          expect((lastY - firstY).abs(), lessThan(30));
        } else {
          expect(lastY - firstY, greaterThan(70));
        }
        final titleBounds = tester.getRect(find.text('No unread messages'));
        final artworkBounds = tester.getRect(find.byType(ColorFiltered).last);
        expect(artworkBounds.right, greaterThan(titleBounds.right));
        final greetingBounds = tester.getRect(find.text('Hi, littleCat'));
        final campusBounds = tester.getRect(find.byType(ColorFiltered).first);
        expect(greetingBounds.right, lessThan(campusBounds.right));
        if (width == 393) {
          expect(
            tester.getTopLeft(find.text('More services')).dy,
            lessThan(740),
          );
        }
        await tester.tap(find.text('View schedule').first);
        expect(selected, 'schedule');
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets(
    'today cards swipe, select by dots, and open their destinations',
    (tester) async {
      tester.view.physicalSize = const Size(393, 850);
      tester.view.devicePixelRatio = 1;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
      String? selected;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.uniserve,
          home: Scaffold(
            body: ShowcaseHome(
              name: 'littleCat',
              isStudent: true,
              messageCount: 0,
              announcementCount: 2,
              avatar: const CircleAvatar(child: Text('LC')),
              logo: const SizedBox.square(dimension: 44),
              onOpenAccount: () {},
              onOpenServices: () {},
              onOpenMessages: () => selected = 'messages',
              onAction: (kind) => selected = kind,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('2 new announcements'), findsOneWidget);
      await tester.drag(find.text('No unread messages'), const Offset(-220, 0));
      await tester.pumpAndSettle();
      expect(find.text('Your schedule'), findsOneWidget);
      await tester.tap(find.text('View schedule'));
      expect(selected, 'schedule');
      await tester.drag(find.text('Your schedule'), const Offset(-220, 0));
      await tester.pumpAndSettle();
      expect(find.text('2 campus updates'), findsOneWidget);
      await tester.tap(find.text('View updates'));
      expect(selected, 'announcements');
      await tester.tap(find.bySemanticsLabel('Show card 1 of 3'));
      await tester.pumpAndSettle();
      expect(find.text('No unread messages'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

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

  testWidgets('art remains transparent and card glint changes pixels', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(393, 850);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    final captureKey = GlobalKey();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.uniserve,
        home: RepaintBoundary(
          key: captureKey,
          child: Scaffold(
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
      ),
    );
    await tester.pumpAndSettle();

    Future<List<int>> pixelAt(Offset point) async => (await tester.runAsync(
      () async {
        final boundary =
            captureKey.currentContext!.findRenderObject()!
                as RenderRepaintBoundary;
        final image = await boundary.toImage(pixelRatio: 1);
        final bytes = (await image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        ))!;
        final offset = (point.dy.round() * image.width + point.dx.round()) * 4;
        final rgba = List<int>.generate(
          4,
          (index) => bytes.getUint8(offset + index),
        );
        image.dispose();
        return rgba;
      },
    ))!;

    final art = find.byType(ColorFiltered).first;
    final artTopLeft = tester.getTopLeft(art);
    final inside = await pixelAt(artTopLeft + const Offset(4, 4));
    final outside = await pixelAt(artTopLeft + const Offset(4, -4));
    for (var channel = 0; channel < 3; channel++) {
      expect((inside[channel] - outside[channel]).abs(), lessThan(24));
    }

    final card = find
        .ancestor(
          of: find.text('No unread messages'),
          matching: find.byWidgetPredicate(
            (widget) => widget.runtimeType.toString() == '_ShowcaseSurface',
          ),
        )
        .first;
    final cardTopLeft = tester.getTopLeft(card);
    final cardSize = tester.getSize(card);
    final point = cardTopLeft + Offset(cardSize.width - 48, 44);
    final before = await pixelAt(point);
    final finger = await tester.startGesture(point);
    await tester.pump();
    final during = await pixelAt(point);
    expect(
      List<int>.generate(
        3,
        (i) => (during[i] - before[i]).abs(),
      ).reduce((a, b) => a + b),
      greaterThan(12),
    );
    await finger.up();
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
