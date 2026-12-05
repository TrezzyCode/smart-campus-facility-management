import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/app_config.dart';

final appConfigProvider = Provider<AppConfig>(
  (ref) => throw StateError('AppConfig has not been initialized.'),
);

final backendReadyProvider = Provider<bool>((ref) => false);

final supabaseClientProvider = Provider<SupabaseClient?>((ref) {
  if (!ref.watch(backendReadyProvider)) return null;
  return Supabase.instance.client;
});

/// Recreate account-scoped repositories on sign-out / account replacement,
/// including a direct account switch without an intermediate login screen.
final backendAccountIdProvider = Provider<String?>((ref) {
  final client = ref.watch(supabaseClientProvider);
  final id = client?.auth.currentUser?.id;
  final subscription = client?.auth.onAuthStateChange.listen((event) {
    if (event.session?.user.id != id) ref.invalidateSelf();
  });
  ref.onDispose(() => subscription?.cancel());
  return id;
});
