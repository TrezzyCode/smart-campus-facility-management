import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

class _UniServeAppState extends ConsumerState<UniServeApp> {
  static const _appearanceKey = 'uniserve.appearance';
  AppAppearance _appearance = AppAppearance.system;
  bool _showStartup = true;
  bool _recoveringPassword = false;
  StreamSubscription<void>? _passwordRecoverySubscription;

  @override
  void initState() {
    super.initState();
    unawaited(_restoreAppearance());
    final repository = ref.read(authenticationRepositoryProvider);
    _passwordRecoverySubscription = repository?.passwordRecoveryEvents.listen((
      event,
    ) {
      if (mounted) {
        setState(() {
          _showStartup = false;
          _recoveringPassword = true;
        });
      }
    });
  }

  @override
  void dispose() {
    _passwordRecoverySubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final signatureTheme = _appearance == AppAppearance.uniserve;
    return MaterialApp(
      title: 'UniServe',
      debugShowCheckedModeBanner: false,
      theme: signatureTheme ? AppTheme.uniserve : AppTheme.light,
      darkTheme: signatureTheme ? AppTheme.uniserve : AppTheme.dark,
      themeMode: _appearance.themeMode,
      themeAnimationDuration: const Duration(milliseconds: 220),
      themeAnimationCurve: Curves.easeOutCubic,
      home: _recoveringPassword
          ? PasswordRecoveryPage(
              onSubmit: _completePasswordRecovery,
              onCancel: () => unawaited(_cancelPasswordRecovery()),
            )
          : _showStartup
          ? StartupScreen(
              onComplete: () => setState(() => _showStartup = false),
            )
          : CampusShell(
              appearance: _appearance,
              onAppearanceChanged: _setAppearance,
            ),
    );
  }

  Future<void> _restoreAppearance() async {
    final preferences = await SharedPreferences.getInstance();
    final stored = preferences.getString(_appearanceKey);
    final appearance = AppAppearance.values.where(
      (item) => item.name == stored,
    );
    if (appearance.isNotEmpty && mounted) {
      setState(() => _appearance = appearance.first);
    }
  }

  Future<void> _setAppearance(AppAppearance appearance) async {
    setState(() => _appearance = appearance);
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(_appearanceKey, appearance.name);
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
