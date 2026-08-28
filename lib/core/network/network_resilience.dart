import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';

/// Central network state and retry policy used by data services.
/// It does not pretend to make a connection available: a request is still
/// considered failed when the backend is unreachable. The class only gives
/// the UI a reliable online/offline hint and a bounded retry mechanism.
class NetworkResilience {
  NetworkResilience._();

  static final Connectivity _connectivity = Connectivity();
  static StreamSubscription<List<ConnectivityResult>>? _subscription;
  static final StreamController<bool> _controller =
      StreamController<bool>.broadcast();

  static bool _online = true;
  static bool get isOnline => _online;
  static Stream<bool> get onlineStream => _controller.stream;

  static Future<void> initialize() async {
    if (_subscription != null) return;
    try {
      final results = await _connectivity.checkConnectivity();
      _setOnline(_hasConnection(results));
    } catch (_) {
      // Keep optimistic state. The real request remains authoritative.
    }

    _subscription = _connectivity.onConnectivityChanged.listen(
      (results) => _setOnline(_hasConnection(results)),
      onError: (_) => _setOnline(false),
    );
  }

  static bool _hasConnection(List<ConnectivityResult> results) {
    return results.any((result) => result != ConnectivityResult.none);
  }

  static void _setOnline(bool value) {
    if (_online == value) return;
    _online = value;
    if (!_controller.isClosed) _controller.add(value);
  }

  static Future<T> retry<T>(
    Future<T> Function() operation, {
    int attempts = 3,
    Duration initialDelay = const Duration(milliseconds: 500),
  }) async {
    Object? lastError;

    for (var attempt = 0; attempt < attempts; attempt++) {
      try {
        return await operation();
      } catch (error) {
        lastError = error;
        if (attempt == attempts - 1) rethrow;
        await Future<void>.delayed(initialDelay * (1 << attempt));
      }
    }

    throw lastError ?? StateError('Network request failed.');
  }
}
