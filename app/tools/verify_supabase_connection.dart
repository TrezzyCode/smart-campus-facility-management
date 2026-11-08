import 'dart:convert';
import 'dart:io';

Future<void> main(List<String> arguments) async {
  final configPath = arguments.isEmpty
      ? 'config/app_config.local.json'
      : arguments.single;
  final configFile = File(configPath);

  if (!configFile.existsSync()) {
    stderr.writeln('Supabase config was not found at $configPath.');
    exitCode = 2;
    return;
  }

  final config = jsonDecode(await configFile.readAsString());
  if (config is! Map<String, dynamic>) {
    stderr.writeln('Supabase config must be a JSON object.');
    exitCode = 2;
    return;
  }

  final url = config['SUPABASE_URL'] as String? ?? '';
  final publishableKey = config['SUPABASE_PUBLISHABLE_KEY'] as String? ?? '';
  final uri = Uri.tryParse(url);
  if (uri == null ||
      !uri.isScheme('https') ||
      uri.host.isEmpty ||
      publishableKey.trim().isEmpty) {
    stderr.writeln('Supabase URL or publishable key is invalid.');
    exitCode = 2;
    return;
  }

  final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  try {
    final request = await client.getUrl(uri.resolve('/auth/v1/settings'));
    request.headers.set('apikey', publishableKey);
    final response = await request.close();
    await response.drain<void>();

    if (response.statusCode >= 200 && response.statusCode < 300) {
      stdout.writeln('Supabase project connection succeeded.');
      return;
    }

    stderr.writeln(
      'Supabase Auth API returned HTTP ${response.statusCode}. '
      'Check the project URL and publishable key.',
    );
    exitCode = 1;
  } on SocketException catch (error) {
    stderr.writeln('Could not reach Supabase: ${error.message}');
    exitCode = 1;
  } finally {
    client.close(force: true);
  }
}
