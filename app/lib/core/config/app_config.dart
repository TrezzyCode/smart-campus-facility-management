class AppConfig {
  const AppConfig({required this.supabaseUrl, required this.publishableKey});

  const AppConfig.fromEnvironment()
    : supabaseUrl = const String.fromEnvironment('SUPABASE_URL'),
      publishableKey = const String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');

  final String supabaseUrl;
  final String publishableKey;

  bool get isSupabaseConfigured {
    final uri = Uri.tryParse(supabaseUrl);
    return uri != null &&
        uri.isScheme('https') &&
        uri.host.isNotEmpty &&
        publishableKey.trim().isNotEmpty &&
        !uri.host.toUpperCase().contains('YOUR_PROJECT') &&
        !publishableKey.trim().toUpperCase().startsWith('YOUR_');
  }
}
