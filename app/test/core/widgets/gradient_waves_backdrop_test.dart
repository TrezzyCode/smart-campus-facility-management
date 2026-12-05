import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uniserve_app/core/theme/app_theme.dart';
import 'package:uniserve_app/core/theme/atelier_palette.dart';
import 'package:uniserve_app/core/widgets/gradient_waves_backdrop.dart';

void main() {
  for (final highContrast in [false, true]) {
    testWidgets(
      'static waves preserve input and theme; high contrast $highContrast',
      (tester) async {
        var taps = 0;
        final theme = AppTheme.withAtelier(AppTheme.dark, enabled: true);
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(disableAnimations: true, highContrast: highContrast),
              child: GradientWavesBackdrop(
                scrim: AtelierPalette.atmosphereScrim,
                child: child!,
              ),
            ),
            home: Scaffold(
              body: Builder(
                builder: (context) {
                  expect(GradientWavesBackdrop.isActive(context), isTrue);
                  expect(
                    Theme.of(context).scaffoldBackgroundColor,
                    Colors.transparent,
                  );
                  expect(Theme.of(context).colorScheme, theme.colorScheme);
                  expect(
                    Theme.of(context).cardTheme.color,
                    theme.cardTheme.color,
                  );
                  return ListView(
                    children: [
                      TextButton(
                        onPressed: () => taps++,
                        child: const Text('Open booking'),
                      ),
                      const TextField(
                        decoration: InputDecoration(labelText: 'Message'),
                      ),
                      const SizedBox(height: 1000),
                    ],
                  );
                },
              ),
            ),
          ),
        );
        await tester.tap(find.text('Open booking'));
        await tester.enterText(find.byType(TextField), 'Hello campus');
        await tester.pump();
        expect(taps, 1);
        expect(find.text('Hello campus'), findsOneWidget);
        await tester.drag(find.byType(ListView), const Offset(0, -200));
        await tester.pumpAndSettle();
        expect(
          tester
              .state<ScrollableState>(find.byType(Scrollable).first)
              .position
              .pixels,
          greaterThan(0),
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        await tester.pump();
      },
    );
  }

  testWidgets('light theme remains light through the shared wave layer', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        builder: (context, child) =>
            GradientWavesBackdrop(paused: true, child: child!),
        home: Builder(
          builder: (context) {
            expect(Theme.of(context).brightness, Brightness.light);
            expect(
              Theme.of(context).colorScheme.primary,
              AppTheme.light.colorScheme.primary,
            );
            return const Scaffold(body: Text('Campus'));
          },
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });
}
