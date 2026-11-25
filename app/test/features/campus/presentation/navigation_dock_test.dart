import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uniserve_app/core/theme/app_theme.dart';
import 'package:uniserve_app/features/campus/presentation/campus_shell.dart';

void main() {
  testWidgets(
    'touch sweep magnifies icons and chooses the release destination',
    (tester) async {
      tester.view.physicalSize = const Size(393, 850);
      tester.view.devicePixelRatio = 1;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
      await tester.pumpWidget(
        MaterialApp(theme: AppTheme.uniserve, home: const _DockTestHost()),
      );

      final student = find.byKey(const Key('dock-icon-Student'));
      final staff = find.byKey(const Key('dock-icon-Staff'));
      final gesture = await tester.startGesture(
        tester.getCenter(student),
        kind: PointerDeviceKind.touch,
      );
      await tester.pump();
      expect(_scaleFor(tester, student), greaterThan(1));
      expect(_pillScale(tester, 'Student'), greaterThan(1));

      await gesture.moveTo(tester.getCenter(staff));
      await tester.pump();
      expect(_scaleFor(tester, staff), greaterThan(1));
      expect(_pillScale(tester, 'Staff'), greaterThan(1));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(_scaleFor(tester, staff), 1);
      expect(find.text('Selected Staff'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('ordinary tap still selects its tab', (tester) async {
    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.clean, home: const _DockTestHost()),
    );
    await tester.tap(find.byKey(const Key('dock-icon-Student')));
    await tester.pumpAndSettle();
    expect(find.text('Selected Student'), findsOneWidget);
  });

  testWidgets('mouse hover responds and reduced motion keeps icons still', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.uniserve, home: const _DockTestHost()),
    );
    final student = find.byKey(const Key('dock-icon-Student'));
    final home = find.byKey(const Key('dock-icon-Home'));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(home));
    await tester.pump();
    expect(_selectedPillScale(tester), greaterThan(1));
    await mouse.moveTo(tester.getCenter(student));
    await tester.pump();
    expect(_scaleFor(tester, student), greaterThan(1));
    expect(_pillScale(tester, 'Student'), greaterThan(1));
    await mouse.moveTo(Offset.zero);
    await tester.pump();
    expect(_scaleFor(tester, student), 1);
    expect(find.byKey(const Key('dock-hover-pill-Student')), findsNothing);
    await mouse.removePointer();

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.uniserve,
        home: const MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: _DockTestHost(),
        ),
      ),
    );
    final touch = await tester.startGesture(
      tester.getCenter(student),
      kind: PointerDeviceKind.touch,
    );
    await tester.pump();
    expect(_scaleFor(tester, student), 1);
    await touch.up();
  });

  testWidgets('four signed-in destinations fit and remain tappable at 320dp', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    int? chosen;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.clean,
        home: Scaffold(
          bottomNavigationBar: CampusDockNavigationBar(
            selectedIndex: 0,
            destinations: const [
              CampusDockDestination(Icons.home_rounded, 'Home'),
              CampusDockDestination(Icons.grid_view_rounded, 'Services'),
              CampusDockDestination(Icons.forum_outlined, 'Inbox'),
              CampusDockDestination(Icons.person_outline_rounded, 'Account'),
            ],
            onSelected: (index) => chosen = index,
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('dock-icon-Account')));
    await tester.pump();
    expect(chosen, 3);
    expect(tester.takeException(), isNull);
  });

  testWidgets('dock tolerates a transient zero-width layout', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.uniserve,
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 36,
              child: CampusDockNavigationBar(
                selectedIndex: 0,
                destinations: const [
                  CampusDockDestination(Icons.home_rounded, 'Home'),
                  CampusDockDestination(Icons.grid_view_rounded, 'Services'),
                ],
                onSelected: (_) {},
              ),
            ),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
  });
}

class _DockTestHost extends StatefulWidget {
  const _DockTestHost();

  @override
  State<_DockTestHost> createState() => _DockTestHostState();
}

class _DockTestHostState extends State<_DockTestHost> {
  int selected = 0;
  static const destinations = [
    CampusDockDestination(Icons.home_rounded, 'Home'),
    CampusDockDestination(Icons.school_outlined, 'Student'),
    CampusDockDestination(Icons.badge_outlined, 'Staff'),
  ];

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(child: Text('Selected ${destinations[selected].label}')),
    bottomNavigationBar: CampusDockNavigationBar(
      selectedIndex: selected,
      destinations: destinations,
      onSelected: (index) => setState(() => selected = index),
    ),
  );
}

double _scaleFor(WidgetTester tester, Finder icon) => tester
    .widgetList<Transform>(
      find.ancestor(of: icon, matching: find.byType(Transform)),
    )
    .map((transform) => transform.transform.entry(0, 0))
    .fold(1.0, (largest, scale) => scale > largest ? scale : largest);

double _pillScale(WidgetTester tester, String label) => tester
    .widget<Transform>(find.byKey(Key('dock-hover-pill-$label')))
    .transform
    .entry(0, 0);

double _selectedPillScale(WidgetTester tester) => tester
    .widget<Transform>(find.byKey(const Key('dock-selected-pill')))
    .transform
    .entry(0, 0);
