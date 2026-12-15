import 'socket_client.dart';
import 'socket_io_client.dart';
import 'sockjs_client.dart';
import 'web_socket_client.dart';

export 'socket_client.dart';

enum SocketTransport {
  webSocket('WebSocket'),
  socketIo('Socket.IO'),
  sockJs('SockJS');

  const SocketTransport(this.label);

  final String label;

  SocketClient createClient() => switch (this) {
        SocketTransport.webSocket => WebSocketClient(),
        SocketTransport.socketIo => SocketIoClient(),
        SocketTransport.sockJs => SockJsClient(),
      };
}

/// Holds the app-wide socket client for the selected [SocketTransport].
abstract final class SocketService {
  static SocketTransport _transport = SocketTransport.webSocket;
  static SocketClient _instance = _transport.createClient();

  static SocketClient get instance => _instance;

  static SocketTransport get transport => _transport;

  /// Switches transport, closing the current connection first.
  static Future<void> useTransport(SocketTransport transport) async {
    if (transport == _transport) {
      return;
    }
    await _instance.disconnect();
    _transport = transport;
    _instance = transport.createClient();
  }
}
