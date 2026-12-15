import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;

import 'socket_client.dart';

const String socketIoUrl = String.fromEnvironment(
  'SOCKET_IO_URL',
  defaultValue: 'http://192.168.1.3:3000',
);

/// Socket.IO transport, using `socket_io_client` (Socket.IO server v3/v4).
///
/// Messages are sent and received on a single [event]. Socket.IO reconnects
/// on its own after a dropped connection.
class SocketIoClient extends SocketClient {
  SocketIoClient({this.url = socketIoUrl, this.event = 'message'});

  final String url;
  final String event;

  io.Socket? _socket;

  @override
  String get name => 'Socket.IO';

  @override
  Future<void> connect() async {
    if (status == SocketStatus.connecting || isConnected) {
      return;
    }

    setStatus(SocketStatus.connecting);
    _socket?.dispose();

    final firstAttempt = Completer<void>();
    void completeFirstAttempt() {
      if (!firstAttempt.isCompleted) {
        firstAttempt.complete();
      }
    }

    final socket = io.io(
      url,
      io.OptionBuilder()
          .setTransports(['websocket'])
          .disableAutoConnect()
          .enableForceNew()
          .build(),
    );
    _socket = socket;

    socket
      ..onConnect((_) {
        setStatus(SocketStatus.connected);
        completeFirstAttempt();
      })
      ..onConnectError((error) {
        debugPrint('[$name] connect failed: $error');
        setStatus(SocketStatus.error);
        completeFirstAttempt();
      })
      ..onDisconnect((reason) {
        debugPrint('[$name] disconnected: $reason');
        setStatus(SocketStatus.disconnected);
      })
      ..on(event, dispatch)
      ..connect();

    await firstAttempt.future;
  }

  @override
  bool send(dynamic message) {
    final socket = _socket;
    if (socket == null || !isConnected) {
      debugPrint('[$name] send skipped, status: ${status.name}');
      return false;
    }
    socket.emit(event, message);
    debugPrint('[$name] sent: $message');
    return true;
  }

  @override
  Future<void> disconnect() async {
    _socket?.dispose();
    _socket = null;
    setStatus(SocketStatus.disconnected);
  }
}
