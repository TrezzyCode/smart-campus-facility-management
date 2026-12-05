import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'core/backend/app_bootstrap.dart';
import 'core/backend/backend_providers.dart';
import 'core/config/app_config.dart';
import 'core/notifications/push_registration.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks([
      'React Bits GradientWaves',
    ], await rootBundle.loadString('docs/licenses/REACT_BITS_LICENSE.md'));
    for (final family in ['inter', 'newsreader', 'notosanssc', 'notoserifsc']) {
      yield LicenseEntryWithLineBreaks([
        family,
      ], await rootBundle.loadString('assets/fonts/$family-OFL.txt'));
    }
    yield LicenseEntryWithLineBreaks([
      'Lucide',
    ], await rootBundle.loadString('docs/licenses/LUCIDE_LICENSE.txt'));
  });

  const config = AppConfig.fromEnvironment();
  final backendReady = await AppBootstrap.initialize(config);
  if (backendReady) {
    unawaited(PushRegistration.instance.start(Supabase.instance.client));
  }

  runApp(
    ProviderScope(
      overrides: [
        appConfigProvider.overrideWithValue(config),
        backendReadyProvider.overrideWithValue(backendReady),
      ],
      child: const UniServeApp(),
    ),
  );
}
