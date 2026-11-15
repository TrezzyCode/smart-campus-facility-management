import 'dart:async';
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Registers only the current Supabase account's Android device token.
class PushRegistration {
  PushRegistration._();

  static final instance = PushRegistration._();

  FirebaseMessaging? _messaging;
  SupabaseClient? _client;
  StreamSubscription<AuthState>? _authSubscription;
  StreamSubscription<String>? _tokenSubscription;
  StreamSubscription<RemoteMessage>? _openedSubscription;
  String? _installationId;
  bool _signingOut = false;
  Future<void>? _pendingSave;
  final openedKind = ValueNotifier<String?>(null);

  Future<void> start(SupabaseClient client) async {
    if (!Platform.isAndroid || _client != null) return;
    try {
      if (Firebase.apps.isEmpty) await Firebase.initializeApp();
      _messaging = FirebaseMessaging.instance;
      _client = client;
      _authSubscription = client.auth.onAuthStateChange.listen((state) {
        if (state.event == AuthChangeEvent.signedIn ||
            state.event == AuthChangeEvent.tokenRefreshed) {
          unawaited(registerCurrentAccount());
        } else if (state.event == AuthChangeEvent.signedOut) {
          unawaited(_messaging?.unregister());
        }
      });
      _tokenSubscription = _messaging!.onRegistered.listen((installationId) {
        _installationId = installationId;
        _pendingSave = _saveInstallationId(installationId);
      });
      _openedSubscription = FirebaseMessaging.onMessageOpenedApp.listen(
        _handleOpenedMessage,
      );
      final initialMessage = await _messaging!.getInitialMessage();
      if (initialMessage != null) _handleOpenedMessage(initialMessage);
      if (client.auth.currentUser != null) {
        await registerCurrentAccount();
      }
    } on Object catch (error) {
      // Until google-services.json and Migration 20 are installed, the rest of
      // UniServe stays usable with its existing in-app notifications.
      debugPrint('Push registration unavailable: ${error.runtimeType}');
    }
  }

  void _handleOpenedMessage(RemoteMessage message) {
    final kind = message.data['kind'];
    if (kind == 'announcement' ||
        kind == 'booking_reminder' ||
        kind == 'community_message' ||
        kind == 'direct_message') {
      openedKind.value = kind;
    }
  }

  Future<void> registerCurrentAccount() async {
    final client = _client;
    final messaging = _messaging;
    final userId = client?.auth.currentUser?.id;
    if (client == null || messaging == null || userId == null) return;
    _signingOut = false;
    try {
      final permission = await messaging.requestPermission();
      if (permission.authorizationStatus == AuthorizationStatus.denied) return;
      if (client.auth.currentUser?.id != userId) return;
      await messaging.register();
    } on Object catch (error) {
      debugPrint('Push token could not be registered: ${error.runtimeType}');
    }
  }

  Future<void> _saveInstallationId(String installationId) async {
    final client = _client;
    final userId = client?.auth.currentUser?.id;
    if (client == null || userId == null || _signingOut) return;
    try {
      if (client.auth.currentUser?.id != userId || _signingOut) return;
      await client.rpc(
        'register_push_token',
        params: {'device_token': installationId},
      );
    } on Object catch (error) {
      debugPrint('Push ID could not be registered: ${error.runtimeType}');
    }
  }

  Future<void> unregisterCurrentAccount() async {
    final client = _client;
    final messaging = _messaging;
    if (client == null || messaging == null) return;
    _signingOut = true;
    try {
      await _pendingSave;
      final token = _installationId;
      if (token != null && client.auth.currentUser != null) {
        await client.rpc(
          'unregister_push_token',
          params: {'device_token': token},
        );
      }
    } on Object catch (error) {
      debugPrint('Push token could not be removed: ${error.runtimeType}');
    } finally {
      try {
        await messaging.unregister();
        _installationId = null;
      } on Object {
        // Supabase sign-out must still work without Google Play services.
      }
    }
  }

  void dispose() {
    _authSubscription?.cancel();
    _tokenSubscription?.cancel();
    _openedSubscription?.cancel();
  }
}
