import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uniserve_app/core/theme/app_theme.dart';
import 'package:uniserve_app/features/campus/presentation/attendance_scanner_preview.dart';

void main() {
  testWidgets('check-in scanner follows each available appearance', (
    tester,
  ) async {
    final themes = [
      AppTheme.light,
      AppTheme.dark,
      AppTheme.uniserve,
      AppTheme.roseGold,
      AppTheme.clean,
    ];
    final surfaces = <Color>{};

    for (final theme in themes) {
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          darkTheme: theme,
          home: const Scaffold(
            body: Center(
              child: SizedBox(
                width: 320,
                height: 230,
                child: AttendanceScannerPreview(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final icon = tester.widget<Icon>(
        find.byIcon(Icons.qr_code_scanner_rounded),
      );
      expect(icon.color, theme.colorScheme.primary);
      final preview = find.byType(AttendanceScannerPreview);
      final surface = tester.widget<DecoratedBox>(
        find.descendant(of: preview, matching: find.byType(DecoratedBox)).first,
      );
      surfaces.add(
        (surface.decoration as BoxDecoration).gradient!.colors.first,
      );
      expect(find.text('CAMERA SCANNER'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }

    expect(surfaces.length, themes.length);
  });
}
