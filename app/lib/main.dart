import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'core/backend/app_bootstrap.dart';
import 'core/backend/backend_providers.dart';
import 'core/config/app_config.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  const config = AppConfig.fromEnvironment();
  final backendReady = await AppBootstrap.initialize(config);

  runApp(
    ProviderScope(
      overrides: [
        appConfigProvider.overrideWithValue(config),
        backendReadyProvider.overrideWithValue(backendReady),
      ],
      child: const SmartCampusApp(),
    ),
  );
}

