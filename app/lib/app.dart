import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/theme/app_theme.dart';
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

class _UniServeAppState extends ConsumerState<UniServeApp>
    with WidgetsBindingObserver {
  static const _startupReplayAfter = Duration(seconds: 4);

  AppAppearance _appearance = AppAppearance.system;
  int _appearanceRestoreGeneration = 0;
  bool _showStartup = true;
  bool _replayStartup = false;
  int _startupGeneration = 0;
  DateTime? _backgroundedAt;
  bool _recoveringPassword = false;
  bool _verifyingRecoveryLink = false;
  String? _recoveryLinkError;
  String? _lastRecoveryLink;
  StreamSubscription<Uri>? _recoveryLinkSubscription;
  StreamSubscription<AuthState>? _authStateSubscription;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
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
        if (mounted) setState(() => _appearance = AppAppearance.system);
        unawaited(_restoreAppearance());
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _recoveryLinkSubscription?.cancel();
    _authStateSubscription?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _backgroundedAt = DateTime.now();
    } else if (state == AppLifecycleState.resumed) {
      final backgroundedAt = _backgroundedAt;
      _backgroundedAt = null;
      if (backgroundedAt == null ||
          _recoveringPassword ||
          _verifyingRecoveryLink) {
        return;
      }
      // A muted ticker can otherwise jump to its end on resume.
      if (_showStartup) {
        setState(() => _startupGeneration++);
        return;
      }
      if (DateTime.now().difference(backgroundedAt) < _startupReplayAfter) {
        return;
      }
      setState(() {
        _startupGeneration++;
        _replayStartup = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final signatureTheme = _appearance == AppAppearance.uniserve;
    final roseGoldTheme = _appearance == AppAppearance.roseGold;
    final cleanTheme = _appearance == AppAppearance.clean;
    return MaterialApp(
      title: 'UniServe',
      debugShowCheckedModeBanner: false,
      theme: signatureTheme
          ? AppTheme.uniserve
          : roseGoldTheme
          ? AppTheme.roseGold
          : cleanTheme
          ? AppTheme.clean
          : AppTheme.light,
      darkTheme: signatureTheme
          ? AppTheme.uniserve
          : roseGoldTheme
          ? AppTheme.roseGold
          : cleanTheme
          ? AppTheme.clean
          : AppTheme.dark,
      themeMode: _appearance.themeMode,
      themeAnimationDuration: const Duration(milliseconds: 220),
      themeAnimationCurve: Curves.easeOutCubic,
      builder: (context, child) => Stack(
        children: [
          ?child,
          if (_replayStartup && !_recoveringPassword && !_verifyingRecoveryLink)
            Positioned.fill(
              child: StartupScreen(
                key: ValueKey(_startupGeneration),
                onComplete: () => setState(() => _replayStartup = false),
              ),
            ),
        ],
      ),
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
          : _showStartup
          ? StartupScreen(
              key: ValueKey(_startupGeneration),
              onComplete: () => setState(() => _showStartup = false),
            )
          : CampusShell(
              appearance: _appearance,
              onAppearanceChanged: _setAppearance,
            ),
    );
  }

  Future<void> _restoreAppearance() async {
    final generation = ++_appearanceRestoreGeneration;
    final preferences = await SharedPreferences.getInstance();
    final repository = ref.read(authenticationRepositoryProvider);
    final userId = repository?.currentUserId;
    final accountAppearanceKey = userId == null
        ? AppTheme.appearanceKey
        : AppTheme.accountKey(AppTheme.appearanceKey, userId);
    var roseGoldUnlocked = userId != null
        ? preferences.getBool(
                AppTheme.accountKey(AppTheme.roseGoldUnlockKey, userId),
              ) ??
              false
        : false;
    final cleanUnlocked = userId != null
        ? preferences.getBool(
                AppTheme.accountKey(AppTheme.cleanUnlockKey, userId),
              ) ??
              false
        : false;

    // Migrate the old device-wide flag to the currently signed-in account once.
    if (userId != null &&
        !roseGoldUnlocked &&
        (preferences.getBool(AppTheme.roseGoldUnlockKey) ?? false)) {
      roseGoldUnlocked = true;
      await preferences.setBool(
        AppTheme.accountKey(AppTheme.roseGoldUnlockKey, userId),
        true,
      );
      await preferences.remove(AppTheme.roseGoldUnlockKey);
    }

    if (generation != _appearanceRestoreGeneration ||
        userId != ref.read(authenticationRepositoryProvider)?.currentUserId) {
      return;
    }
    AppTheme.roseGoldUnlocked.value = roseGoldUnlocked;
    AppTheme.cleanUnlocked.value = cleanUnlocked;
    final stored = preferences.getString(accountAppearanceKey);
    final appearance = AppTheme.resolveAppearance(
      stored,
      roseGoldUnlocked: roseGoldUnlocked,
      cleanUnlocked: cleanUnlocked,
    );
    if (mounted) {
      setState(() => _appearance = appearance);
    }
  }

  Future<void> _setAppearance(AppAppearance appearance) async {
    if (appearance == AppAppearance.roseGold &&
        !AppTheme.roseGoldUnlocked.value) {
      return;
    }
    if (appearance == AppAppearance.clean && !AppTheme.cleanUnlocked.value) {
      return;
    }
    final userId = ref.read(authenticationRepositoryProvider)?.currentUserId;
    if (userId == null &&
        (appearance == AppAppearance.clean ||
            appearance == AppAppearance.roseGold)) {
      return;
    }
    _appearanceRestoreGeneration++;
    setState(() => _appearance = appearance);
    final preferences = await SharedPreferences.getInstance();
    if (userId != ref.read(authenticationRepositoryProvider)?.currentUserId) {
      return;
    }
    final key = userId == null
        ? AppTheme.appearanceKey
        : AppTheme.accountKey(AppTheme.appearanceKey, userId);
    await preferences.setString(key, appearance.name);
  }

  Future<void> _clearAccountTheme() async {
    _appearanceRestoreGeneration++;
    AppTheme.roseGoldUnlocked.value = false;
    AppTheme.cleanUnlocked.value = false;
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
      _replayStartup = false;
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
