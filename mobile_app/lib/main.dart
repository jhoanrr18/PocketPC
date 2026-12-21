import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import 'package:web_socket_channel/io.dart';

import 'core/services/biometric_auth_service.dart';
import 'core/services/api_service.dart';
import 'core/services/storage_service.dart';
import 'models/app_item.dart';
import 'models/pc_connection.dart';
import 'screens/dashboard_screen.dart';
import 'screens/energy_screen.dart';
import 'screens/launcher_screen.dart';
import 'screens/media_screen.dart';
import 'screens/qr_scanner_screen.dart';
import 'screens/settings_screen.dart';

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
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF3B82F6),
          brightness: Brightness.dark,
        ),
        scaffoldBackgroundColor: const Color(0xFF0F172A),
        cardTheme: const CardThemeData(color: Color(0xFF1E293B)),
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
  static const _destinations = [
    (label: 'Dashboard', icon: Icons.dashboard_outlined),
    (label: 'Lanzador', icon: Icons.apps_outlined),
    (label: 'Multimedia', icon: Icons.music_note_outlined),
    (label: 'Energía', icon: Icons.power_settings_new),
    (label: 'Ajustes', icon: Icons.settings_outlined),
  ];

  final _addressController = TextEditingController();
  final _tokenController = TextEditingController();
  final _storage = StorageService();
  final _biometricAuth = BiometricAuthService();
  WebSocketChannel? _channel;
  Stream<Map<String, dynamic>>? _statsStream;
  String _status = 'Desconectado';
  bool _connecting = false;
  int _selectedIndex = 0;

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

  ApiService _requireApi() {
    final baseUri = _serverUri();
    final token = _tokenController.text.trim();
    if (baseUri == null || token.isEmpty) {
      throw const ApiException('Configura y conecta el PC desde Ajustes.');
    }
    return ApiService(baseUri: baseUri, token: token);
  }

  Future<List<AppItem>> _loadApps() => _requireApi().getApps();

  Future<void> _openApp(String id) async {
    await _runAction(
      () => _requireApi().openApp(id),
      successMessage: 'Aplicación enviada al PC.',
    );
  }

  Future<void> _addApp(String name, String path) async {
    await _runAction(
      () => _requireApi().addApp(name: name, path: path),
      successMessage: 'Aplicación agregada.',
    );
  }

  Future<void> _deleteApp(String id) async {
    await _runAction(
      () => _requireApi().deleteApp(id),
      successMessage: 'Aplicación eliminada.',
    );
  }

  Future<void> _sendMedia(String action) async {
    await _runAction(
      () => _requireApi().sendMedia(action),
      successMessage: 'Control multimedia enviado.',
    );
  }

  Future<void> _sendPower(String action) async {
    await _runAction(
      () => _requireApi().sendPower(action),
      successMessage: 'Acción de energía enviada.',
    );
  }

  Future<bool> _authorizeCriticalAction() async {
    try {
      return await _biometricAuth.authorizeCriticalAction();
    } on BiometricAuthException catch (error) {
      _showMessage(error.message);
      return false;
    }
  }

  Future<void> _runAction(
    Future<void> Function() action, {
    required String successMessage,
  }) async {
    try {
      await action();
      _showMessage(successMessage);
    } on ApiException catch (error) {
      _showMessage(error.message);
    } on FormatException catch (error) {
      _showMessage(error.message);
    }
  }

  Future<void> _connect() async {
    final server = _serverUri();
    if (server == null) {
      _showMessage(
        'Ingresa una dirección IPv4 y puerto válidos, por ejemplo 192.168.1.15:8000.',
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

  Future<void> _forgetPc() async {
    await _channel?.sink.close();
    await _storage.clearConnection();
    _addressController.clear();
    _tokenController.clear();
    if (!mounted) return;
    setState(() {
      _channel = null;
      _statsStream = null;
      _connecting = false;
      _status = 'Desconectado';
    });
    _showMessage('Se olvidó la conexión guardada.');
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

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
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
    final screens = [
      DashboardScreen(stream: _statsStream, status: _status),
      LauncherScreen(
        loadApps: _loadApps,
        openApp: _openApp,
        addApp: _addApp,
        deleteApp: _deleteApp,
        connectionStatus: _status,
      ),
      MediaScreen(onAction: _sendMedia),
      EnergyScreen(
        onAction: _sendPower,
        authorizeCriticalAction: _authorizeCriticalAction,
      ),
      SettingsScreen(
        addressController: _addressController,
        tokenController: _tokenController,
        status: _status,
        connecting: _connecting,
        onConnect: _connect,
        onScanQr: _scanQr,
        onForget: _forgetPc,
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final wideLayout = constraints.maxWidth >= 600;
        return Scaffold(
          appBar: AppBar(title: const Text('Pocket PC')),
          body: wideLayout
              ? Row(
                  children: [
                    NavigationRail(
                      selectedIndex: _selectedIndex,
                      labelType: NavigationRailLabelType.all,
                      onDestinationSelected: (index) {
                        setState(() => _selectedIndex = index);
                      },
                      destinations: [
                        for (final destination in _destinations)
                          NavigationRailDestination(
                            icon: Icon(destination.icon),
                            label: Text(destination.label),
                          ),
                      ],
                    ),
                    const VerticalDivider(width: 1),
                    Expanded(
                      child: IndexedStack(
                        index: _selectedIndex,
                        children: screens,
                      ),
                    ),
                  ],
                )
              : IndexedStack(index: _selectedIndex, children: screens),
          bottomNavigationBar: wideLayout
              ? null
              : NavigationBar(
                  selectedIndex: _selectedIndex,
                  onDestinationSelected: (index) {
                    setState(() => _selectedIndex = index);
                  },
                  destinations: [
                    for (final destination in _destinations)
                      NavigationDestination(
                        icon: Icon(destination.icon),
                        label: destination.label,
                      ),
                  ],
                ),
        );
      },
    );
  }
}
