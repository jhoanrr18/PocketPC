import 'dart:convert';
import 'dart:io';

class PcConnection {
  const PcConnection({
    required this.ip,
    required this.port,
    required this.token,
  });

  final String ip;
  final int port;
  final String token;

  String get address => ip.contains(':') ? '[$ip]:$port' : '$ip:$port';

  factory PcConnection.fromQrPayload(String payload) {
    dynamic decoded;
    try {
      decoded = jsonDecode(payload);
    } on FormatException {
      throw const FormatException('El QR no contiene JSON válido.');
    }
    if (decoded is! Map) {
      throw const FormatException('El QR no contiene un objeto JSON.');
    }

    final ip = decoded['ip'];
    final portValue = decoded['port'];
    final token = decoded['token'];
    final port = portValue is int ? portValue : int.tryParse('$portValue');
    final parsedIp = ip is String ? InternetAddress.tryParse(ip) : null;

    if (ip is! String ||
        parsedIp?.type != InternetAddressType.IPv4 ||
        port == null ||
        port < 1 ||
        port > 65535 ||
        token is! String ||
        token.length < 32) {
      throw const FormatException(
        'El QR no contiene datos de conexión válidos.',
      );
    }

    return PcConnection(ip: ip, port: port, token: token);
  }
}
