import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/theme/app_theme.dart';
import 'features/authentication/application/authentication_providers.dart';
import 'features/authentication/data/authentication_repository.dart';
import 'features/authentication/presentation/password_recovery_page.dart';
import 'features/campus/presentation/campus_shell.dart';
import 'features/campus/presentation/startup_screen.dart';

class SmartCampusApp extends ConsumerStatefulWidget {
  const SmartCampusApp({super.key});

  @override
  ConsumerState<SmartCampusApp> createState() => _SmartCampusAppState();
}

class _SmartCampusAppState extends ConsumerState<SmartCampusApp> {
  ThemeMode _themeMode = ThemeMode.system;
  bool _showStartup = true;
  bool _recoveringPassword = false;
  StreamSubscription<void>? _passwordRecoverySubscription;

  @override
  void initState() {
    super.initState();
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
    return MaterialApp(
      title: 'Smart Campus',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: _themeMode,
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
              themeMode: _themeMode,
              onThemeModeChanged: (mode) => setState(() => _themeMode = mode),
            ),
    );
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
