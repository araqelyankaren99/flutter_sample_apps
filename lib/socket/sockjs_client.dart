import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/status.dart' as ws_status;
import 'package:web_socket_channel/web_socket_channel.dart';

import 'socket_client.dart';

const String sockJsUrl = String.fromEnvironment(
  'SOCKJS_URL',
  defaultValue: 'http://192.168.1.3:8081/location',
);

/// SockJS transport over SockJS's WebSocket transport.
///
/// There is no maintained SockJS client for Flutter mobile, so this speaks the
/// protocol directly: it connects to `<url>/<server>/<session>/websocket`,
/// waits for the `o` (open) frame, unpacks `a[...]` message frames and wraps
/// outgoing messages in a JSON array. HTTP fallback transports (xhr-streaming,
/// long polling) are not implemented; they exist for old browsers and
/// proxies that block WebSockets.
class SockJsClient extends SocketClient {
  SockJsClient({this.url = sockJsUrl, this.openTimeout = const Duration(seconds: 10)});

  final String url;
  final Duration openTimeout;

  final _random = Random();

  WebSocketChannel? _channel;
  StreamSubscription? _subscription;
  Completer<void>? _opened;

  @override
  String get name => 'SockJS';

  @override
  Future<void> connect() async {
    if (status == SocketStatus.connecting || isConnected) {
      return;
    }

    setStatus(SocketStatus.connecting);
    final opened = Completer<void>();
    _opened = opened;
    try {
      final channel = WebSocketChannel.connect(_transportUri());
      await channel.ready;
      _channel = channel;

      _subscription = channel.stream.listen(
        _onFrame,
        onError: (Object error) {
          debugPrint('[$name] error: $error');
          setStatus(SocketStatus.error);
          _failOpen(error);
        },
        onDone: () {
          debugPrint('[$name] closed: code=${channel.closeCode}, reason=${channel.closeReason}');
          _channel = null;
          _subscription = null;
          if (status != SocketStatus.error) {
            setStatus(SocketStatus.disconnected);
          }
          _failOpen(StateError('Closed before the SockJS session opened'));
        },
      );

      await opened.future.timeout(openTimeout);
    } on Object catch (e) {
      debugPrint('[$name] connect failed: $e');
      await _subscription?.cancel();
      _subscription = null;
      await _channel?.sink.close();
      _channel = null;
      setStatus(SocketStatus.error);
    }
  }

  /// Builds `ws(s)://host/prefix/<server_id>/<session_id>/websocket`.
  Uri _transportUri() {
    final base = Uri.parse(url);
    final serverId = _random.nextInt(1000).toString().padLeft(3, '0');
    const chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
    final sessionId = String.fromCharCodes(
      List.generate(8, (_) => chars.codeUnitAt(_random.nextInt(chars.length))),
    );
    return base.replace(
      scheme: base.scheme == 'https' ? 'wss' : 'ws',
      pathSegments: [
        ...base.pathSegments.where((segment) => segment.isNotEmpty),
        serverId,
        sessionId,
        'websocket',
      ],
    );
  }

  void _onFrame(dynamic frame) {
    if (frame is! String || frame.isEmpty) {
      return;
    }
    switch (frame[0]) {
      case 'o':
        setStatus(SocketStatus.connected);
        if (_opened case final opened? when !opened.isCompleted) {
          opened.complete();
        }
      case 'h':
        // Heartbeat, nothing to do.
        break;
      case 'a':
        final messages = jsonDecode(frame.substring(1));
        if (messages is List) {
          messages.forEach(dispatch);
        }
      case 'm':
        dispatch(jsonDecode(frame.substring(1)));
      case 'c':
        debugPrint('[$name] server closed session: ${frame.substring(1)}');
        _channel?.sink.close(ws_status.normalClosure);
      default:
        debugPrint('[$name] unknown frame: $frame');
    }
  }

  void _failOpen(Object error) {
    if (_opened case final opened? when !opened.isCompleted) {
      opened.completeError(error);
    }
  }

  @override
  bool send(dynamic message) {
    final channel = _channel;
    if (channel == null || !isConnected) {
      debugPrint('[$name] send skipped, status: ${status.name}');
      return false;
    }
    // SockJS only carries strings, batched in a JSON array.
    final text = message is String ? message : jsonEncode(message);
    channel.sink.add(jsonEncode([text]));
    debugPrint('[$name] sent: $text');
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
