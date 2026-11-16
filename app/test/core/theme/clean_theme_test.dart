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

  test('Clean theme uses a quieter warm surface and readable accent', () {
    final theme = AppTheme.clean;
    final colors = theme.colorScheme;
    double contrast(Color a, Color b) {
      final lighter = a.computeLuminance() > b.computeLuminance() ? a : b;
      final darker = a.computeLuminance() > b.computeLuminance() ? b : a;
      return (lighter.computeLuminance() + 0.05) /
          (darker.computeLuminance() + 0.05);
    }

    expect(theme.brightness, Brightness.light);
    expect(theme.extension<AppSemanticTokens>()?.neumorphic, isTrue);
    expect(theme.scaffoldBackgroundColor, const Color(0xFFEAE5DC));
    expect(theme.scaffoldBackgroundColor.computeLuminance(), lessThan(0.8));
    expect(colors.primaryContainer, const Color(0xFFE5D4CB));
    expect(contrast(colors.primary, colors.onPrimary), greaterThan(4.5));
    expect(contrast(colors.onSurfaceVariant, colors.surface), greaterThan(4.5));
    expect(AppAppearance.clean.themeMode, ThemeMode.light);
  });

  testWidgets('Clean logo recolors the original image without replacing it', (
    tester,
  ) async {
    Widget branded(ThemeData theme) => MaterialApp(
      theme: theme,
      home: const Scaffold(body: Center(child: AppBrandLogo())),
    );

    await tester.pumpWidget(branded(AppTheme.clean));
    expect(find.byType(ColorFiltered), findsOneWidget);
    final image = tester.widget<Image>(find.byType(Image));
    expect(
      (image.image as AssetImage).assetName,
      'assets/uniserve_logo_transparent.png',
    );

    await tester.pumpWidget(branded(AppTheme.light));
    await tester.pumpAndSettle();
    expect(find.byType(ColorFiltered), findsNothing);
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
