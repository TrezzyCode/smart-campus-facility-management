import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uniserve_app/core/theme/app_theme.dart';
import 'package:uniserve_app/features/campus/presentation/startup_screen.dart';

void main() {
  testWidgets('UniServe logo uses its own original-image treatment', (
    tester,
  ) async {
    Widget branded(ThemeData theme) => MaterialApp(
      theme: theme,
      darkTheme: theme,
      home: const Scaffold(body: Center(child: AppBrandLogo())),
    );

    await tester.pumpWidget(branded(AppTheme.uniserve));
    await tester.pumpAndSettle();
    final uniserveFilter = tester
        .widget<ColorFiltered>(find.byType(ColorFiltered))
        .colorFilter;
    expect(
      (tester.widget<Image>(find.byType(Image)).image as AssetImage).assetName,
      'assets/uniserve_logo_transparent.png',
    );

    await tester.pumpWidget(branded(AppTheme.clean));
    await tester.pumpAndSettle();
    expect(
      tester.widget<ColorFiltered>(find.byType(ColorFiltered)).colorFilter,
      isNot(uniserveFilter),
    );

    await tester.pumpWidget(branded(AppTheme.roseGold));
    await tester.pumpAndSettle();
    expect(find.byType(SvgPicture), findsOneWidget);
    expect(find.byType(ColorFiltered), findsNothing);

    await tester.pumpWidget(branded(AppTheme.light));
    await tester.pumpAndSettle();
    expect(find.byType(ColorFiltered), findsNothing);
  });

  testWidgets('Flutter startup uses the UniServe logo treatment', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.uniserve,
        darkTheme: AppTheme.uniserve,
        home: StartupScreen(onComplete: () {}),
      ),
    );
    expect(find.byType(AppBrandLogo), findsOneWidget);
    expect(find.byType(ColorFiltered), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 220));
    await tester.pump();
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
