import 'dart:async';

import 'package:flutter/widgets.dart';

/// One account-scoped authoritative snapshot shared by all badge consumers.
/// Realtime is an invalidation hint, never a competing source of cached rows.
class ReconciledFeed<T> with WidgetsBindingObserver {
  ReconciledFeed({
    required this.fetch,
    required this.changes,
    required this.isCurrentAccount,
    this.interval = const Duration(seconds: 30),
  }) {
    stream = Stream<T>.multi((listener) {
      if (_disposed || !isCurrentAccount()) {
        listener.close();
        return;
      }
      _listeners.add(listener);
      if (_hasValue && isCurrentAccount()) listener.add(_value as T);
      if (_listeners.length == 1) _start();
      listener.onCancel = () {
        _listeners.remove(listener);
        if (_listeners.isEmpty) _stop();
      };
    }, isBroadcast: true);
  }

  final Future<T> Function() fetch;
  final Stream<Object?> Function() changes;
  final bool Function() isCurrentAccount;
  final Duration interval;
  late final Stream<T> stream;
  final Set<MultiStreamController<T>> _listeners = {};
  StreamSubscription<Object?>? _subscription;
  Timer? _timer;
  T? _value;
  bool _hasValue = false;
  bool _dirty = false;
  bool _disposed = false;
  bool _foreground = true;
  bool _observing = false;
  Future<void>? _refreshing;

  void _start() {
    if (_disposed) return;
    WidgetsBinding.instance.addObserver(this);
    _observing = true;
    _foreground =
        WidgetsBinding.instance.lifecycleState == null ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    _subscription = changes().listen(
      (_) => _quietRefresh(),
      onError: (Object _) {
        _quietRefresh(); // The foreground REST fallback still works without WS.
      },
    );
    _timer = Timer.periodic(interval, (_) {
      if (_foreground) _quietRefresh();
    });
    _quietRefresh();
  }

  void _quietRefresh() {
    if (_disposed || !_foreground || !isCurrentAccount()) return;
    unawaited(refresh().catchError((Object _) {}));
  }

  /// A write arriving during an older fetch forces a second, serialized fetch.
  Future<void> refresh() {
    if (_disposed || !isCurrentAccount()) return Future.value();
    _dirty = true;
    return _refreshing ??= _drain().whenComplete(() => _refreshing = null);
  }

  Future<void> _drain() async {
    while (_dirty && !_disposed && isCurrentAccount()) {
      _dirty = false;
      try {
        final value = await fetch().timeout(const Duration(seconds: 12));
        // A mutation invalidated this request while it was in flight.
        if (_dirty) continue;
        if (_disposed || !isCurrentAccount()) return;
        _value = value;
        _hasValue = true;
        for (final listener in _listeners.toList()) {
          listener.add(value);
        }
      } catch (error, stack) {
        if (_dirty) continue;
        if (!_disposed && isCurrentAccount() && !_hasValue) {
          for (final listener in _listeners.toList()) {
            listener.addError(error, stack);
          }
        }
        rethrow;
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (_foreground) _quietRefresh();
  }

  void _stop() {
    if (_observing) {
      WidgetsBinding.instance.removeObserver(this);
      _observing = false;
    }
    _timer?.cancel();
    _timer = null;
    unawaited(_subscription?.cancel());
    _subscription = null;
  }

  void dispose() {
    _disposed = true;
    _stop();
    for (final listener in _listeners.toList()) {
      listener.close();
    }
    _listeners.clear();
    _value = null;
    _hasValue = false;
  }
}
