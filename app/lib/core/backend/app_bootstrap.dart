import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/app_config.dart';

abstract final class AppBootstrap {
  static Future<bool> initialize(AppConfig config) async {
    if (!config.isSupabaseConfigured) return false;

    await Supabase.initialize(
      url: config.supabaseUrl,
      publishableKey: config.publishableKey,
      authOptions: const FlutterAuthClientOptions(detectSessionInUri: false),
    );
    return true;
  }
}
