import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uniserve_app/app.dart';
import 'package:uniserve_app/core/theme/app_theme.dart';
import 'package:uniserve_app/features/authentication/application/authentication_providers.dart';
import 'package:uniserve_app/features/authentication/data/authentication_repository.dart';
import 'package:uniserve_app/features/authentication/domain/campus_profile.dart';
import 'package:uniserve_app/features/campus/presentation/atelier_layout.dart';
import 'package:uniserve_app/features/campus/presentation/startup_screen.dart';

class _Auth extends AuthenticationRepository {
  _Auth()
    : super(
        SupabaseClient(
          'https://example.supabase.co',
          'test',
          authOptions: const AuthClientOptions(autoRefreshToken: false),
        ),
      );
  String? userId = 'account-a';
  final events = StreamController<AuthState>.broadcast(sync: true);
  final profile = Completer<CampusProfile?>();
  int restores = 0;
  @override
  String? get currentUserId => userId;
  @override
  bool get hasSession => userId != null;
  @override
  Stream<AuthState> get authStateChanges => events.stream;
  @override
  Future<CampusProfile?> restoreProfile() {
    restores++;
    return profile.future;
  }
}

const _profile = CampusProfile(
  id: 'account-a',
  email: 'test@example.test',
  fullName: 'Alex',
  role: CampusAccountRole.student,
  isActive: true,
);

void main() {
  Future<void> finishStartup(WidgetTester tester) async {
    await tester.pump(const Duration(milliseconds: 220));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 3300));
    await tester.pump(const Duration(milliseconds: 20));
  }

  testWidgets(
    'large-text home can scroll the last update above the actual navigation bar',
    (tester) async {
      tester.view.physicalSize = const Size(320, 760);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      SharedPreferences.setMockInitialValues({
        AppTheme.accountKey(AppTheme.atelierLayoutKey, 'account-a'): true,
      });
      final auth = _Auth()..profile.complete(_profile);
      addTearDown(auth.events.close);
      addTearDown(() => AppTheme.atelierLayoutEnabled.value = false);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [authenticationRepositoryProvider.overrideWithValue(auth)],
          child: const UniServeApp(),
        ),
      );
      await finishStartup(tester);
      await tester.pumpAndSettle();
      await tester.drag(
        find.byKey(const Key('atelier_home_scroll')),
        const Offset(0, -1800),
      );
      await tester.pumpAndSettle();
      final navigationTop = tester
          .getTopLeft(find.byKey(const Key('atelier_navigation')))
          .dy;
      expect(
        tester.getBottomLeft(find.text('Open messages')).dy,
        lessThan(navigationTop),
      );
      expect(find.byTooltip('Account'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    },
  );

  testWidgets(
    'cold start prewarms session without showing legacy navigation; same-account sign-in keeps beta',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        AppTheme.accountKey(AppTheme.atelierLayoutKey, 'account-a'): true,
      });
      final auth = _Auth();
      addTearDown(auth.events.close);
      addTearDown(() {
        AppTheme.atelierLayoutEnabled.value = false;
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [authenticationRepositoryProvider.overrideWithValue(auth)],
          child: const UniServeApp(),
        ),
      );
      await tester.pump();
      expect(find.byType(StartupScreen), findsOneWidget);
      expect(auth.restores, 1);
      await finishStartup(tester);
      expect(find.byType(StartupScreen), findsNothing);
      // Even a slow profile read exposes no guest navigation or old home.
      expect(find.text('Student'), findsNothing);
      expect(find.text('Staff'), findsNothing);
      expect(find.byType(AtelierHome), findsNothing);
      auth.profile.complete(_profile);
      await tester.pump();
      await tester.pump();
      expect(AppTheme.atelierLayoutEnabled.value, isTrue);
      expect(find.byType(AtelierHome), findsOneWidget);
      final home = tester.element(find.byType(AtelierHome));
      auth.events.add(AuthState(AuthChangeEvent.signedIn, null));
      // Before any asynchronous preference read can complete, never turn beta off.
      expect(AppTheme.atelierLayoutEnabled.value, isTrue);
      await tester.pump();
      expect(tester.element(find.byType(AtelierHome)), same(home));
      expect(find.byType(StartupScreen), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    },
  );

  testWidgets(
    'the replacement UI stays default across accounts without inheriting beta unlocks',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        AppTheme.accountKey(AppTheme.atelierLayoutKey, 'account-a'): true,
      });
      final auth = _Auth()..profile.complete(_profile);
      addTearDown(auth.events.close);
      addTearDown(() {
        AppTheme.atelierLayoutEnabled.value = false;
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [authenticationRepositoryProvider.overrideWithValue(auth)],
          child: const UniServeApp(),
        ),
      );
      await tester.pump();
      // Preload the profile, but don't mount home or auto-open its dialogs
      // underneath the startup route.
      expect(find.byType(StartupScreen), findsOneWidget);
      expect(find.byType(AtelierHome, skipOffstage: false), findsNothing);
      await finishStartup(tester);
      expect(AppTheme.atelierLayoutEnabled.value, isTrue);
      auth.userId = 'account-b';
      auth.events.add(AuthState(AuthChangeEvent.signedIn, null));
      await tester.pump();
      await tester.pump();
      expect(AppTheme.atelierLayoutEnabled.value, isTrue);
      expect(AppTheme.roseGoldUnlocked.value, isFalse);
      expect(AppTheme.cleanUnlocked.value, isFalse);
      expect(find.byType(AtelierHome), findsOneWidget);
      expect(find.byType(StartupScreen), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    },
  );
}
