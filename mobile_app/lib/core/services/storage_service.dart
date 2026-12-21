import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../models/pc_connection.dart';
import '../../models/app_settings.dart';

abstract interface class SecureTokenStore {
  Future<String?> readToken();
  Future<void> writeToken(String token);
  Future<void> deleteToken();
}

class FlutterSecureTokenStore implements SecureTokenStore {
  const FlutterSecureTokenStore({this._storage = const FlutterSecureStorage()});

  static const _tokenKey = 'pc_token';
  final FlutterSecureStorage _storage;

  @override
  Future<String?> readToken() => _storage.read(key: _tokenKey);

  @override
  Future<void> writeToken(String token) =>
      _storage.write(key: _tokenKey, value: token);

  @override
  Future<void> deleteToken() => _storage.delete(key: _tokenKey);
}

class StorageService {
  static const _ipKey = 'pc_ip';
  static const _portKey = 'pc_port';
  static const _legacyTokenKey = 'pc_token';
  static const _appSettingsKey = 'app_settings_json';

  StorageService({SecureTokenStore? secureTokenStore})
    : _secureTokenStore =
          secureTokenStore ??
          (kIsWeb ? _InMemoryTokenStore() : const FlutterSecureTokenStore());

  final SecureTokenStore _secureTokenStore;

  Future<void> saveConnection(PcConnection connection) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(_ipKey, connection.ip);
    await preferences.setInt(_portKey, connection.port);
    await _secureTokenStore.writeToken(connection.token);
    await preferences.remove(_legacyTokenKey);
  }

  Future<PcConnection?> loadConnection() async {
    final preferences = await SharedPreferences.getInstance();
    final ip = preferences.getString(_ipKey);
    final port = preferences.getInt(_portKey);
    final legacyToken = preferences.getString(_legacyTokenKey);
    if (ip == null && port == null && legacyToken == null) return null;

    var token = await _secureTokenStore.readToken();
    if (token == null && legacyToken != null) {
      await _secureTokenStore.writeToken(legacyToken);
      await preferences.remove(_legacyTokenKey);
      token = legacyToken;
    }

    if (ip == null || port == null || token == null) {
      throw const FormatException('La conexión guardada está incompleta.');
    }

    if (!PcConnection.isValidIpv4(ip) ||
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
    await preferences.remove(_legacyTokenKey);
    await _secureTokenStore.deleteToken();
  }

  Future<void> saveAppSettings(AppSettings settings) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(_appSettingsKey, jsonEncode(settings.toJson()));
  }

  Future<AppSettings?> loadAppSettings() async {
    final preferences = await SharedPreferences.getInstance();
    final json = preferences.getString(_appSettingsKey);
    if (json == null) return null;

    final decoded = jsonDecode(json);
    if (decoded is! Map) {
      throw const FormatException('Los ajustes guardados no son válidos.');
    }
    return AppSettings.fromJson(Map<String, dynamic>.from(decoded));
  }

  Future<void> clearAppSettings() async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.remove(_appSettingsKey);
  }
}

class _InMemoryTokenStore implements SecureTokenStore {
  static String? _token;

  @override
  Future<String?> readToken() async => _token;

  @override
  Future<void> writeToken(String token) async {
    _token = token;
  }

  @override
  Future<void> deleteToken() async {
    _token = null;
  }
}
