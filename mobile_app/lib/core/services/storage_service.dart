import 'dart:io';

import 'package:shared_preferences/shared_preferences.dart';

import '../../models/pc_connection.dart';

class StorageService {
  static const _ipKey = 'pc_ip';
  static const _portKey = 'pc_port';
  static const _tokenKey = 'pc_token';

  Future<void> saveConnection(PcConnection connection) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(_ipKey, connection.ip);
    await preferences.setInt(_portKey, connection.port);
    await preferences.setString(_tokenKey, connection.token);
  }

  Future<PcConnection?> loadConnection() async {
    final preferences = await SharedPreferences.getInstance();
    final ip = preferences.getString(_ipKey);
    final port = preferences.getInt(_portKey);
    final token = preferences.getString(_tokenKey);

    if (ip == null && port == null && token == null) return null;
    if (ip == null || port == null || token == null) {
      throw const FormatException('La conexión guardada está incompleta.');
    }

    if (InternetAddress.tryParse(ip)?.type != InternetAddressType.IPv4 ||
        port < 1 ||
        port > 65535 ||
        token.length < 32) {
      throw const FormatException('La conexión guardada no es válida.');
    }
    return PcConnection(ip: ip, port: port, token: token);
  }

  Future<void> clearConnection() async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.remove(_ipKey);
    await preferences.remove(_portKey);
    await preferences.remove(_tokenKey);
  }
}
