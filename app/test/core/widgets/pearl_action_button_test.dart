import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uniserve_app/core/widgets/pearl_action_button.dart';

void main() {
  testWidgets('booking actions fit a narrow room row and respect disabled state', (
    tester,
  ) async {
    var browsed = 0;
    var booked = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 320,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  PearlActionButton(
                    label: 'Browse rooms',
                    icon: Icons.arrow_forward_rounded,
                    onPressed: () => browsed++,
                  ),
                  Row(
                    children: [
                      const Expanded(child: Text('Room A003 · Study Room')),
                      PearlActionButton(label: 'Book', onPressed: () => booked++),
                    ],
                  ),
                  const PearlActionButton(label: 'Book', onPressed: null),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Browse rooms'));
    await tester.tap(find.text('Book').first);
    await tester.tap(find.text('Book').last);
    expect(browsed, 1);
    expect(booked, 1);
    expect(tester.takeException(), isNull);
  });
}
