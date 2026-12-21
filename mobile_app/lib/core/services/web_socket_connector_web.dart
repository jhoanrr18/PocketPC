import 'package:web_socket_channel/web_socket_channel.dart';

WebSocketChannel connectWebSocket(Uri uri, String token) {
  return WebSocketChannel.connect(
    uri,
    protocols: ['pocketpc', 'pocketpc-auth.$token'],
  );
}
