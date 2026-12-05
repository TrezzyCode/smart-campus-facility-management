import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import 'dart:ui' as ui;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uniserve_app/app.dart';
import 'package:uniserve_app/core/theme/app_theme.dart';
import 'package:uniserve_app/core/theme/ink_paper_theme.dart';
import 'package:uniserve_app/core/theme/uni_tokens.dart';
import 'package:uniserve_app/core/widgets/ink_paper.dart';
import 'package:uniserve_app/features/authentication/application/authentication_providers.dart';
import 'package:uniserve_app/features/authentication/data/authentication_repository.dart';
import 'package:uniserve_app/features/authentication/domain/campus_profile.dart';
import 'package:uniserve_app/features/campus/presentation/account_workflow.dart';

double contrast(Color a, Color b) =>
    (a.computeLuminance() > b.computeLuminance()
    ? (a.computeLuminance() + .05) / (b.computeLuminance() + .05)
    : (b.computeLuminance() + .05) / (a.computeLuminance() + .05));

class _Auth extends AuthenticationRepository {
  _Auth()
    : super(
        SupabaseClient(
          'https://example.supabase.co',
          'test',
          authOptions: const AuthClientOptions(autoRefreshToken: false),
        ),
      );
  String? id = 'theme-a';
  final events = StreamController<AuthState>.broadcast(sync: true);
  @override
  String? get currentUserId => id;
  @override
  bool get hasSession => id != null;
  @override
  Stream<AuthState> get authStateChanges => events.stream;
  @override
  Future<CampusProfile?> restoreProfile() async => id == null
      ? null
      : CampusProfile(
          id: id!,
          email: 'fixture@example.test',
          fullName: 'Theme fixture',
          role: CampusAccountRole.student,
          isActive: true,
        );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('both palettes protect small body, secondary, button and selected-control copy', () {
    for (final t in [UniTokens.uniserve, UniTokens.light, UniTokens.dark]) {
      for (final bg in [
        t.background,
        t.surface,
        t.surface2,
        ...t.cardGradient.colors,
      ]) {
        expect(contrast(t.text, bg), greaterThanOrEqualTo(4.5));
        expect(contrast(t.muted, bg), greaterThanOrEqualTo(4.5));
      }
      final heroStops = (t.heroDecoration.gradient! as LinearGradient).colors;
      for (final stop in heroStops) {
        expect(
          contrast(t.heroText, Color.alphaBlend(t.heroGlow, stop)),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          contrast(t.heroMuted, Color.alphaBlend(t.heroGlow, stop)),
          greaterThanOrEqualTo(4.5),
        );
      }
      for (final bg in t.primaryGradient.colors) {
        expect(contrast(t.onPrimary, bg), greaterThanOrEqualTo(4.5));
        expect(contrast(t.onPrimaryMuted, bg), greaterThanOrEqualTo(4.5));
      }
      expect(contrast(t.onSelected, t.selectedFill), greaterThanOrEqualTo(4.5));
    }
    expect(UniTokens.light.grainBlendMode, BlendMode.multiply);
    expect(UniTokens.dark.grainBlendMode, BlendMode.srcOver);
  });
  test('UniServe keeps warm brand material while Dark has independent neutral surfaces', () {
    const brand = UniTokens.uniserve;
    const dark = UniTokens.dark;
    expect(brand.background, UniTokens.ink);
    expect(brand.primaryGradient, UniTokens.paper);
    expect(brand.surface, UniTokens.darkSurface);
    expect(brand.grainOpacity, UniTokens.darkGrainOpacity);
    for (final pair in [
      [brand.background, dark.background],
      [brand.surface, dark.surface],
      [brand.text, dark.text],
      [brand.heroGlow, dark.heroGlow],
      [brand.primaryGradient.colors[1], dark.primaryGradient.colors[1]],
    ]) {
      expect(pair.first, isNot(pair.last));
    }
    for (final color in [
      dark.heroGlow,
      for (final gradient in dark.auroraLayers) ...gradient.colors,
    ]) {
      // Decorative light must stay near-neutral; status red is a separate role.
      expect((color.r - color.b).abs(), lessThan(.09));
      expect((color.r - color.g).abs(), lessThan(.09));
    }
    final halfway = brand.lerp(dark, .5);
    expect(halfway.heroGlow, Color.lerp(brand.heroGlow, dark.heroGlow, .5));
    expect(halfway.copyWith(heroGlow: dark.heroGlow).heroGlow, dark.heroGlow);
    expect(InkPaperTheme.uniserve.extension<UniTokens>(), same(brand));
    expect(InkPaperTheme.dark.extension<UniTokens>(), same(dark));
  });
  test('tokens interpolate actual colours and gradients rather than switching at halfway', () {
    final halfway = UniTokens.dark.lerp(UniTokens.light, .5);
    expect(halfway.background, isNot(UniTokens.dark.background));
    expect(halfway.background, isNot(UniTokens.light.background));
    expect(
      halfway.primaryGradient.colors.first,
      isNot(UniTokens.light.primaryGradient.colors.first),
    );
    expect(halfway.auroraLayers.length, 3);
    expect(halfway.copyWith(effects: false).effects, isFalse);
  });
  testWidgets(
    'Light grain multiplies the real background without a white wash',
    (tester) async {
      final tokens = UniTokens.light.copyWith(
        auroraLayers: const [],
        pageScrim: Colors.transparent,
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: InkPaperTheme.fromTokens(tokens, Brightness.light),
          home: RepaintBoundary(
            key: const Key('grain-sample'),
            child: const InkPaperBackdrop(child: SizedBox.expand()),
          ),
        ),
      );
      await tester.runAsync(
        () => precacheImage(
          const AssetImage('assets/textures/paper_grain.png'),
          tester.element(find.byKey(const Key('grain-sample'))),
        ),
      );
      await tester.pumpAndSettle();
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(const Key('grain-sample')),
      );
      final bytes = await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 1);
        final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
        image.dispose();
        return data!;
      });
      final levels = <int>{};
      for (var pixel = 0; pixel < bytes!.lengthInBytes; pixel += 4) {
        final red = bytes.getUint8(pixel);
        levels.add(red);
        // #F4F2EA must be darkened slightly, never replaced by a pale grey image.
        expect(red, lessThanOrEqualTo(244));
        expect(red, greaterThanOrEqualTo(226));
      }
      expect(levels.length, greaterThan(1));
    },
  );
  testWidgets(
    'Light and Dark keep identical component geometry and neutral segmented fill',
    (tester) async {
      tester.view.physicalSize = const Size(393, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      List<Rect>? first;
      for (final theme in [
        InkPaperTheme.uniserve,
        InkPaperTheme.dark,
        InkPaperTheme.light,
      ]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: Scaffold(
              body: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  const UniCard(
                    key: Key('card'),
                    child: Text('Course details'),
                  ),
                  const SizedBox(height: 12),
                  UniPrimaryButton(
                    key: const Key('primary'),
                    label: 'Save profile',
                    onPressed: () {},
                  ),
                  UniSegmented<int>(
                    key: const Key('segments'),
                    values: const [0, 1],
                    labels: const ['Community', 'Staff chat'],
                    selected: 0,
                    onSelected: (_) {},
                  ),
                  const UniChatBubble(
                    key: Key('own'),
                    own: true,
                    child: Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('Message content'),
                    ),
                  ),
                ],
              ),
              bottomNavigationBar: UniFloatingNav(
                selected: 0,
                onSelected: (_) {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final rects = [
          for (final key in ['card', 'primary', 'segments', 'own'])
            tester.getRect(find.byKey(Key(key))),
        ];
        if (first != null) expect(rects, first);
        first = rects;
        final context = tester.element(find.byKey(const Key('segments')));
        final selected = tester
            .widgetList<DecoratedBox>(
              find.descendant(
                of: find.byKey(const Key('segments')),
                matching: find.byType(DecoratedBox),
              ),
            )
            .map((w) => w.decoration)
            .whereType<BoxDecoration>()
            .where((d) => d.color == context.uniTokens.selectedFill);
        expect(selected, isNotEmpty);
        expect(tester.takeException(), isNull);
      }
    },
  );
  testWidgets('system mode responds to platform brightness', (tester) async {
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    Widget page() => MaterialApp(
      theme: InkPaperTheme.light,
      darkTheme: InkPaperTheme.dark,
      themeMode: ThemeMode.system,
      home: Builder(
        builder: (context) => ColoredBox(
          key: const Key('system-surface'),
          color: context.uniTokens.background,
        ),
      ),
    );
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    await tester.pumpWidget(page());
    await tester.pumpAndSettle();
    expect(
      tester.widget<ColoredBox>(find.byKey(const Key('system-surface'))).color,
      UniTokens.light.background,
    );
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    await tester.pumpAndSettle();
    expect(
      tester.widget<ColoredBox>(find.byKey(const Key('system-surface'))).color,
      UniTokens.dark.background,
    );
  });
  testWidgets(
    'account switcher persists modes, keeps input state and exposes no beta choices',
    (tester) async {
      tester.view.physicalSize = const Size(430, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({
        AppTheme.accountKey(AppTheme.appearanceKey, 'theme-a'): 'uniserve',
        AppTheme.accountKey(AppTheme.roseGoldUnlockKey, 'theme-a'): true,
        AppTheme.accountKey(AppTheme.cleanUnlockKey, 'theme-a'): true,
      });
      final auth = _Auth();
      addTearDown(auth.events.close);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [authenticationRepositoryProvider.overrideWithValue(auth)],
          child: const UniServeApp(),
        ),
      );
      await tester.pump(const Duration(milliseconds: 220));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 3300));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Account'));
      await tester.pumpAndSettle();
      final account = find.byType(AccountWorkflow);
      expect(
        tester
            .widget<MaterialApp>(find.byType(MaterialApp))
            .darkTheme!
            .extension<UniTokens>()!
            .grainOpacity,
        UniTokens.darkGrainOpacity,
      );
      expect(
        tester.widget<AccountWorkflow>(account).appearance,
        AppAppearance.uniserve,
      );
      final element = tester.element(account);
      final name = find
          .descendant(of: account, matching: find.byType(TextFormField))
          .first;
      await tester.enterText(name, 'Draft name remains');
      await tester.ensureVisible(find.byKey(const Key('appearance_selector')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Light').hitTestable());
      await tester.pumpAndSettle();
      expect(tester.element(account), same(element));
      expect(find.text('Draft name remains'), findsOneWidget);
      expect(Theme.of(tester.element(account)).brightness, Brightness.light);
      final preferences = await SharedPreferences.getInstance();
      expect(
        preferences.getString(
          AppTheme.accountKey(AppTheme.appearanceKey, 'theme-a'),
        ),
        'light',
      );
      expect(preferences.getKeys().any((k) => k.contains('unlocked')), isFalse);
      expect(find.textContaining('Beta'), findsNothing);
      // A different account without a saved mode starts at System, not A's Light.
      auth.id = 'theme-b';
      auth.events.add(AuthState(AuthChangeEvent.signedIn, null));
      await tester.pumpAndSettle();
      expect(
        tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
        ThemeMode.system,
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    },
  );
}
