import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uniserve_app/core/theme/app_theme.dart';

void main() {
  test(
    'retired theme values migrate while the UniServe brand theme survives',
    () {
      expect(AppAppearance.values, [
        AppAppearance.system,
        AppAppearance.uniserve,
        AppAppearance.light,
        AppAppearance.dark,
      ]);
      expect(AppTheme.resolveAppearance('clean'), AppAppearance.light);
      expect(AppTheme.resolveAppearance('roseGold'), AppAppearance.dark);
      expect(AppTheme.resolveAppearance('uniserve'), AppAppearance.uniserve);
      expect(AppTheme.resolveAppearance('unknown-beta'), AppAppearance.system);
      expect(AppAppearance.system.themeMode, ThemeMode.system);
    },
  );
  testWidgets('both current modes retain the approved original mark', (
    tester,
  ) async {
    for (final theme in [AppTheme.uniserve, AppTheme.light, AppTheme.dark]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: const Scaffold(body: AppBrandLogo()),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        (tester.widget<Image>(find.byType(Image)).image as AssetImage)
            .assetName,
        'assets/brand/uniserve_mark.png',
      );
    }
  });
}
