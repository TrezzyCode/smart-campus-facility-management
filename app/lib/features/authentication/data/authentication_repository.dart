import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/campus_profile.dart';

class CampusAuthFailure implements Exception {
  const CampusAuthFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

class AuthenticationRepository {
  AuthenticationRepository(this._client);

  static const _sessionOnlyKey = 'auth.session_only';
  static const _passwordRecoveryRedirect = 'smartcampus://reset-password';

  final SupabaseClient _client;

  bool get hasSession => _client.auth.currentUser != null;

  Stream<void> get passwordRecoveryEvents => _client.auth.onAuthStateChange
      .where((state) => state.event == AuthChangeEvent.passwordRecovery)
      .map((_) {});

  Future<CampusProfile?> restoreProfile() async {
    final preferences = await SharedPreferences.getInstance();
    if (preferences.getBool(_sessionOnlyKey) ?? false) {
      await preferences.remove(_sessionOnlyKey);
      await _client.auth.signOut();
      return null;
    }

    final user = _client.auth.currentUser;
    if (user == null) return null;

    try {
      final profile = await _loadProfile(user.id);
      if (!profile.isActive) {
        await _client.auth.signOut();
        return null;
      }
      return profile;
    } on Object {
      await _client.auth.signOut();
      rethrow;
    }
  }

  Future<CampusProfile> signIn({
    required String email,
    required String password,
    required CampusPortal portal,
    required bool rememberMe,
  }) async {
    try {
      final response = await _client.auth.signInWithPassword(
        email: email.trim().toLowerCase(),
        password: password,
      );
      final user = response.user;
      if (user == null) {
        throw const CampusAuthFailure('The sign-in response had no user.');
      }

      final profile = await _loadProfile(user.id);
      if (!profile.isActive) {
        await _client.auth.signOut();
        throw const CampusAuthFailure(
          'This campus account has been deactivated.',
        );
      }
      if (!profile.canUse(portal)) {
        await _client.auth.signOut();
        throw CampusAuthFailure(
          portal == CampusPortal.student
              ? 'This account does not have student access.'
              : 'This account does not have staff access.',
        );
      }

      final preferences = await SharedPreferences.getInstance();
      if (rememberMe) {
        await preferences.remove(_sessionOnlyKey);
      } else {
        await preferences.setBool(_sessionOnlyKey, true);
      }
      return profile;
    } on CampusAuthFailure {
      rethrow;
    } on AuthException catch (error) {
      throw CampusAuthFailure(_friendlyAuthMessage(error));
    } on PostgrestException {
      await _client.auth.signOut();
      throw const CampusAuthFailure(
        'Your account profile could not be loaded. Contact an administrator.',
      );
    }
  }

  Future<void> sendPasswordReset(String email) async {
    final normalizedEmail = email.trim().toLowerCase();
    if (!normalizedEmail.contains('@')) {
      throw const CampusAuthFailure('Enter your campus email first.');
    }
    if (normalizedEmail.endsWith('.test')) {
      throw const CampusAuthFailure(
        'Demo .test addresses cannot receive email. Reset this demo password '
        'in Supabase Authentication > Users, or use an account with a real '
        'email address.',
      );
    }

    try {
      await _client.auth.resetPasswordForEmail(
        normalizedEmail,
        redirectTo: _passwordRecoveryRedirect,
      );
    } on AuthException catch (error) {
      throw CampusAuthFailure(_friendlyAuthMessage(error));
    }
  }

  Future<void> completePasswordRecovery(String password) async {
    if (password.length < 8) {
      throw const CampusAuthFailure(
        'Use at least 8 characters for the new password.',
      );
    }
    try {
      await _client.auth.updateUser(UserAttributes(password: password));
      await signOut();
    } on AuthException catch (error) {
      throw CampusAuthFailure(_friendlyAuthMessage(error));
    }
  }

  Future<void> signOut() async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.remove(_sessionOnlyKey);
    await _client.auth.signOut();
  }

  Future<CampusProfile> _loadProfile(String userId) async {
    final json = await _client
        .from('profiles')
        .select('id,email,full_name,role,is_active')
        .eq('id', userId)
        .single();
    return CampusProfile.fromJson(json);
  }

  String _friendlyAuthMessage(AuthException error) {
    final message = error.message.toLowerCase();
    final code = error.code?.toLowerCase();
    if (code == 'email_address_not_authorized' ||
        message.contains('email address not authorized')) {
      return 'Supabase can only email project Team members until custom SMTP '
          'is configured.';
    }
    if (code == 'over_email_send_rate_limit' ||
        message.contains('email rate limit')) {
      return 'The project email limit has been reached. Wait before trying '
          'again.';
    }
    if (message.contains('invalid login credentials')) {
      return 'Incorrect campus email or password.';
    }
    if (message.contains('email not confirmed')) {
      return 'Confirm this email account before signing in.';
    }
    if (message.contains('rate limit')) {
      return 'Too many attempts. Wait a moment and try again.';
    }
    return 'Campus authentication is unavailable. Please try again.';
  }
}
