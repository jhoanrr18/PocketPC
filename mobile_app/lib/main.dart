import 'dart:async';
import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'core/services/biometric_auth_service.dart';
import 'core/services/api_service.dart';
import 'core/services/storage_service.dart';
import 'core/services/web_socket_connector.dart';
import 'core/theme/theme_presets.dart';
import 'models/app_item.dart';
import 'models/app_settings.dart';
import 'models/pc_connection.dart';
import 'screens/dashboard_screen.dart';
import 'screens/energy_screen.dart';
import 'screens/launcher_screen.dart';
import 'screens/media_screen.dart';
import 'screens/qr_scanner_screen.dart';
import 'screens/settings_screen.dart';
import 'widgets/app_background_shell.dart';

void main() {
  runApp(const PocketPcApp());
}

class PocketPcApp extends StatefulWidget {
  const PocketPcApp({super.key});

  @override
  State<PocketPcApp> createState() => _PocketPcAppState();
}

class _PocketPcAppState extends State<PocketPcApp> {
  AppSettings _appSettings = const AppSettings();

  void _updateAppSettings(AppSettings settings) {
    if (!mounted) return;
    setState(() => _appSettings = settings);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Pocket PC',
      theme: ThemePresets.buildTheme(_appSettings),
      home: ControlPage(
        settings: _appSettings,
        onSettingsChanged: _updateAppSettings,
      ),
    );
  }
}

class ControlPage extends StatefulWidget {
  const ControlPage({
    required this.settings,
    required this.onSettingsChanged,
    super.key,
  });

  final AppSettings settings;
  final ValueChanged<AppSettings> onSettingsChanged;

  @override
  State<ControlPage> createState() => _ControlPageState();
}

class _ControlPageState extends State<ControlPage> {
  static const _destinations = [
    (id: 'dashboard', label: 'Dashboard', icon: Icons.dashboard_outlined),
    (id: 'launcher', label: 'Lanzador', icon: Icons.apps_outlined),
    (id: 'media', label: 'Multimedia', icon: Icons.music_note_outlined),
    (id: 'energy', label: 'Energía', icon: Icons.power_settings_new),
    (id: 'settings', label: 'Ajustes', icon: Icons.settings_outlined),
  ];

  final _addressController = TextEditingController();
  final _tokenController = TextEditingController();
  final _storage = StorageService();
  final _biometricAuth = BiometricAuthService();
  WebSocketChannel? _channel;
  Stream<Map<String, dynamic>>? _statsStream;
  Timer? _pingTimer;
  int? _pingMilliseconds;
  String? _pingError;
  bool _pingProbeRunning = false;
  String _status = 'Desconectado';
  bool _connecting = false;
  String _selectedPage = 'dashboard';
  bool _syncNoticeShown = false;

  @override
  void didUpdateWidget(covariant ControlPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final visiblePages = _visiblePages();
    if (!visiblePages.contains(_selectedPage)) {
      _selectedPage = visiblePages.firstWhere(
        (page) => page != 'settings',
        orElse: () => 'settings',
      );
    }
  }

  List<String> _visiblePages() {
    final pages = widget.settings.pages
        .where((page) => page != 'settings')
        .toList();
    if (pages.isEmpty) pages.add('dashboard');
    return [...pages, 'settings'];
  }

  @override
  void initState() {
    super.initState();
    unawaited(_restoreStartup());
  }

  Future<void> _restoreStartup() async {
    await _restoreAppSettings();
    await _restoreConnection();
  }

  Future<void> _restoreAppSettings() async {
    try {
      final settings = await _storage.loadAppSettings();
      if (mounted && settings != null) widget.onSettingsChanged(settings);
    } on FormatException catch (error) {
      await _storage.clearAppSettings();
      _showMessage(
        '${error.message} Se restauraron los ajustes predeterminados.',
      );
    }
  }

  Future<void> _applyAppSettings(AppSettings settings) async {
    if (!mounted) return;
    widget.onSettingsChanged(settings);
    await _cacheAppSettings(settings);
  }

  void _changeAppSettingsLocally(AppSettings settings) {
    widget.onSettingsChanged(settings);
    unawaited(_cacheAppSettings(settings));
  }

  Future<void> _cacheAppSettings(AppSettings settings) async {
    try {
      await _storage.saveAppSettings(settings);
    } on PlatformException catch (error) {
      _showMessage(
        'No se pudieron guardar los ajustes localmente: ${error.message}',
      );
    } on MissingPluginException {
      _showMessage('El almacenamiento local de ajustes no está disponible.');
    }
  }

  Future<bool> _persistAppSettings(AppSettings settings) async {
    final server = _serverUri();
    final token = _tokenController.text.trim();
    if (server == null || token.isEmpty) {
      if (!_syncNoticeShown) {
        _syncNoticeShown = true;
        _showMessage(
          'Ajustes guardados en este dispositivo; conecta el PC para sincronizarlos.',
        );
      }
      return true;
    }
    try {
      await ApiService(baseUri: server, token: token).updateSettings(settings);
      _syncNoticeShown = false;
      return true;
    } on ApiException catch (error) {
      _showMessage('No se pudieron sincronizar los ajustes: ${error.message}');
    } on FormatException catch (error) {
      _showMessage('No se pudieron guardar los ajustes: ${error.message}');
    }
    return false;
  }

  Future<AppSettings?> _uploadBackground(PlatformFile file) async {
    try {
      final settings = await _requireApi().uploadBackground(file);
      await _applyAppSettings(settings);
      _showMessage('Fondo multimedia actualizado.');
      return settings;
    } on ApiException catch (error) {
      _showMessage('No se pudo subir el fondo: ${error.message}');
    } on FormatException catch (error) {
      _showMessage('No se pudo subir el fondo: ${error.message}');
    }
    return null;
  }

  Future<AppSettings?> _deleteBackground() async {
    try {
      final settings = await _requireApi().deleteBackground();
      await _applyAppSettings(settings);
      _showMessage('Fondo multimedia eliminado.');
      return settings;
    } on ApiException catch (error) {
      _showMessage('No se pudo eliminar el fondo: ${error.message}');
    } on FormatException catch (error) {
      _showMessage('No se pudo eliminar el fondo: ${error.message}');
    }
    return null;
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
        !PcConnection.isValidIpv4(uri.host)) {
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

  Future<List<AppItem>> _discoverApps() => _requireApi().discoverApps();

  Future<Uint8List> _loadMediaBytes(String filename) =>
      _requireApi().getMediaBytes(filename);

  Future<SystemNetworkInfo> _loadSystemNetwork() =>
      _requireApi().getSystemNetwork();

  Future<Uint8List> _loadPairingQr() => _requireApi().getPairingQr();

  Future<int> _measureAgentPing() => _requireApi().measurePing();

  Future<void> _openScriptsDirectory() => _runAction(
    () => _requireApi().openScriptsDirectory(),
    successMessage: 'Carpeta pc_agent/scripts abierta.',
  );

  Future<void> _openApp(String id) async {
    await _runAction(
      () => _requireApi().openApp(id),
      successMessage: 'Aplicación enviada al PC.',
    );
  }

  Future<void> _addApp(String name, String path, String type) =>
      _requireApi().addApp(name: name, path: path, type: type);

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

  Future<bool> _sendPower(String action) async {
    try {
      await _requireApi().sendPower(action);
      _showMessage(
        action == 'cancel'
            ? 'Cuenta regresiva cancelada.'
            : 'Acción de energía enviada.',
      );
      return true;
    } on ApiException catch (error) {
      _showMessage(error.message);
    } on FormatException catch (error) {
      _showMessage(error.message);
    }
    return false;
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
    final api = ApiService(baseUri: server, token: token);

    _pingTimer?.cancel();
    _pingMilliseconds = null;
    _pingError = null;
    await _channel?.sink.close();
    final channel = connectWebSocket(
      server.replace(
        scheme: server.scheme == 'https' ? 'wss' : 'ws',
        path: '/ws/stats',
      ),
      token,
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
        _startPingMonitor(api, channel);
      }
      if (mounted && identical(_channel, channel)) {
        try {
          await _applyAppSettings(await api.getSettings());
        } on ApiException catch (error) {
          _showMessage(
            'No se pudieron sincronizar los ajustes: ${error.message}',
          );
        } on FormatException catch (error) {
          _showMessage('No se pudieron leer los ajustes: ${error.message}');
        }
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
    _pingTimer?.cancel();
    _pingMilliseconds = null;
    _pingError = null;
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
      final message = Map<String, dynamic>.from(value);
      if (message['type'] == 'settings_updated') {
        final settings = message['settings'];
        if (settings is! Map) {
          throw const FormatException('El PC envió ajustes no válidos.');
        }
        unawaited(
          _applyAppSettings(
            AppSettings.fromJson(Map<String, dynamic>.from(settings)),
          ),
        );
      } else {
        message['ping_ms'] = _pingMilliseconds;
        if (_pingError != null) message['ping_error'] = _pingError;
      }
      return message;
    });

    return decoded.transform(
      StreamTransformer<
        Map<String, dynamic>,
        Map<String, dynamic>
      >.fromHandlers(
        handleError: (error, stackTrace, sink) {
          if (mounted && identical(_channel, channel)) {
            _pingTimer?.cancel();
            setState(() {
              _connecting = false;
              _status = 'Error de conexión';
            });
          }
          sink.addError(error, stackTrace);
        },
        handleDone: (sink) {
          if (mounted && identical(_channel, channel)) {
            _pingTimer?.cancel();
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

  void _startPingMonitor(ApiService api, WebSocketChannel channel) {
    _pingTimer?.cancel();
    unawaited(_probePing(api, channel));
    _pingTimer = Timer.periodic(
      const Duration(seconds: 5),
      (_) => unawaited(_probePing(api, channel)),
    );
  }

  Future<void> _probePing(ApiService api, WebSocketChannel channel) async {
    if (_pingProbeRunning || !mounted || !identical(_channel, channel)) return;
    _pingProbeRunning = true;
    try {
      final pingMilliseconds = await api.measurePing();
      if (!mounted || !identical(_channel, channel)) return;
      _pingMilliseconds = pingMilliseconds;
      _pingError = null;
    } on ApiException catch (error) {
      if (!mounted || !identical(_channel, channel)) return;
      _pingMilliseconds = null;
      _pingError = error.message;
    } on FormatException catch (error) {
      if (!mounted || !identical(_channel, channel)) return;
      _pingMilliseconds = null;
      _pingError = error.message;
    } finally {
      _pingProbeRunning = false;
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  void dispose() {
    _pingTimer?.cancel();
    _addressController.dispose();
    _tokenController.dispose();
    _channel?.sink.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final screensByPage = <String, Widget>{
      'dashboard': DashboardScreen(
        stream: _statsStream,
        status: _status,
        widgets: widget.settings.widgets,
      ),
      'launcher': LauncherScreen(
        loadApps: _loadApps,
        discoverApps: _discoverApps,
        openApp: _openApp,
        addApp: _addApp,
        deleteApp: _deleteApp,
        connectionStatus: _status,
      ),
      'media': MediaScreen(onAction: _sendMedia),
      'energy': EnergyScreen(
        onAction: (action) async {
          await _sendPower(action);
        },
        onPowerAction: _sendPower,
        authorizeCriticalAction: _authorizeCriticalAction,
      ),
      'settings': SettingsScreen(
        settings: widget.settings,
        onSettingsChanged: _changeAppSettingsLocally,
        onPersistSettings: _persistAppSettings,
        uploadBackground: _uploadBackground,
        deleteBackground: _deleteBackground,
        addressController: _addressController,
        tokenController: _tokenController,
        status: _status,
        connecting: _connecting,
        onConnect: _connect,
        onScanQr: _scanQr,
        onForget: _forgetPc,
        loadNetwork: _loadSystemNetwork,
        loadPairingQr: _loadPairingQr,
        measurePing: _measureAgentPing,
        openScripts: _openScriptsDirectory,
      ),
    };
    final destinationsById = {
      for (final destination in _destinations) destination.id: destination,
    };
    final visibleDestinations = [
      for (final page in _visiblePages()) destinationsById[page]!,
    ];
    final selectedIndex = visibleDestinations.indexWhere(
      (destination) => destination.id == _selectedPage,
    );
    final screens = [
      for (final destination in visibleDestinations)
        screensByPage[destination.id]!,
    ];

    final server = _serverUri();
    final token = _tokenController.text.trim();
    final filename = widget.settings.background.filename;
    final mediaUri = server == null || filename == null || token.isEmpty
        ? null
        : ApiService(baseUri: server, token: token).mediaUri(filename);

    return AppBackgroundShell(
      settings: widget.settings,
      mediaUri: mediaUri,
      token: token.isEmpty ? null : token,
      loadMediaBytes: _loadMediaBytes,
      onBackgroundError: (error) =>
          _showMessage('No se pudo cargar el fondo multimedia: $error'),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wideLayout = constraints.maxWidth >= 600;
          return Scaffold(
            backgroundColor: Colors.transparent,
            appBar: AppBar(title: const Text('Pocket PC')),
            body: wideLayout
                ? Row(
                    children: [
                      NavigationRail(
                        selectedIndex: selectedIndex,
                        labelType: NavigationRailLabelType.all,
                        onDestinationSelected: (index) {
                          setState(
                            () => _selectedPage = visibleDestinations[index].id,
                          );
                        },
                        destinations: [
                          for (final destination in visibleDestinations)
                            NavigationRailDestination(
                              icon: Icon(destination.icon),
                              label: Text(destination.label),
                            ),
                        ],
                      ),
                      VerticalDivider(
                        width: 1,
                        color: Theme.of(context).colorScheme.tertiary
                            .withValues(alpha: 0.72),
                      ),
                      Expanded(
                        child: IndexedStack(
                          index: selectedIndex,
                          children: screens,
                        ),
                      ),
                    ],
                  )
                : IndexedStack(index: selectedIndex, children: screens),
            bottomNavigationBar: wideLayout
                ? null
                : NavigationBar(
                    selectedIndex: selectedIndex,
                    onDestinationSelected: (index) {
                      setState(
                        () => _selectedPage = visibleDestinations[index].id,
                      );
                    },
                    destinations: [
                      for (final destination in visibleDestinations)
                        NavigationDestination(
                          icon: Icon(destination.icon),
                          label: destination.label,
                        ),
                    ],
                  ),
          );
        },
      ),
    );
  }
}
