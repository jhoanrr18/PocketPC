import 'dart:convert';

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

  static bool isValidIpv4(String value) {
    final parts = value.split('.');
    if (parts.length != 4) return false;
    return parts.every((part) {
      final octet = int.tryParse(part);
      return RegExp(r'^[0-9]{1,3}$').hasMatch(part) &&
          octet != null &&
          octet >= 0 &&
          octet <= 255;
    });
  }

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

    if (ip is! String ||
        !isValidIpv4(ip) ||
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
