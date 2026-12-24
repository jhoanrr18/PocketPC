import 'package:web_socket_channel/io.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'api_service.dart';

WebSocketChannel connectWebSocket(Uri uri, String token) {
  return IOWebSocketChannel.connect(
    uri,
    headers: {'X-Token': token, 'X-PocketPC-Client': 'mobile'},
    connectTimeout: ApiService.connectionTimeout,
  );
}
