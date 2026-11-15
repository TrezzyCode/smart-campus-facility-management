import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uniserve_app/core/theme/app_theme.dart';
import 'package:uniserve_app/core/theme/app_tokens.dart';
import 'package:uniserve_app/core/widgets/glass_surface.dart';

void main() {
  test('Clean beta unlock and selection remain account scoped', () async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final staffUnlock = AppTheme.accountKey(
      AppTheme.cleanUnlockKey,
      'staff-account',
    );
    final studentUnlock = AppTheme.accountKey(
      AppTheme.cleanUnlockKey,
      'student-account',
    );
    await preferences.setBool(staffUnlock, true);
    await preferences.setString(
      AppTheme.accountKey(AppTheme.appearanceKey, 'staff-account'),
      AppAppearance.clean.name,
    );

    expect(preferences.getBool(staffUnlock), isTrue);
    expect(preferences.getBool(studentUnlock), isNull);
    expect(
      AppTheme.resolveAppearance(
        preferences.getString(
          AppTheme.accountKey(AppTheme.appearanceKey, 'staff-account'),
        ),
        roseGoldUnlocked: false,
        cleanUnlocked: preferences.getBool(staffUnlock) ?? false,
      ),
      AppAppearance.clean,
    );
    expect(
      AppTheme.resolveAppearance(
        preferences.getString(
          AppTheme.accountKey(AppTheme.appearanceKey, 'student-account'),
        ),
        roseGoldUnlocked: false,
        cleanUnlocked: preferences.getBool(studentUnlock) ?? false,
      ),
      AppAppearance.system,
    );
    expect(
      AppTheme.resolveAppearance(
        AppAppearance.clean.name,
        roseGoldUnlocked: false,
        cleanUnlocked: false,
      ),
      AppAppearance.system,
    );
  });

  test('Clean theme has a light tactile surface and readable accent', () {
    final theme = AppTheme.clean;
    expect(theme.brightness, Brightness.light);
    expect(theme.extension<AppSemanticTokens>()?.neumorphic, isTrue);
    expect(theme.colorScheme.primaryContainer, const Color(0xFFE5EBF3));
    expect(theme.colorScheme.onPrimaryContainer, const Color(0xFF213A55));
    expect(AppAppearance.clean.themeMode, ThemeMode.light);
  });

  testWidgets('Clean service surface depresses on touch and recovers', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.clean,
        home: const Scaffold(
          body: Center(
            child: SizedBox(
              width: 200,
              height: 100,
              child: GlassSurface(
                interactive: true,
                child: Center(child: Text('Service')),
              ),
            ),
          ),
        ),
      ),
    );
    final surface = find.descendant(
      of: find.byType(GlassSurface),
      matching: find.byType(AnimatedContainer),
    );
    BoxShadow shadow() =>
        (tester.widget<AnimatedContainer>(surface).decoration! as BoxDecoration)
            .boxShadow!
            .last;
    expect(shadow().blurRadius, 16);

    final gesture = await tester.startGesture(tester.getCenter(surface));
    await tester.pump();
    expect(shadow().blurRadius, 9);
    await gesture.up();
    await tester.pump();
    expect(shadow().blurRadius, 16);
  });
}
