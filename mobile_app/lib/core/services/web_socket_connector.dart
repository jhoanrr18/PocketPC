import 'package:web_socket_channel/web_socket_channel.dart';

import 'web_socket_connector_stub.dart'
    if (dart.library.io) 'web_socket_connector_io.dart'
    if (dart.library.html) 'web_socket_connector_web.dart' as implementation;

WebSocketChannel connectWebSocket(Uri uri, String token) {
  return implementation.connectWebSocket(uri, token);
}
