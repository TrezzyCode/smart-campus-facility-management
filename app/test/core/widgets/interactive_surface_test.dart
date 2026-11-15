import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uniserve_app/core/theme/app_tokens.dart';
import 'package:uniserve_app/core/widgets/interactive_surface.dart';

void main() {
  testWidgets('touch moves spotlight and releases it without blocking scroll', (
    tester,
  ) async {
    final darkTheme = ThemeData.dark();
    await tester.pumpWidget(
      MaterialApp(
        theme: darkTheme.copyWith(
          extensions: [AppSemanticTokens.dark(darkTheme.colorScheme)],
        ),
        home: Scaffold(
          body: ListView(
            children: [
              const SizedBox(height: 100),
              InteractiveSurface(
                spotlight: true,
                child: const SizedBox(height: 300, child: Text('Card')),
              ),
              const SizedBox(height: 1200),
            ],
          ),
        ),
      ),
    );

    final surface = find.byType(InteractiveSurface);
    final opacity = find.descendant(
      of: surface,
      matching: find.byType(AnimatedOpacity),
    );
    expect(tester.widget<AnimatedOpacity>(opacity).opacity, 0);

    final start = tester.getTopLeft(surface) + const Offset(40, 220);
    final touch = await tester.startGesture(start);
    await touch.moveBy(const Offset(120, 0));
    await tester.pumpAndSettle();
    expect(tester.widget<AnimatedOpacity>(opacity).opacity, 1);

    final spotlight = tester
        .widgetList<DecoratedBox>(
          find.descendant(of: surface, matching: find.byType(DecoratedBox)),
        )
        .firstWhere(
          (box) =>
              box.decoration is BoxDecoration &&
              (box.decoration as BoxDecoration).gradient is RadialGradient,
        );
    final center =
        (spotlight.decoration as BoxDecoration).gradient as RadialGradient;
    expect(center.center, isNot(Alignment.center));

    await touch.moveBy(const Offset(0, -160));
    await tester.pumpAndSettle();
    expect(
      tester.state<ScrollableState>(find.byType(Scrollable)).position.pixels,
      greaterThan(0),
    );

    await touch.up();
    await tester.pumpAndSettle();
    expect(tester.widget<AnimatedOpacity>(opacity).opacity, 0);
  });
}
