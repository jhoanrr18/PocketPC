import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../models/app_item.dart';

class ApiException implements Exception {
  const ApiException(this.message);

  final String message;

  @override
  String toString() => message;
}

class ApiService {
  ApiService({required this.baseUri, required this.token});

  final Uri baseUri;
  final String token;

  Map<String, String> get _headers => {'X-Token': token};

  Future<List<AppItem>> getApps() => _getApps('/apps');

  Future<List<AppItem>> discoverApps() => _getApps('/discover');

  Future<List<AppItem>> _getApps(String path) async {
    final response = await _request(
      () => http.get(baseUri.replace(path: path), headers: _headers),
    );
    final data = _decodeResponse(response);
    if (data is! List) {
      throw const FormatException(
        'El PC devolvió una lista de apps no válida.',
      );
    }
    return data.map((item) {
      if (item is! Map) {
        throw const FormatException('El PC devolvió una aplicación no válida.');
      }
      return AppItem.fromJson(Map<String, dynamic>.from(item));
    }).toList();
  }

  Future<void> openApp(String id) async {
    await _post('/action/open', {'app': id});
  }

  Future<void> addApp({
    required String name,
    required String path,
    String type = 'app',
  }) async {
    await _post('/apps', {
      'name': name,
      'path': path,
      'type': type,
      if (type == 'script') 'script_approved': true,
    });
  }

  Future<void> deleteApp(String id) async {
    final response = await _request(
      () => http.delete(baseUri.replace(path: '/apps/$id'), headers: _headers),
    );
    _decodeResponse(response);
  }

  Future<void> sendMedia(String action) async {
    await _post('/action/media', {'action': action});
  }

  Future<void> sendPower(String action) async {
    await _post('/action/power', {'action': action});
  }

  Future<void> _post(String path, Map<String, dynamic> body) async {
    final response = await _request(
      () => http.post(
        baseUri.replace(path: path),
        headers: {..._headers, 'Content-Type': 'application/json'},
        body: jsonEncode(body),
      ),
    );
    _decodeResponse(response);
  }

  Future<http.Response> _request(
    Future<http.Response> Function() request,
  ) async {
    try {
      return await request().timeout(const Duration(seconds: 5));
    } on TimeoutException {
      throw const ApiException('El PC tardó demasiado en responder.');
    } on http.ClientException catch (error) {
      throw ApiException('Error de comunicación: ${error.message}');
    }
  }

  dynamic _decodeResponse(http.Response response) {
    dynamic data;
    try {
      data = jsonDecode(response.body);
    } on FormatException {
      throw const FormatException('El PC devolvió una respuesta no válida.');
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final detail = data is Map ? data['detail'] : null;
      throw ApiException(
        detail?.toString() ?? 'Error HTTP ${response.statusCode}.',
      );
    }
    return data;
  }
}
