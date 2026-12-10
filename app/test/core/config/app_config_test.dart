import 'package:flutter_test/flutter_test.dart';
import 'package:uniserve_app/core/config/app_config.dart';

void main() {
  group('AppConfig', () {
    test('accepts an HTTPS Supabase URL and publishable key', () {
      const config = AppConfig(
        supabaseUrl: 'https://example.supabase.co',
        publishableKey: 'publishable-key',
      );

      expect(config.isSupabaseConfigured, isTrue);
    });

    test('rejects missing configuration', () {
      const config = AppConfig(supabaseUrl: '', publishableKey: '');

      expect(config.isSupabaseConfigured, isFalse);
    });

    test('rejects unchanged example configuration', () {
      const config = AppConfig(
        supabaseUrl: 'https://YOUR_PROJECT_REF.supabase.co',
        publishableKey: 'YOUR_SUPABASE_PUBLISHABLE_KEY',
      );
      expect(config.isSupabaseConfigured, isFalse);
    });

    test('rejects a non-HTTPS backend URL', () {
      const config = AppConfig(
        supabaseUrl: 'http://example.supabase.co',
        publishableKey: 'publishable-key',
      );

      expect(config.isSupabaseConfigured, isFalse);
    });
  });
}
