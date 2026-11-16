import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uniserve_app/core/widgets/adaptive_time_picker.dart';
import 'package:uniserve_app/core/widgets/time_scrubber.dart';

void main() {
  Widget app(Widget child) => MaterialApp(
    home: Scaffold(body: Center(child: child)),
  );

  testWidgets('dragging the ruler changes the selected time', (tester) async {
    TimeOfDay? chosen;
    await tester.pumpWidget(
      app(
        TimeScrubber(
          initialTime: const TimeOfDay(hour: 9, minute: 0),
          minTime: const TimeOfDay(hour: 8, minute: 0),
          maxTime: const TimeOfDay(hour: 10, minute: 0),
          onChanged: (value) => chosen = value,
        ),
      ),
    );

    final ruler = find
        .descendant(
          of: find.byType(TimeScrubber),
          matching: find.byType(Container),
        )
        .last;
    final gesture = await tester.startGesture(tester.getCenter(ruler));
    await gesture.moveBy(const Offset(-15, 0));
    await gesture.moveBy(const Offset(-15, 0));
    await gesture.moveBy(const Offset(-15, 0));
    await gesture.moveBy(const Offset(-15, 0));
    await tester.pump(const Duration(milliseconds: 250));
    await gesture.up();
    await tester.pumpAndSettle();

    expect(chosen, const TimeOfDay(hour: 9, minute: 15));
    expect(find.text('9:15'), findsOneWidget);
  });

  testWidgets('keyboard and hour buttons clamp to the allowed range', (
    tester,
  ) async {
    TimeOfDay? chosen;
    await tester.pumpWidget(
      app(
        TimeScrubber(
          initialTime: const TimeOfDay(hour: 9, minute: 0),
          minTime: const TimeOfDay(hour: 8, minute: 0),
          maxTime: const TimeOfDay(hour: 10, minute: 0),
          onChanged: (value) => chosen = value,
        ),
      ),
    );

    await tester.tap(find.byTooltip('One hour later'));
    await tester.pumpAndSettle();
    expect(chosen, const TimeOfDay(hour: 10, minute: 0));
    expect(
      tester
          .widget<IconButton>(
            find.ancestor(
              of: find.byIcon(Icons.add_rounded),
              matching: find.byType(IconButton),
            ),
          )
          .onPressed,
      isNull,
    );

    await tester.tap(
      find
          .descendant(
            of: find.byType(TimeScrubber),
            matching: find.byType(Container),
          )
          .last,
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle();
    expect(chosen, const TimeOfDay(hour: 9, minute: 55));
  });

  testWidgets('dialog cancels without selection and confirms a bounded time', (
    tester,
  ) async {
    TimeOfDay? result;
    await tester.pumpWidget(
      app(
        Builder(
          builder: (context) {
            return TextButton(
              onPressed: () async {
                result = await showAdaptiveCampusTimePicker(
                  context: context,
                  initialTime: const TimeOfDay(hour: 21, minute: 0),
                  minTime: const TimeOfDay(hour: 8, minute: 0),
                  maxTime: const TimeOfDay(hour: 19, minute: 0),
                );
              },
              child: const Text('Open picker'),
            );
          },
        ),
      ),
    );

    await tester.tap(find.text('Open picker'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(result, isNull);

    await tester.tap(find.text('Open picker'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(result, const TimeOfDay(hour: 19, minute: 0));
  });
}
