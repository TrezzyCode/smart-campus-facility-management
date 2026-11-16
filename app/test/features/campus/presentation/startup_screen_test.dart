import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uniserve_app/app.dart';
import 'package:uniserve_app/core/theme/app_theme.dart';
import 'package:uniserve_app/features/campus/presentation/campus_shell.dart';
import 'package:uniserve_app/features/campus/presentation/startup_screen.dart';

void main() {
  testWidgets('startup stays visible until its entrance and exit finish', (
    tester,
  ) async {
    var completions = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: StartupScreen(onComplete: () => completions++),
      ),
    );

    await tester.pump(const Duration(milliseconds: 200));
    expect(completions, 0);
    expect(find.byType(StartupScreen), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 20));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 3290));
    expect(completions, 0);

    await tester.pump(const Duration(milliseconds: 20));
    expect(completions, 1);
  });

  testWidgets('cold startup runs once and returning from background keeps shell', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const ProviderScope(child: UniServeApp()));
    expect(find.byType(StartupScreen), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 220));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 3300));
    await tester.pump(const Duration(milliseconds: 20));
    expect(find.byType(StartupScreen), findsNothing);
    final shell = tester.element(find.byType(CampusShell));

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump(const Duration(seconds: 6));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();

    expect(find.byType(StartupScreen), findsNothing);
    expect(tester.element(find.byType(CampusShell)), same(shell));
  });
}
