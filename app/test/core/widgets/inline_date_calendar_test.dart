import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uniserve_app/core/theme/app_theme.dart';
import 'package:uniserve_app/core/widgets/inline_date_calendar.dart';

void main() {
  testWidgets('inline booking calendar limits dates and supports keyboard', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    var selected = DateTime(2026, 11, 16);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => InlineDateCalendar(
              value: selected,
              firstDate: DateTime(2026, 11, 16),
              lastDate: DateTime(2026, 12, 16),
              onChanged: (value) => setState(() => selected = value),
            ),
          ),
        ),
      ),
    );

    expect(find.text('November 2026'), findsOneWidget);
    await tester.tap(find.text('15'));
    await tester.pump();
    expect(selected, DateTime(2026, 11, 16));

    await tester.tap(find.text('16'));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(selected, DateTime(2026, 11, 17));

    await tester.tap(find.byTooltip('Next month'));
    await tester.pump();
    expect(find.text('December 2026'), findsOneWidget);
    await tester.tap(find.text('17'));
    await tester.pump();
    expect(selected, DateTime(2026, 11, 17));
    expect(tester.takeException(), isNull);
  });

  testWidgets('calendar fits a short landscape screen with large text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(700, 320);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: Scaffold(
          body: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.8)),
            child: SingleChildScrollView(
              child: InlineDateCalendar(
                value: DateTime(2026, 11, 16),
                firstDate: DateTime(2026, 11, 16),
                lastDate: DateTime(2026, 12, 16),
                onChanged: (_) {},
              ),
            ),
          ),
        ),
      ),
    );
    expect(find.text('November 2026'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
