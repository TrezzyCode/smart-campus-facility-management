import 'dart:typed_data';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/notifications/push_registration.dart';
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
  String? get currentUserId => _client.auth.currentUser?.id;
  Stream<AuthState> get authStateChanges => _client.auth.onAuthStateChange;

  Future<CampusProfile> currentProfile() async {
    final user = _client.auth.currentUser;
    if (user == null) throw const CampusAuthFailure('Sign in to continue.');
    return _loadProfile(user.id);
  }

  String? avatarUrl(String? path) => path == null || path.isEmpty
      ? null
      : _client.storage.from('avatars').getPublicUrl(path);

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

  Future<void> updateSignedInPassword(String password) async {
    if (_client.auth.currentUser == null) {
      throw const CampusAuthFailure('Sign in to change your password.');
    }
    if (password.length < 8) {
      throw const CampusAuthFailure(
        'Use at least 8 characters for the new password.',
      );
    }
    try {
      await _client.auth.updateUser(UserAttributes(password: password));
    } on AuthException catch (error) {
      throw CampusAuthFailure(_friendlyAuthMessage(error));
    }
  }

  Future<void> signOut() async {
    await PushRegistration.instance.unregisterCurrentAccount();
    final preferences = await SharedPreferences.getInstance();
    await preferences.remove(_sessionOnlyKey);
    await _client.auth.signOut();
  }

  Future<CampusProfile> updateProfile({required String fullName}) async {
    final user = _client.auth.currentUser;
    if (user == null) throw const CampusAuthFailure('Sign in to continue.');
    final cleaned = fullName.trim();
    if (cleaned.length < 2) {
      throw const CampusAuthFailure(
        'Enter at least 2 characters for your name.',
      );
    }
    try {
      await _client
          .from('profiles')
          .update({'full_name': cleaned})
          .eq('id', user.id);
      return await _loadProfile(user.id);
    } on PostgrestException {
      throw const CampusAuthFailure('Your profile name could not be saved.');
    }
  }

  Future<CampusProfile> uploadAvatar({
    required Uint8List bytes,
    required String extension,
  }) async {
    final user = _client.auth.currentUser;
    if (user == null) throw const CampusAuthFailure('Sign in to continue.');
    if (bytes.length > 5 * 1024 * 1024) {
      throw const CampusAuthFailure('Choose an image smaller than 5 MB.');
    }
    final normalized = switch (extension.toLowerCase()) {
      'png' => 'png',
      'webp' => 'webp',
      _ => 'jpg',
    };
    final contentType = normalized == 'png'
        ? 'image/png'
        : normalized == 'webp'
        ? 'image/webp'
        : 'image/jpeg';
    final path = '${user.id}/profile.$normalized';
    try {
      await _client.storage
          .from('avatars')
          .uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(
              cacheControl: '3600',
              upsert: true,
              contentType: contentType,
            ),
          );
      await _client
          .from('profiles')
          .update({'avatar_path': path})
          .eq('id', user.id);
      return await _loadProfile(user.id);
    } on StorageException {
      throw const CampusAuthFailure(
        'Could not upload your profile photo. Please try again or contact support.',
      );
    } on PostgrestException {
      throw const CampusAuthFailure(
        'The avatar could not be linked to your profile.',
      );
    }
  }

  Future<CampusProfile> _loadProfile(String userId) async {
    final json = await _client
        .from('profiles')
        .select('id,email,full_name,role,is_active,avatar_path')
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
