import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/backend_providers.dart';
import '../data/authentication_repository.dart';

final authenticationRepositoryProvider = Provider<AuthenticationRepository?>((
  ref,
) {
  final client = ref.watch(supabaseClientProvider);
  return client == null ? null : AuthenticationRepository(client);
});
