import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/status.dart' as ws_status;
import 'package:web_socket_channel/web_socket_channel.dart';

import 'socket_client.dart';

const String webSocketUrl = String.fromEnvironment(
  'SOCKET_URL',
  defaultValue: 'ws://192.168.1.3:8080',
);

/// Plain WebSocket transport, using `web_socket_channel`.
class WebSocketClient extends SocketClient {
  WebSocketClient({this.url = webSocketUrl});

  final String url;

  WebSocketChannel? _channel;
  StreamSubscription? _subscription;

  @override
  String get name => 'WebSocket';

  @override
  Future<void> connect() async {
    if (status == SocketStatus.connecting || isConnected) {
      return;
    }

    setStatus(SocketStatus.connecting);
    try {
      final channel = WebSocketChannel.connect(Uri.parse(url));
      await channel.ready;
      _channel = channel;
      setStatus(SocketStatus.connected);

      _subscription = channel.stream.listen(
        dispatch,
        onError: (Object error) {
          debugPrint('[$name] error: $error');
          setStatus(SocketStatus.error);
        },
        onDone: () {
          debugPrint('[$name] closed: code=${channel.closeCode}, reason=${channel.closeReason}');
          _channel = null;
          _subscription = null;
          if (status != SocketStatus.error) {
            setStatus(SocketStatus.disconnected);
          }
        },
      );
    } on Object catch (e) {
      debugPrint('[$name] connect failed: $e');
      _channel = null;
      setStatus(SocketStatus.error);
    }
  }

  @override
  bool send(dynamic message) {
    final channel = _channel;
    if (channel == null || !isConnected) {
      debugPrint('[$name] send skipped, status: ${status.name}');
      return false;
    }
    channel.sink.add(message);
    debugPrint('[$name] sent: $message');
    return true;
  }

  @override
  Future<void> disconnect() async {
    await _subscription?.cancel();
    _subscription = null;
    await _channel?.sink.close(ws_status.normalClosure);
    _channel = null;
    setStatus(SocketStatus.disconnected);
  }
}
