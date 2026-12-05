import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uniserve_app/core/widgets/card_tilt_surface.dart';

void main() {
  testWidgets(
    'tilt preserves tight card width for intrinsically narrow children',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 353,
              child: CardTiltSurface(
                child: SizedBox(
                  key: ValueKey('narrow_content'),
                  width: 180,
                  height: 120,
                ),
              ),
            ),
          ),
        ),
      );
      expect(
        tester.getSize(find.byKey(const ValueKey('narrow_content'))).width,
        353,
      );
      final touch = await tester.startGesture(const Offset(30, 30));
      await tester.pumpAndSettle();
      expect(
        tester.getSize(find.byKey(const ValueKey('narrow_content'))).width,
        353,
      );
      await touch.up();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  const transformKey = ValueKey('card_tilt_transform');
  Matrix4 matrix(WidgetTester tester) =>
      tester.widget<Transform>(find.byKey(transformKey)).transform;
  Widget card({
    VoidCallback? onTap,
    bool reduced = false,
    bool scroll = false,
  }) {
    final surface = CardTiltSurface(
      child: Material(
        child: InkWell(
          onTap: onTap,
          child: const SizedBox(
            width: 280,
            height: 160,
            child: Text('Room A001'),
          ),
        ),
      ),
    );
    return MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: reduced),
        child: Scaffold(
          body: scroll
              ? ListView(children: [surface, const SizedBox(height: 1400)])
              : Center(child: SizedBox(width: 280, child: surface)),
        ),
      ),
    );
  }

  testWidgets(
    'touch rotates in perspective, follows position and returns flat; tap survives',
    (tester) async {
      var taps = 0;
      await tester.pumpWidget(card(onTap: () => taps++));
      final start =
          tester.getTopLeft(find.byType(CardTiltSurface)) +
          const Offset(25, 25);
      final touch = await tester.startGesture(start);
      await tester.pumpAndSettle();
      final initial = matrix(tester).entry(0, 2);
      expect(initial.abs(), greaterThan(.01));
      await touch.moveBy(const Offset(180, 0));
      await tester.pumpAndSettle();
      expect(matrix(tester).entry(0, 2), isNot(closeTo(initial, .001)));
      await touch.up();
      await tester.pumpAndSettle();
      expect(matrix(tester).entry(0, 2), closeTo(0, .00001));
      expect(matrix(tester).entry(1, 2), closeTo(0, .00001));
      await tester.tap(find.text('Room A001'));
      await tester.pumpAndSettle();
      expect(taps, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('mouse hover tilts and leaving resets the card', (tester) async {
    await tester.pumpWidget(card());
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(
      tester.getTopLeft(find.byType(CardTiltSurface)) + const Offset(25, 25),
    );
    await tester.pumpAndSettle();
    expect(matrix(tester).entry(0, 2).abs(), greaterThan(.01));
    await mouse.moveTo(Offset.zero);
    await tester.pumpAndSettle();
    expect(matrix(tester).entry(0, 2), closeTo(0, .00001));
    await mouse.removePointer();
  });

  testWidgets('vertical drag scrolls without firing the card action', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(card(scroll: true, onTap: () => taps++));
    await tester.dragFrom(const Offset(80, 100), const Offset(0, -90));
    await tester.pumpAndSettle();
    expect(
      tester.state<ScrollableState>(find.byType(Scrollable)).position.pixels,
      greaterThan(0),
    );
    expect(taps, 0);
    expect(matrix(tester).entry(0, 2), closeTo(0, .00001));
    expect(tester.takeException(), isNull);
  });

  testWidgets('reduced motion skips tilt while preserving actions', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(card(reduced: true, onTap: () => taps++));
    expect(find.byKey(transformKey), findsNothing);
    await tester.tap(find.text('Room A001'));
    await tester.pumpAndSettle();
    expect(taps, 1);
  });
}
