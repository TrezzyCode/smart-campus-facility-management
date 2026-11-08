import 'package:flutter/material.dart';

import 'core/theme/app_theme.dart';
import 'features/campus/presentation/campus_shell.dart';
import 'features/campus/presentation/startup_screen.dart';

class SmartCampusApp extends StatefulWidget {
  const SmartCampusApp({super.key});

  @override
  State<SmartCampusApp> createState() => _SmartCampusAppState();
}

class _SmartCampusAppState extends State<SmartCampusApp> {
  ThemeMode _themeMode = ThemeMode.system;
  bool _showStartup = true;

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
      home: _showStartup
          ? StartupScreen(onComplete: () => setState(() => _showStartup = false))
          : CampusShell(
              themeMode: _themeMode,
              onThemeModeChanged: (mode) => setState(() => _themeMode = mode),
            ),
    );
  }
}
