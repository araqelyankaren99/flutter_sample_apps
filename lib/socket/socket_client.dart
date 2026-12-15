import 'package:flutter/foundation.dart';

enum SocketStatus { disconnected, connecting, connected, error }

typedef SocketMessageListener = void Function(dynamic message);

/// Common API for every realtime transport (WebSocket, Socket.IO, SockJS).
///
/// Subclasses implement [connect], [send] and [disconnect], and report state
/// through [setStatus] and incoming messages through [dispatch].
abstract class SocketClient {
  final List<SocketMessageListener> _listeners = [];

  SocketStatus _status = SocketStatus.disconnected;

  /// Short label used in logs.
  String get name;

  SocketStatus get status => _status;

  bool get isConnected => _status == SocketStatus.connected;

  Future<void> connect();

  /// Sends [message]; returns false when not connected.
  bool send(dynamic message);

  Future<void> disconnect();

  void addListener(SocketMessageListener listener) => _listeners.add(listener);

  void removeListener(SocketMessageListener listener) => _listeners.remove(listener);

  @protected
  void setStatus(SocketStatus newStatus) {
    if (_status == newStatus) {
      return;
    }
    debugPrint('[$name] status changed: ${_status.name} -> ${newStatus.name}');
    _status = newStatus;
  }

  @protected
  void dispatch(dynamic message) {
    debugPrint('[$name] received: $message');
    for (final listener in List.of(_listeners)) {
      listener(message);
    }
  }
}
