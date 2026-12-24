import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:http/http.dart' as http;

import '../../models/app_item.dart';
import '../../models/app_settings.dart';
import '../../models/process_info.dart';
import '../../models/program_info.dart';

class ApiException implements Exception {
  const ApiException(this.message);

  final String message;

  @override
  String toString() => message;
}

class SystemNetworkInfo {
  const SystemNetworkInfo({
    required this.localIpv4,
    required this.localIpv4Addresses,
    required this.port,
    required this.tailscaleActive,
    required this.tailscaleIpv4,
  });

  final String? localIpv4;
  final List<String> localIpv4Addresses;
  final int port;
  final bool tailscaleActive;
  final String? tailscaleIpv4;

  factory SystemNetworkInfo.fromJson(Map<String, dynamic> json) {
    final localIpv4 = json['local_ipv4'];
    final addresses = json['local_ipv4_addresses'];
    final port = json['port'];
    final tailscaleActive = json['tailscale_active'];
    final tailscaleIpv4 = json['tailscale_ipv4'];
    if ((localIpv4 != null && localIpv4 is! String) ||
        addresses is! List ||
        addresses.any((address) => address is! String) ||
        port is! int ||
        tailscaleActive is! bool ||
        (tailscaleIpv4 != null && tailscaleIpv4 is! String)) {
      throw const FormatException('El PC devolvió un estado de red no válido.');
    }
    return SystemNetworkInfo(
      localIpv4: localIpv4 as String?,
      localIpv4Addresses: List<String>.from(addresses),
      port: port,
      tailscaleActive: tailscaleActive,
      tailscaleIpv4: tailscaleIpv4 as String?,
    );
  }
}

class ApiService {
  ApiService({required this.baseUri, required this.token});

  static const connectionTimeout = Duration(seconds: 15);

  final Uri baseUri;
  final String token;

  Map<String, String> get _headers => {'X-Token': token};

  Future<Map<String, dynamic>> module(
    String path, [
    Map<String, dynamic>? body,
  ]) async {
    final uri = baseUri.replace(path: path);
    final response = await _request(
      () => body == null
          ? http.get(uri, headers: _headers)
          : http.post(
              uri,
              headers: {..._headers, 'Content-Type': 'application/json'},
              body: jsonEncode(body),
            ),
    );
    final result = _decodeResponse(response);
    if (result is! Map<String, dynamic>) {
      throw const FormatException('Respuesta del PC no válida.');
    }
    return result;
  }

  Future<String> transcribe(Uint8List wav) async {
    final request =
        http.MultipartRequest(
            'POST',
            baseUri.replace(path: '/mobile/transcribe'),
          )
          ..headers.addAll(_headers)
          ..files.add(
            http.MultipartFile.fromBytes('file', wav, filename: 'voice.wav'),
          );
    final result = _decodeResponse(await _requestMultipart(request));
    final text = result['text']?.toString().trim() ?? '';
    if (text.isEmpty) {
      throw const ApiException('No se entendió la frase. Vuelve a intentarlo.');
    }
    return text;
  }

  Future<List<AppItem>> getApps() => _getApps('/apps');

  Future<List<AppItem>> discoverApps() => _getApps('/discover');

  Future<AppSettings> getSettings() async {
    final response = await _request(
      () => http.get(baseUri.replace(path: '/settings'), headers: _headers),
    );
    return _decodeSettings(response);
  }

  Future<AppSettings> updateSettings(AppSettings settings) async {
    final response = await _request(
      () => http.put(
        baseUri.replace(path: '/settings'),
        headers: {..._headers, 'Content-Type': 'application/json'},
        body: jsonEncode(settings.toJson()),
      ),
    );
    return _decodeSettings(response);
  }

  Future<AppSettings> uploadBackground(PlatformFile file) async {
    final request = http.MultipartRequest(
      'POST',
      baseUri.replace(path: '/settings/background'),
    )..headers.addAll(_headers);
    final length = await file.length();
    if (length == null) {
      throw const FormatException(
        'No se pudo determinar el tamaño del archivo.',
      );
    }
    request.files.add(
      http.MultipartFile(
        'file',
        file.readAsByteStream(),
        length,
        filename: file.name,
      ),
    );

    final response = await _requestMultipart(request);
    return _decodeSettings(response);
  }

  Future<AppSettings> deleteBackground() async {
    final response = await _request(
      () => http.delete(
        baseUri.replace(path: '/settings/background'),
        headers: _headers,
      ),
    );
    return _decodeSettings(response);
  }

  Future<List<String>> getPcBackgrounds() async {
    final response = await _request(
      () => http.get(
        baseUri.replace(path: '/settings/backgrounds'),
        headers: _headers,
      ),
    );
    final data = _decodeResponse(response);
    final files = data is Map ? data['files'] : null;
    if (files is! List || files.any((file) => file is! String)) {
      throw const FormatException(
        'El PC devolvió una lista de fondos no válida.',
      );
    }
    return List<String>.from(files);
  }

  Future<SystemNetworkInfo> getSystemNetwork() async {
    final response = await _request(
      () =>
          http.get(baseUri.replace(path: '/system/network'), headers: _headers),
    );
    final data = _decodeResponse(response);
    if (data is! Map) {
      throw const FormatException('El PC devolvió un estado de red no válido.');
    }
    return SystemNetworkInfo.fromJson(Map<String, dynamic>.from(data));
  }

  Future<Uint8List> getPairingQr() async {
    final response = await _request(
      () => http.get(
        baseUri.replace(path: '/system/pairing-qr'),
        headers: _headers,
      ),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      _decodeResponse(response);
    }
    return response.bodyBytes;
  }

  Future<void> openScriptsDirectory() async {
    await _post('/system/open-scripts', const {});
  }

  Future<void> verifyConnection() async {
    // Only retry transport failures while Windows is starting the agent.
    final clock = Stopwatch()..start();
    final client = http.Client();
    try {
      while (true) {
        final remaining = connectionTimeout - clock.elapsed;
        if (remaining <= Duration.zero) {
          throw const ApiException('El PC tardó demasiado en responder.');
        }
        try {
          final response = await client
              .get(baseUri.replace(path: '/system/ping'), headers: _headers)
              .timeout(remaining);
          final data = _decodeResponse(response);
          if (data is! Map || data['pong'] != true) {
            throw const FormatException(
              'El PC devolvió una respuesta de ping no válida.',
            );
          }
          return;
        } on http.ClientException catch (error) {
          if (connectionTimeout - clock.elapsed <= const Duration(seconds: 1)) {
            throw ApiException('Error de comunicación: ${error.message}');
          }
          await Future<void>.delayed(const Duration(seconds: 1));
        } on TimeoutException {
          throw const ApiException('El PC tardó demasiado en responder.');
        }
      }
    } finally {
      client.close();
    }
  }

  Future<int> measurePing() async {
    final stopwatch = Stopwatch()..start();
    final response = await _request(
      () => http.get(baseUri.replace(path: '/system/ping'), headers: _headers),
    );
    stopwatch.stop();
    final data = _decodeResponse(response);
    if (data is! Map || data['pong'] != true) {
      throw const FormatException(
        'El PC devolvió una respuesta de ping no válida.',
      );
    }
    return stopwatch.elapsedMilliseconds;
  }

  Future<Uint8List> getMediaBytes(String filename) async {
    final response = await _request(
      () => http.get(mediaUri(filename), headers: _headers),
      timeout: const Duration(seconds: 60),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      _decodeResponse(response);
    }
    return response.bodyBytes;
  }

  Uri mediaUri(String filename) => baseUri.replace(path: '/media/$filename');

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

  Future<List<ProgramInfo>> getPrograms() => _getPrograms('/programs');

  Future<BrowseResult> browse([String path = '']) async {
    final uri = baseUri.replace(
      path: '/browse',
      queryParameters: path.isEmpty ? null : {'path': path},
    );
    final response = await _request(() => http.get(uri, headers: _headers));
    final data = _decodeResponse(response);
    if (data is! Map) {
      throw const FormatException('El PC devolvió una carpeta no válida.');
    }
    return BrowseResult.fromJson(Map<String, dynamic>.from(data));
  }

  Future<List<ProgramInfo>> _getPrograms(String path) async {
    final response = await _request(
      () => http.get(baseUri.replace(path: path), headers: _headers),
    );
    final data = _decodeResponse(response);
    if (data is! List) {
      throw const FormatException(
        'El PC devolvió una lista de programas no válida.',
      );
    }
    return data.map((item) {
      if (item is! Map) {
        throw const FormatException('El PC devolvió un programa no válido.');
      }
      return ProgramInfo.fromJson(Map<String, dynamic>.from(item));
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

  Future<List<ProcessInfo>> getProcesses() async {
    final response = await _request(
      () => http.get(baseUri.replace(path: '/processes'), headers: _headers),
    );
    final data = _decodeResponse(response);
    if (data is! List) {
      throw const FormatException(
        'El PC devolvió una lista de procesos no válida.',
      );
    }
    return data.map((item) {
      if (item is! Map) {
        throw const FormatException('El PC devolvió un proceso no válido.');
      }
      return ProcessInfo.fromJson(Map<String, dynamic>.from(item));
    }).toList();
  }

  Future<void> sendPower(String action, {int? seconds}) async {
    await _post('/action/power', {'action': action, 'seconds': ?seconds});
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

  Future<http.Response> _requestMultipart(http.MultipartRequest request) async {
    try {
      final streamed = await request.send().timeout(
        const Duration(seconds: 60),
      );
      return await http.Response.fromStream(streamed)
          .timeout(const Duration(seconds: 60));
    } on TimeoutException {
      throw const ApiException('La subida tardó demasiado en responder.');
    } on http.ClientException catch (error) {
      throw ApiException('Error de comunicación: ${error.message}');
    }
  }

  Future<http.Response> _request(
    Future<http.Response> Function() request, {
    Duration timeout = const Duration(seconds: 10),
  }) async {
    try {
      return await request().timeout(timeout);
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

  AppSettings _decodeSettings(http.Response response) {
    final data = _decodeResponse(response);
    if (data is! Map) {
      throw const FormatException('El PC devolvió ajustes no válidos.');
    }
    return AppSettings.fromJson(Map<String, dynamic>.from(data));
  }
}
