import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uniserve_app/core/theme/app_theme.dart';
import 'package:uniserve_app/features/campus/presentation/startup_screen.dart';

void main() {
  testWidgets('Every theme uses the approved metallic mark', (tester) async {
    Widget branded(ThemeData theme) => MaterialApp(
      theme: theme,
      darkTheme: theme,
      home: const Scaffold(body: Center(child: AppBrandLogo())),
    );

    for (final theme in [
      AppTheme.dark,
      AppTheme.dark,
      AppTheme.light,
      AppTheme.dark,
      AppTheme.light,
    ]) {
      await tester.pumpWidget(branded(theme));
      await tester.pumpAndSettle();
      final logo = tester.widget<Image>(find.byType(Image));
      expect(
        (logo.image as AssetImage).assetName,
        'assets/brand/uniserve_mark.png',
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          darkTheme: theme,
          home: const Scaffold(
            body: Center(child: AppBrandLogo(transparent: true)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final mark = tester.widget<Image>(find.byType(Image));
      expect(
        (mark.image as AssetImage).assetName,
        'assets/brand/uniserve_mark.png',
      );
    }
  });

  testWidgets('Flutter startup uses the transparent full lockup', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        darkTheme: AppTheme.dark,
        home: StartupScreen(onComplete: () {}),
      ),
    );
    expect(find.byType(AppBrandLogo), findsNothing);
    final startupImage = tester.widget<Image>(find.byType(Image)).image as ResizeImage;
    expect(
      (startupImage.imageProvider as AssetImage).assetName,
      'assets/brand/uniserve_full_transparent.png',
    );
    await tester.pump(const Duration(milliseconds: 220));
    await tester.pump();
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
