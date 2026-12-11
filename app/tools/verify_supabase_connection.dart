import 'dart:async';
import 'dart:convert';
import 'dart:io';

// This standalone CLI also runs before pub get or outside a package workspace.
// ignore: avoid_relative_lib_imports
import '../lib/core/config/app_config.dart';

Future<void> main(List<String> arguments) async {
  if (arguments.length > 1) {
    stderr.writeln(
      'Usage: dart run tools/verify_supabase_connection.dart [config.json]',
    );
    exitCode = 2;
    return;
  }
  // Resolve the default beside this project, regardless of the terminal folder.
  final file = arguments.isEmpty
      ? File.fromUri(Platform.script.resolve('../config/app_config.local.json'))
      : File(arguments.single);
  Map<String, dynamic> values;
  try {
    final decoded = jsonDecode(await file.readAsString());
    if (decoded is! Map<String, dynamic>) throw const FormatException();
    values = decoded;
  } on FileSystemException {
    stderr.writeln(
      'Create app/config/app_config.local.json with your project URL and client key.',
    );
    exitCode = 2;
    return;
  } on FormatException {
    stderr.writeln('Client configuration must be a valid JSON object.');
    exitCode = 2;
    return;
  }
  final rawUrl = values['SUPABASE_URL'];
  final rawKey = values['SUPABASE_PUBLISHABLE_KEY'];
  final url = rawUrl is String ? rawUrl.trim() : '';
  final key = rawKey is String ? rawKey.trim() : '';
  if (key.contains(RegExp(r'[\r\n]')) ||
      !AppConfig(supabaseUrl: url, publishableKey: key).isSupabaseConfigured) {
    stderr.writeln(
      'Replace the URL/key placeholders with your Supabase client settings.',
    );
    exitCode = 2;
    return;
  }
  var serverKey = key.startsWith('sb_secret_');
  if (key.startsWith('eyJ') && key.split('.').length == 3) {
    try {
      final payload = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(key.split('.')[1]))),
      );
      serverKey =
          serverKey || (payload is Map && payload['role'] == 'service_role');
    } on FormatException {
      stderr.writeln('Client key is malformed. Check Supabase API Keys.');
      exitCode = 2;
      return;
    }
  }
  if (serverKey) {
    stderr.writeln(
      'Use a client publishable/anon key. Server secrets are not accepted.',
    );
    exitCode = 2;
    return;
  }
  const timeout = Duration(seconds: 15);
  final client = HttpClient()..connectionTimeout = timeout;
  try {
    final request = await client
        .getUrl(Uri.parse(url).resolve('/auth/v1/settings'))
        .timeout(timeout);
    request.headers.set('apikey', key);
    final response = await request.close().timeout(timeout);
    await response.drain<void>().timeout(timeout);
    if (response.statusCode >= 200 && response.statusCode < 300) {
      stdout.writeln('Supabase project connection succeeded.');
    } else {
      stderr.writeln(
        'Supabase Auth API returned HTTP ${response.statusCode}. Check the project URL/key and project availability.',
      );
      exitCode = 1;
    }
  } on TimeoutException {
    stderr.writeln(
      'Supabase request timed out. Check network, proxy and project availability.',
    );
    exitCode = 1;
  } on HandshakeException {
    stderr.writeln(
      'Supabase TLS connection failed. Check the clock, certificate trust and proxy.',
    );
    exitCode = 1;
  } on SocketException {
    stderr.writeln(
      'Could not reach Supabase. Check the internet connection, DNS and project URL.',
    );
    exitCode = 1;
  } on HttpException {
    stderr.writeln(
      'Supabase HTTP connection failed. Check the network and project availability.',
    );
    exitCode = 1;
  } finally {
    client.close(force: true);
  }
}
