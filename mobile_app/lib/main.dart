import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;
import 'package:web_socket_channel/web_socket_channel.dart';
import 'package:web_socket_channel/io.dart';

import 'core/services/storage_service.dart';
import 'models/pc_connection.dart';
import 'screens/qr_scanner_screen.dart';

void main() {
  runApp(const PocketPcApp());
}

class PocketPcApp extends StatelessWidget {
  const PocketPcApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Pocket PC',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF176B87)),
        useMaterial3: true,
      ),
      home: const ControlPage(),
    );
  }
}

class ControlPage extends StatefulWidget {
  const ControlPage({super.key});

  @override
  State<ControlPage> createState() => _ControlPageState();
}

class _ControlPageState extends State<ControlPage> {
  final _addressController = TextEditingController();
  final _tokenController = TextEditingController();
  final _storage = StorageService();
  WebSocketChannel? _channel;
  Stream<Map<String, dynamic>>? _statsStream;
  String _status = 'Desconectado';
  bool _connecting = false;

  @override
  void initState() {
    super.initState();
    unawaited(_restoreConnection());
  }

  Future<void> _restoreConnection() async {
    try {
      final connection = await _storage.loadConnection();
      if (!mounted || connection == null) return;
      _addressController.text = connection.address;
      _tokenController.text = connection.token;
      await _connect();
    } on FormatException catch (error) {
      await _storage.clearConnection();
      _showMessage('${error.message} Se borró la conexión guardada.');
    }
  }

  Uri? _serverUri() {
    final address = _addressController.text.trim();
    final normalized = address.contains('://') ? address : 'http://$address';
    final uri = Uri.tryParse(normalized);
    if (uri == null ||
        uri.host.isEmpty ||
        !{'http', 'https'}.contains(uri.scheme) ||
        (uri.path.isNotEmpty && uri.path != '/') ||
        uri.hasQuery ||
        uri.hasFragment ||
        uri.userInfo.isNotEmpty ||
        !uri.hasPort ||
        InternetAddress.tryParse(uri.host)?.type != InternetAddressType.IPv4) {
      return null;
    }
    return uri;
  }

  Future<void> _connect() async {
    final server = _serverUri();
    if (server == null) {
      _showMessage(
        'Ingresa una dirección válida, por ejemplo 192.168.1.15:8000.',
      );
      return;
    }
    final token = _tokenController.text.trim();
    if (token.isEmpty) {
      _showMessage('Ingresa el token que aparece en pc_agent/config.json.');
      return;
    }
    await _storage.saveConnection(
      PcConnection(ip: server.host, port: server.port, token: token),
    );

    await _channel?.sink.close();
    final channel = IOWebSocketChannel.connect(
      server.replace(
        scheme: server.scheme == 'https' ? 'wss' : 'ws',
        path: '/ws/stats',
      ),
      headers: {'X-Token': token},
    );
    setState(() {
      _channel = channel;
      _connecting = true;
      _status = 'Conectando...';
      _statsStream = _watchStats(channel);
    });

    try {
      await channel.ready;
      if (mounted && identical(_channel, channel)) {
        setState(() {
          _connecting = false;
          _status = 'Conectado';
        });
      }
    } catch (error) {
      if (mounted && identical(_channel, channel)) {
        setState(() {
          _connecting = false;
          _status = 'Error de conexión';
        });
        _showMessage('No se pudo conectar con el PC: $error');
      }
    }
  }

  Future<void> _scanQr() async {
    final connection = await Navigator.of(context).push<PcConnection>(
      MaterialPageRoute(builder: (_) => const QrScannerScreen()),
    );
    if (!mounted || connection == null) return;

    _addressController.text = connection.address;
    _tokenController.text = connection.token;
    await _connect();
  }

  Stream<Map<String, dynamic>> _watchStats(WebSocketChannel channel) {
    final decoded = channel.stream.map((event) {
      final value = jsonDecode(event as String);
      if (value is! Map) {
        throw const FormatException('Formato de estadísticas no válido.');
      }
      return Map<String, dynamic>.from(value);
    });

    return decoded.transform(
      StreamTransformer<
        Map<String, dynamic>,
        Map<String, dynamic>
      >.fromHandlers(
        handleError: (error, stackTrace, sink) {
          if (mounted && identical(_channel, channel)) {
            setState(() {
              _connecting = false;
              _status = 'Error de conexión';
            });
          }
          sink.addError(error, stackTrace);
        },
        handleDone: (sink) {
          if (mounted && identical(_channel, channel)) {
            setState(() {
              _connecting = false;
              _status = 'Desconectado';
            });
          }
          sink.close();
        },
      ),
    );
  }

  Future<void> _sendAction(String path, Map<String, String> body) async {
    final server = _serverUri();
    if (server == null) {
      _showMessage('Ingresa primero la dirección del PC.');
      return;
    }
    final token = _tokenController.text.trim();
    if (token.isEmpty) {
      _showMessage('Ingresa primero el token del PC.');
      return;
    }

    try {
      final response = await http
          .post(
            server.replace(path: path),
            headers: {'Content-Type': 'application/json', 'X-Token': token},
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 5));
      final result = jsonDecode(response.body);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final detail = result is Map ? result['detail'] : response.body;
        throw HttpException('$detail');
      }
      final message = result is Map ? result['mensaje'] : null;
      _showMessage(message?.toString() ?? 'Acción completada.');
    } on TimeoutException {
      _showMessage('El PC tardó demasiado en responder.');
    } on SocketException catch (error) {
      _showMessage('No se pudo contactar con el PC: ${error.message}');
    } on http.ClientException catch (error) {
      _showMessage('Error de comunicación: ${error.message}');
    } on FormatException {
      _showMessage('El PC devolvió una respuesta no válida.');
    } on HttpException catch (error) {
      _showMessage(error.message);
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  double _number(dynamic value) {
    return value is num ? value.toDouble() : 0;
  }

  @override
  void dispose() {
    _addressController.dispose();
    _tokenController.dispose();
    _channel?.sink.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final stream = _statsStream;
    return Scaffold(
      appBar: AppBar(title: const Text('Pocket PC')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextField(
              controller: _addressController,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                labelText: 'Dirección del PC',
                hintText: '192.168.1.15:8000',
                border: OutlineInputBorder(),
              ),
              onSubmitted: (_) => _connect(),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _scanQr,
              icon: const Icon(Icons.qr_code_scanner),
              label: const Text('Escanear QR'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _tokenController,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Token de seguridad',
                border: OutlineInputBorder(),
              ),
              onSubmitted: (_) => _connect(),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _connecting ? null : _connect,
              icon: Icon(_connecting ? Icons.sync : Icons.link),
              label: Text(_connecting ? 'Conectando...' : 'Conectar'),
            ),
            const SizedBox(height: 8),
            Center(
              child: Text(
                _status,
                style: Theme.of(context).textTheme.labelLarge,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'Estado del PC',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 10),
            if (stream == null)
              const _EmptyStats()
            else
              StreamBuilder<Map<String, dynamic>>(
                stream: stream,
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return _EmptyStats(
                      message:
                          'Error al recibir estadísticas: ${snapshot.error}',
                    );
                  }
                  final stats = snapshot.data;
                  if (stats == null) {
                    return const _EmptyStats(
                      message: 'Esperando datos del PC...',
                    );
                  }
                  final ram = stats['ram'] is Map
                      ? Map<String, dynamic>.from(stats['ram'] as Map)
                      : <String, dynamic>{};
                  final disk = stats['disco'] is Map
                      ? Map<String, dynamic>.from(stats['disco'] as Map)
                      : <String, dynamic>{};
                  return GridView.count(
                    crossAxisCount: 2,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    crossAxisSpacing: 10,
                    mainAxisSpacing: 10,
                    childAspectRatio: 1.48,
                    children: [
                      _MetricCard(
                        title: 'CPU',
                        icon: Icons.memory,
                        percentage: _number(stats['cpu']),
                      ),
                      _MetricCard(
                        title: 'RAM',
                        icon: Icons.storage,
                        percentage: _number(ram['porcentaje']),
                        details:
                            '${_number(ram['usada_gb']).toStringAsFixed(2)} / ${_number(ram['total_gb']).toStringAsFixed(2)} GB',
                      ),
                      _MetricCard(
                        title: 'Hilos',
                        icon: Icons.account_tree,
                        details: '${stats['hilos_activos'] ?? '--'} activos',
                      ),
                      _MetricCard(
                        title: 'Disco',
                        icon: Icons.disc_full,
                        percentage: _number(disk['porcentaje']),
                        details:
                            '${_number(disk['usado_gb']).toStringAsFixed(2)} / ${_number(disk['total_gb']).toStringAsFixed(2)} GB',
                      ),
                    ],
                  );
                },
              ),
            const SizedBox(height: 24),
            Text('Multimedia', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _mediaButton('play_pause', 'Play / Pause', Icons.play_arrow),
                _mediaButton('volume_up', 'Volumen +', Icons.volume_up),
                _mediaButton('volume_down', 'Volumen -', Icons.volume_down),
                _mediaButton('volume_mute', 'Silenciar', Icons.volume_off),
                _mediaButton('prev_track', 'Anterior', Icons.skip_previous),
                _mediaButton('next_track', 'Siguiente', Icons.skip_next),
              ],
            ),
            const SizedBox(height: 24),
            Text('Aplicaciones', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _appButton('calc', 'Calculadora', Icons.calculate),
                _appButton('notepad', 'Bloc de notas', Icons.notes),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _mediaButton(String action, String label, IconData icon) {
    return OutlinedButton.icon(
      onPressed: () => _sendAction('/action/media', {'action': action}),
      icon: Icon(icon),
      label: Text(label),
    );
  }

  Widget _appButton(String app, String label, IconData icon) {
    return OutlinedButton.icon(
      onPressed: () => _sendAction('/action/open', {'app': app}),
      icon: Icon(icon),
      label: Text(label),
    );
  }
}

class _EmptyStats extends StatelessWidget {
  const _EmptyStats({
    this.message = 'Conéctate al PC para ver sus estadísticas.',
  });

  final String message;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Center(child: Text(message, textAlign: TextAlign.center)),
      ),
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.title,
    required this.icon,
    this.percentage,
    this.details,
  });

  final String title;
  final IconData icon;
  final double? percentage;
  final String? details;

  @override
  Widget build(BuildContext context) {
    final progress = percentage;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Icon(icon, size: 20),
                const SizedBox(width: 8),
                Text(title, style: Theme.of(context).textTheme.titleMedium),
              ],
            ),
            if (progress != null) ...[
              Text(
                '${progress.toStringAsFixed(1)}%',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              LinearProgressIndicator(
                value: (progress / 100).clamp(0, 1),
                borderRadius: BorderRadius.circular(8),
              ),
            ] else
              Text(
                details ?? '--',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
            if (details != null && progress != null)
              Text(details!, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}
