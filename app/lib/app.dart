import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'core/theme/uni_tokens.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/theme/app_theme.dart';
import 'core/widgets/ink_paper.dart';
import 'core/theme/ink_paper_theme.dart';
import 'features/authentication/application/authentication_providers.dart';
import 'features/authentication/data/authentication_repository.dart';
import 'features/authentication/presentation/password_recovery_page.dart';
import 'features/campus/presentation/campus_shell.dart';
import 'features/campus/presentation/startup_screen.dart';

class UniServeApp extends ConsumerStatefulWidget {
  const UniServeApp({super.key});

  @override
  ConsumerState<UniServeApp> createState() => _UniServeAppState();
}

class _UniServeAppState extends ConsumerState<UniServeApp> {
  AppAppearance _appearance = AppAppearance.system;
  int _appearanceRestoreGeneration = 0;
  bool _showStartup = true;
  bool _appearanceReady = false;
  bool _animateAppearanceChanges = false;
  String? _appearanceUserId;
  bool _recoveringPassword = false;
  bool _verifyingRecoveryLink = false;
  String? _recoveryLinkError;
  String? _lastRecoveryLink;
  StreamSubscription<Uri>? _recoveryLinkSubscription;
  StreamSubscription<AuthState>? _authStateSubscription;

  @override
  void initState() {
    super.initState();
    final repository = ref.read(authenticationRepositoryProvider);
    unawaited(_restoreAppearance());
    final appLinks = AppLinks();
    _recoveryLinkSubscription = appLinks.uriLinkStream.listen(
      (uri) => unawaited(_handleRecoveryLink(uri)),
    );
    unawaited(_handleInitialRecoveryLink(appLinks));
    _authStateSubscription = repository?.authStateChanges.listen((state) {
      if (state.event == AuthChangeEvent.signedOut) {
        unawaited(_clearAccountTheme());
      } else if (state.event == AuthChangeEvent.signedIn ||
          state.event == AuthChangeEvent.userUpdated) {
        // A repeated signedIn event for the same restored session must not
        // temporarily replace its selected appearance while preferences are read.
        unawaited(_restoreAppearance());
      }
    });
  }

  @override
  void dispose() {
    _recoveryLinkSubscription?.cancel();
    _authStateSubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: AppTheme.showcaseLayoutEnabled,
      builder: (context, showcase, _) => ValueListenableBuilder<bool>(
        valueListenable: AppTheme.journalLayoutEnabled,
        builder: (context, journal, _) => ValueListenableBuilder<bool>(
          valueListenable: AppTheme.atelierLayoutEnabled,
          builder: (context, atelier, _) => MaterialApp(
            title: 'UniServe',
            debugShowCheckedModeBanner: false,
            builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
              value: Theme.of(context).brightness == Brightness.light
                  ? SystemUiOverlayStyle.dark.copyWith(
                      statusBarColor: Colors.transparent,
                      systemNavigationBarColor: context.uniTokens.background,
                    )
                  : SystemUiOverlayStyle.light.copyWith(
                      statusBarColor: Colors.transparent,
                      systemNavigationBarColor: context.uniTokens.background,
                    ),
              child: InkPaperBackdrop(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    child ?? const SizedBox.shrink(),
                    if (!_appearanceReady && !_showStartup)
                      const Positioned.fill(child: _AppearanceLoadingCover()),
                  ],
                ),
              ),
            ),
            theme: InkPaperTheme.light,
            darkTheme: _appearance == AppAppearance.uniserve
                ? InkPaperTheme.uniserve
                : InkPaperTheme.dark,
            themeMode: _appearance.themeMode,
            themeAnimationDuration:
                _animateAppearanceChanges &&
                    !WidgetsBinding
                        .instance
                        .platformDispatcher
                        .accessibilityFeatures
                        .disableAnimations
                ? const Duration(milliseconds: 300)
                : Duration.zero,
            themeAnimationCurve: Curves.easeOutCubic,
            home: _verifyingRecoveryLink
                ? const Scaffold(
                    body: Center(child: CircularProgressIndicator.adaptive()),
                  )
                : _recoveringPassword
                ? PasswordRecoveryPage(
                    onSubmit: _completePasswordRecovery,
                    onCancel: () => unawaited(_cancelPasswordRecovery()),
                    linkError: _recoveryLinkError,
                  )
                : Stack(
                    fit: StackFit.expand,
                    children: [
                      Offstage(
                        offstage: _showStartup,
                        child: CampusShell(
                          active: !_showStartup && _appearanceReady,
                          appearance: _appearance,
                          onAppearanceChanged: _setAppearance,
                        ),
                      ),
                      if (_showStartup)
                        Positioned.fill(
                          child: StartupScreen(
                            onComplete: () =>
                                setState(() => _showStartup = false),
                          ),
                        ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  Future<void> _restoreAppearance() async {
    final generation = ++_appearanceRestoreGeneration;
    final repository = ref.read(authenticationRepositoryProvider);
    final userId = repository?.currentUserId;
    if (mounted && (!_appearanceReady || _appearanceUserId != userId)) {
      setState(() => _appearanceReady = false);
    }
    try {
      await _readAppearance(generation, userId);
    } catch (error) {
      if (!mounted ||
          generation != _appearanceRestoreGeneration ||
          userId != ref.read(authenticationRepositoryProvider)?.currentUserId) {
        return;
      }
      debugPrint('Appearance restore failed: ${error.runtimeType}');
      AppTheme.roseGoldUnlocked.value = false;
      AppTheme.cleanUnlocked.value = false;
      AppTheme.showcaseLayoutEnabled.value = false;
      AppTheme.journalLayoutEnabled.value = false;
      AppTheme.atelierLayoutEnabled.value = true;
      setState(() {
        _appearance = AppAppearance.system;
        _appearanceUserId = userId;
        _appearanceReady = true;
        _animateAppearanceChanges = false;
      });
      _enableAppearanceAnimation(generation);
    }
  }

  Future<void> _readAppearance(int generation, String? userId) async {
    final preferences = await SharedPreferences.getInstance();
    final accountAppearanceKey = userId == null
        ? AppTheme.appearanceKey
        : AppTheme.accountKey(AppTheme.appearanceKey, userId);
    final stored = preferences.getString(accountAppearanceKey);
    final appearance = AppTheme.resolveAppearance(stored);
    // Remove obsolete device/account beta preferences without migrating unlocks.
    for (final key in preferences.getKeys().toList()) {
      if (key.startsWith(AppTheme.roseGoldUnlockKey) ||
          key.startsWith(AppTheme.cleanUnlockKey) ||
          key.startsWith(AppTheme.showcaseLayoutKey) ||
          key.startsWith(AppTheme.journalLayoutKey) ||
          key.startsWith(AppTheme.atelierLayoutKey)) {
        await preferences.remove(key);
      }
    }
    if (stored != null && stored != appearance.name) {
      await preferences.setString(accountAppearanceKey, appearance.name);
    }
    if (!mounted ||
        generation != _appearanceRestoreGeneration ||
        userId != ref.read(authenticationRepositoryProvider)?.currentUserId) {
      return;
    }
    AppTheme.roseGoldUnlocked.value = false;
    AppTheme.cleanUnlocked.value = false;
    AppTheme.showcaseLayoutEnabled.value = false;
    AppTheme.journalLayoutEnabled.value = false;
    AppTheme.atelierLayoutEnabled.value = true;
    setState(() {
      _appearance = appearance;
      _appearanceUserId = userId;
      _appearanceReady = true;
      _animateAppearanceChanges = false;
    });
    _enableAppearanceAnimation(generation);
  }

  void _enableAppearanceAnimation(int generation) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted &&
          _appearanceReady &&
          generation == _appearanceRestoreGeneration) {
        setState(() => _animateAppearanceChanges = true);
      }
    });
  }

  Future<void> _setAppearance(AppAppearance appearance) async {
    final userId = ref.read(authenticationRepositoryProvider)?.currentUserId;
    final generation = ++_appearanceRestoreGeneration;
    setState(() {
      _appearance = appearance;
      _animateAppearanceChanges = true;
    });
    final preferences = await SharedPreferences.getInstance();
    if (generation != _appearanceRestoreGeneration ||
        userId != ref.read(authenticationRepositoryProvider)?.currentUserId) {
      return;
    }
    final key = userId == null
        ? AppTheme.appearanceKey
        : AppTheme.accountKey(AppTheme.appearanceKey, userId);
    await preferences.setString(key, appearance.name);
  }

  Future<void> _clearAccountTheme() async {
    _appearanceRestoreGeneration++;
    if (mounted) setState(() => _appearanceReady = false);
    AppTheme.roseGoldUnlocked.value = false;
    AppTheme.cleanUnlocked.value = false;
    AppTheme.showcaseLayoutEnabled.value = false;
    AppTheme.journalLayoutEnabled.value = false;
    AppTheme.atelierLayoutEnabled.value = true;
    if (!mounted) return;
    setState(() => _appearance = AppAppearance.system);
    await _restoreAppearance();
  }

  Future<void> _handleInitialRecoveryLink(AppLinks appLinks) async {
    try {
      final uri = await appLinks.getInitialLink();
      if (uri != null) await _handleRecoveryLink(uri);
    } on Object {
      // A normal launch may have no initial link.
    }
  }

  Future<void> _handleRecoveryLink(Uri uri) async {
    if (uri.scheme != 'smartcampus' || uri.host != 'reset-password') return;
    final link = uri.toString();
    if (_lastRecoveryLink == link) return;
    _lastRecoveryLink = link;
    if (mounted) setState(() => _verifyingRecoveryLink = true);

    String? error;
    if (ref.read(authenticationRepositoryProvider) == null) {
      error = 'Supabase is not configured for this run.';
    } else {
      try {
        await Supabase.instance.client.auth.getSessionFromUrl(uri);
      } on AuthException {
        error = 'This recovery link is invalid or expired. Request a new link from the sign-in page.';
      } on Object {
        error = 'The recovery link could not be verified. Request a new link from the sign-in page.';
      }
    }

    if (!mounted || _lastRecoveryLink != link) return;
    setState(() {
      _showStartup = false;
      _recoveringPassword = true;
      _verifyingRecoveryLink = false;
      _recoveryLinkError = error;
    });
  }

  Future<String?> _completePasswordRecovery(String password) async {
    final repository = ref.read(authenticationRepositoryProvider);
    if (repository == null) return 'Supabase is not configured for this run.';
    try {
      await repository.completePasswordRecovery(password);
      return null;
    } on CampusAuthFailure catch (error) {
      return error.message;
    } on Object {
      return 'The password could not be updated. Request a new recovery link.';
    }
  }

  Future<void> _cancelPasswordRecovery() async {
    try {
      await ref.read(authenticationRepositoryProvider)?.signOut();
    } on Object {
      // The recovery screen can still close when remote sign-out fails.
    }
    if (mounted) setState(() => _recoveringPassword = false);
  }
}

/// Covers the existing Navigator during account preference restoration without
/// unmounting login forms or replaying the cold-start animation.
class _AppearanceLoadingCover extends StatelessWidget {
  const _AppearanceLoadingCover();
  @override
  Widget build(BuildContext context) => const Material(
    color: Color(0xFF141516),
    child: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(width: 72, height: 72, child: AppBrandLogo()),
          SizedBox(height: 24),
          SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ],
      ),
    ),
  );
}
