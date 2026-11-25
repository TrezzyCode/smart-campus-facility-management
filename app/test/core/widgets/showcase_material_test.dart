import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uniserve_app/core/theme/app_theme.dart';
import 'package:uniserve_app/core/theme/app_tokens.dart';
import 'package:uniserve_app/core/widgets/directional_rim.dart';
import 'package:uniserve_app/core/widgets/glass_surface.dart';
import 'package:uniserve_app/core/widgets/interactive_surface.dart';
import 'package:uniserve_app/core/widgets/showcase_page_backdrop.dart';

void main() {
  final themes = <String, ThemeData>{
    'Light': AppTheme.light,
    'Dark': AppTheme.dark,
    'UniServe': AppTheme.uniserve,
    'Rose Gold': AppTheme.roseGold,
    'Clean': AppTheme.clean,
  };

  for (final entry in themes.entries) {
    test('${entry.key} service hero keeps white copy readable', () {
      final gradient = AppShowcaseMaterial.heroGradient(
        entry.value.colorScheme,
        entry.value.brightness,
      );
      for (final color in gradient.colors) {
        final contrast = (1.05) / (color.computeLuminance() + .05);
        expect(contrast, greaterThanOrEqualTo(4.5));
      }
    });

    testWidgets('${entry.key} Vista surfaces fit a narrow service page', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
      var opened = false;
      final theme = AppTheme.withShowcaseEffects(entry.value, enabled: true);
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            body: ShowcasePageBackdrop(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const GlassSurface(
                      padding: EdgeInsets.all(20),
                      child: Text('Campus service'),
                    ),
                    const SizedBox(height: 16),
                    InteractiveSurface(
                      onTap: () => opened = true,
                      child: const Padding(
                        padding: EdgeInsets.all(20),
                        child: Text('Browse rooms'),
                      ),
                    ),
                    const Card(
                      child: Padding(
                        padding: EdgeInsets.all(20),
                        child: Text('Request details'),
                      ),
                    ),
                    FilledButton(onPressed: () {}, child: const Text('Book')),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(theme.cardTheme.shape, isA<DirectionalCardBorder>());
      expect(_rimCount(tester), greaterThan(0));
      await tester.tap(find.text('Browse rooms'));
      expect(opened, isTrue);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Vista gate and high contrast keep functional surfaces plain', (
    tester,
  ) async {
    Widget page(ThemeData theme, {bool highContrast = false}) => MaterialApp(
      theme: theme,
      home: Scaffold(
        body: MediaQuery(
          data: MediaQueryData(highContrast: highContrast),
          child: const Center(
            child: GlassSurface(
              padding: EdgeInsets.all(20),
              child: Text('Service'),
            ),
          ),
        ),
      ),
    );

    await tester.pumpWidget(
      page(AppTheme.withShowcaseEffects(AppTheme.uniserve, enabled: false)),
    );
    await tester.pumpAndSettle();
    expect(_rimCount(tester), 0);

    await tester.pumpWidget(
      page(AppTheme.withShowcaseEffects(AppTheme.uniserve, enabled: true)),
    );
    await tester.pumpAndSettle();
    expect(_rimCount(tester), greaterThan(0));

    await tester.pumpWidget(
      page(
        AppTheme.withShowcaseEffects(AppTheme.uniserve, enabled: true),
        highContrast: true,
      ),
    );
    await tester.pumpAndSettle();
    expect(_rimCount(tester), 0);
    expect(tester.takeException(), isNull);
  });
}

int _rimCount(WidgetTester tester) => tester
    .widgetList<CustomPaint>(find.byType(CustomPaint))
    .where(
      (paint) =>
          paint.foregroundPainter is DirectionalRimPainter ||
          paint.painter is DirectionalRimPainter,
    )
    .length;
