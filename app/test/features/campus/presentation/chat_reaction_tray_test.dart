import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uniserve_app/features/campus/data/messaging_repository.dart';
import 'package:uniserve_app/features/campus/presentation/messaging_workflow.dart';

void main() {
  for (final (width, wraps) in [(240.0, true), (310.0, false)]) {
    testWidgets('reaction picker keeps 48dp targets at ${width.toInt()}dp', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: width,
                child: ChatReactionTray(
                  reactions: const [
                    ChatReaction(
                      messageId: 'message',
                      userId: 'student',
                      emoji: '👍',
                    ),
                  ],
                  currentUserId: 'student',
                  onReactionSelected: (_) async {},
                ),
              ),
            ),
          ),
        ),
      );

      expect(
        tester.getSize(find.byTooltip('Add reaction')).width,
        greaterThanOrEqualTo(48),
      );
      expect(
        tester.getSize(find.byType(ActionChip)).height,
        greaterThanOrEqualTo(48),
      );
      await tester.tap(find.byTooltip('Add reaction'));
      await tester.pumpAndSettle();
      final emojiTargets = find.byType(InkWell);
      expect(emojiTargets, findsNWidgets(6));
      for (final target in emojiTargets.evaluate()) {
        final size = tester.getSize(
          find.byElementPredicate((element) => element == target),
        );
        expect(size.width, greaterThanOrEqualTo(48));
        expect(size.height, greaterThanOrEqualTo(48));
      }
      final firstY = tester.getTopLeft(find.text('👍')).dy;
      final fourthY = tester.getTopLeft(find.text('😮')).dy;
      if (wraps) {
        expect(fourthY, greaterThan(firstY));
      } else {
        expect(fourthY, firstY);
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('touch slide can select a reaction on the second row', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    String? selected;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 240,
              child: ChatReactionTray(
                reactions: const [],
                currentUserId: 'student',
                onReactionSelected: (emoji) async => selected = emoji,
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byTooltip('Add reaction'));
    await tester.pumpAndSettle();
    final gesture = await tester.startGesture(
      tester.getCenter(find.text('👍')),
    );
    await tester.pump(const Duration(milliseconds: 600));
    await gesture.moveTo(tester.getCenter(find.text('😮')));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();

    expect(selected, '😮');
    expect(tester.takeException(), isNull);
  });
}
