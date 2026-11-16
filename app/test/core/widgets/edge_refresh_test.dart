import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uniserve_app/core/widgets/edge_refresh.dart';

void main() {
  testWidgets('pulling either list edge refreshes once per gesture', (
    tester,
  ) async {
    var refreshes = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CampusEdgeRefresh(
            onRefresh: () async => refreshes++,
            child: ListView.builder(
              physics: const AlwaysScrollableScrollPhysics(),
              itemCount: 20,
              itemBuilder: (_, index) =>
                  SizedBox(height: 72, child: Text('Item $index')),
            ),
          ),
        ),
      ),
    );

    await tester.drag(find.byType(ListView), const Offset(0, 180));
    await tester.pumpAndSettle();
    expect(refreshes, 1);

    await tester.dragUntilVisible(
      find.text('Item 19'),
      find.byType(ListView),
      const Offset(0, -400),
    );
    await tester.drag(find.byType(ListView), const Offset(0, -180));
    await tester.pumpAndSettle();
    expect(refreshes, 2);
  });

  testWidgets('short reverse chat list can refresh from both edges', (
    tester,
  ) async {
    var refreshes = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CampusEdgeRefresh(
            onRefresh: () async => refreshes++,
            child: ListView(
              reverse: true,
              physics: const AlwaysScrollableScrollPhysics(),
              children: const [SizedBox(height: 72, child: Text('Message'))],
            ),
          ),
        ),
      ),
    );

    await tester.drag(find.byType(ListView), const Offset(0, -180));
    await tester.pumpAndSettle();
    expect(refreshes, 1);

    await tester.drag(find.byType(ListView), const Offset(0, 180));
    await tester.pumpAndSettle();
    expect(refreshes, 2);
  });
}
