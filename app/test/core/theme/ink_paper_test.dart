import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:uniserve_app/core/theme/ink_paper_theme.dart';
import 'package:uniserve_app/core/theme/uni_tokens.dart';
import 'package:uniserve_app/core/widgets/ink_paper.dart';

double contrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return (x > y ? x + .05 : y + .05) / (x > y ? y + .05 : x + .05);
}

void main() {
  test(
    'ink paper roles retain readable text on dark, paper, and warm material',
    () {
      for (final surface in [
        UniTokens.ink,
        UniTokens.darkSurface,
        UniTokens.darkSurface2,
        Color.alphaBlend(
          UniTokens.seal.withValues(alpha: .19),
          UniTokens.darkSurface2,
        ),
      ]) {
        for (final text in [UniTokens.ivory, UniTokens.darkMuted]) {
          expect(contrast(text, surface), greaterThanOrEqualTo(4.5));
        }
      }
      for (final surface in [
        UniTokens.paperTop,
        UniTokens.paperMid,
        UniTokens.paperBottom,
      ]) {
        expect(contrast(UniTokens.ink, surface), greaterThanOrEqualTo(4.5));
        expect(
          contrast(UniTokens.onPaperMuted, surface),
          greaterThanOrEqualTo(4.5),
        );
      }
      expect(
        contrast(UniTokens.sealText, UniTokens.ink),
        greaterThanOrEqualTo(4.5),
      );
    },
  );

  test('default visual contract is warm, editorial, offline and has no beta requirement', () {
    final theme = InkPaperTheme.data;
    expect(theme.extension<UniTokens>(), isNotNull);
    expect(theme.brightness, Brightness.dark);
    expect(
      theme.colorScheme.primary,
      UniTokens.uniserve.primaryGradient.colors[1],
    );
    expect(theme.textTheme.headlineLarge?.fontFamily, 'Newsreader');
    expect(theme.textTheme.bodyLarge?.fontFamily, 'Inter');
    expect(GoogleFonts.config.allowRuntimeFetching, isFalse);
  });

  testWidgets(
    'floating nav is interruptible, touchable and has one selected label',
    (tester) async {
      var selected = 0;
      late StateSetter update;
      await tester.pumpWidget(
        MaterialApp(
          theme: InkPaperTheme.data,
          home: StatefulBuilder(
            builder: (context, setState) {
              update = setState;
              return Scaffold(
                bottomNavigationBar: UniFloatingNav(
                  selected: selected,
                  onSelected: (index) => setState(() => selected = index),
                ),
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Home'), findsOneWidget);
      expect(find.text('Services'), findsNothing);
      await tester.tap(find.byTooltip('Services'));
      await tester.pump(const Duration(milliseconds: 90));
      update(() => selected = 3);
      await tester.pump(const Duration(milliseconds: 40));
      await tester.tap(find.byTooltip('Inbox'));
      await tester.pumpAndSettle();
      expect(selected, 2);
      expect(find.text('Inbox'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'narrow large-text nav has named icon-only destinations and no overflow',
    (tester) async {
      tester.view.physicalSize = const Size(320, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      int? destination;
      await tester.pumpWidget(
        MaterialApp(
          theme: InkPaperTheme.data,
          home: MediaQuery(
            data: const MediaQueryData(
              textScaler: TextScaler.linear(2),
              disableAnimations: true,
            ),
            child: Scaffold(
              bottomNavigationBar: UniFloatingNav(
                selected: 0,
                onSelected: (value) => destination = value,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byTooltip('Account'), findsOneWidget);
      expect(
        tester.getSize(find.byTooltip('Account')).width,
        greaterThanOrEqualTo(44),
      );
      await tester.tap(find.byTooltip('Account'));
      expect(destination, 3);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'static atmosphere leaves no continuous animation or shader behind',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: InkPaperTheme.data,
          home: InkPaperBackdrop(
            child: Scaffold(
              body: UniCard(
                paper: true,
                enso: true,
                onTap: () {},
                child: const Text('Book a space'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 2));
      expect(tester.binding.transientCallbackCount, 0);
      expect(tester.takeException(), isNull);
    },
  );
}
