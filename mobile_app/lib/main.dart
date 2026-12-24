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
import 'models/process_info.dart';
import 'models/program_info.dart';
import 'screens/module_screen.dart';
import 'screens/voice_chat.dart';
import 'screens/dashboard_screen.dart';
import 'screens/energy_screen.dart';
import 'screens/launcher_screen.dart';
import 'screens/media_screen.dart';
import 'screens/qr_scanner_screen.dart';
import 'screens/settings_screen.dart';
import 'widgets/app_background_shell.dart';
import 'widgets/reactive_margins.dart';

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

class _ControlPageState extends State<ControlPage> with WidgetsBindingObserver {
  static const _destinations = [
    (id: 'dashboard', label: 'Dashboard', icon: Icons.dashboard_outlined),
    (id: 'launcher', label: 'Lanzador', icon: Icons.apps_outlined),
    (id: 'media', label: 'Multimedia', icon: Icons.music_note_outlined),
    (id: 'energy', label: 'Energía', icon: Icons.power_settings_new),
    (id: 'steam', label: 'Steam', icon: Icons.sports_esports_outlined),
    (id: 'obs', label: 'OBS Studio', icon: Icons.videocam_outlined),
    (id: 'discord', label: 'Discord', icon: Icons.headset_mic_outlined),
    (id: 'console', label: 'Agente', icon: Icons.terminal),
    (id: 'voice', label: 'Voz IA', icon: Icons.mic_none),
    (id: 'settings', label: 'Ajustes', icon: Icons.settings_outlined),
  ];

  final _addressController = TextEditingController();
  final _tokenController = TextEditingController();
  final _storage = StorageService();
  final _biometricAuth = BiometricAuthService();
  WebSocketChannel? _channel;
  Stream<Map<String, dynamic>>? _statsStream;
  Timer? _pingTimer;
  bool _foreground = true;
  final _visited = <String>{};
  String? _sentView;
  ApiService? _pingApi;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final visible = state == AppLifecycleState.resumed;
    if (_foreground == visible) return;
    setState(() => _foreground = visible);
    if (!visible) {
      _reconnectTimer?.cancel();
    } else if (_status != 'Conectado') {
      _scheduleReconnect();
    }
    _syncView();
  }

  void _selectPage(String page) {
    if (_selectedPage == page) return;
    setState(() => _selectedPage = page);
    _syncView();
    if (page == 'media') _emitPlayback();
  }

  void _syncView() {
    final channel = _channel;
    final api = _pingApi;
    if (channel == null || api == null || _status != 'Conectado') return;
    if (_foreground && _layoutTimer?.isActive != true) {
      unawaited(_refreshLayout(api, channel));
      _layoutTimer = Timer.periodic(
        const Duration(seconds: 12),
        (_) => unawaited(_refreshLayout(api, channel)),
      );
    } else if (!_foreground) {
      _layoutTimer?.cancel();
    }
    final stats = _selectedPage == 'dashboard' || _selectedPage == 'energy';
    final audio =
        _selectedPage == 'media' || widget.settings.media.reactiveMargins;
    final view = !_foreground
        ? 'idle'
        : stats
        ? (audio ? 'full' : 'stats')
        : audio
        ? 'media'
        : 'idle';
    if (_sentView != view) {
      _sentView = view;
      channel.sink.add(jsonEncode({'type': 'view', 'view': view}));
    }
    if (_foreground &&
        _selectedPage == 'dashboard' &&
        widget.settings.widgets.showPing) {
      if (_pingTimer?.isActive != true) _startPingMonitor(api, channel);
    } else {
      _pingTimer?.cancel();
    }
  }

  Timer? _layoutTimer;
  Timer? _reconnectTimer;
  int? _pingMilliseconds;
  String? _pingError;
  bool _pingProbeRunning = false;
  String _status = 'Desconectado';
  bool _connecting = false;
  String? _connectionError;
  bool _shouldReconnect = false;
  String _selectedPage = 'dashboard';
  bool _syncNoticeShown = false;
  final _mediaController = StreamController<MediaPlayback>.broadcast();
  final _bandsNotifier = ValueNotifier<List<double>>(const []);
  Map<String, dynamic> _latestMedia = const {};
  List<double> _latestBands = const [];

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
    _syncView();
  }

  List<String>? _desktopPages;
  String? _appsVersion;
  bool _legacyAgent = false;

  Future<void> _refreshLayout(ApiService api, WebSocketChannel channel) async {
    if (!_foreground ||
        _legacyAgent ||
        _status != 'Conectado' ||
        !identical(channel, _channel)) {
      return;
    }
    try {
      final layout = await api.module('/mobile/layout');
      if (!mounted || !identical(_channel, channel)) return;
      final ids = layout['pages'];
      final known = _destinations.map((d) => d.id).toSet();
      final pages = ids is List
          ? ids.whereType<String>().where(known.contains).toSet().toList()
          : <String>[];
      final version = layout['apps_version']?.toString();
      final next = pages.isEmpty ? null : pages;
      if (_appsVersion == version && _desktopPages?.join() == next?.join()) {
        return;
      }
      setState(() {
        _desktopPages = next;
        _appsVersion = version;
        if (!_visiblePages().contains(_selectedPage)) {
          _selectedPage = _visiblePages().first;
        }
      });
      _syncView();
    } on ApiException catch (e) {
      if (identical(_channel, channel) && e.message == 'Not Found') {
        _legacyAgent = true;
      }
    } on FormatException {
      // Keep the last valid layout until the next ping.
    }
  }

  List<String> _visiblePages() {
    if (_desktopPages != null) return _desktopPages!;
    final pages = widget.settings.pages
        .where((page) => page != 'settings')
        .toList();
    if (pages.isEmpty) pages.add('dashboard');
    return [...pages, 'settings'];
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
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

  Future<List<ProgramInfo>> _loadPrograms() => _requireApi().getPrograms();

  Future<BrowseResult> _browsePrograms(String path) =>
      _requireApi().browse(path);

  Future<Uint8List> _loadMediaBytes(String filename) =>
      _requireApi().getMediaBytes(filename);

  Future<List<String>> _loadPcBackgrounds() => _requireApi().getPcBackgrounds();

  Future<SystemNetworkInfo> _loadSystemNetwork() =>
      _requireApi().getSystemNetwork();

  Future<Uint8List> _loadPairingQr() => _requireApi().getPairingQr();

  Future<int> _measureAgentPing() => _requireApi().measurePing();

  Future<List<ProcessInfo>> _loadProcesses() => _requireApi().getProcesses();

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

  Future<bool> _sendPower(String action, {int? seconds}) async {
    try {
      await _requireApi().sendPower(action, seconds: seconds);
      _showMessage(switch (action) {
        'cancel' => 'Cuenta regresiva cancelada.',
        'hibernate' => 'Hibernación enviada al PC.',
        'logout' => 'Cierre de sesión enviado al PC.',
        'screen_off' => 'Pantalla del PC apagada.',
        'shutdown' when seconds != null => 'Apagado programado en el PC.',
        _ => 'Acción de energía enviada.',
      });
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
    if (_connecting) return;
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
    _reconnectTimer?.cancel();
    _pingMilliseconds = null;
    _pingError = null;
    _resetMedia();
    final previous = _channel;
    _layoutTimer?.cancel();
    _channel = null;
    await previous?.sink.close();
    if (!mounted) return;

    setState(() {
      _connecting = true;
      _desktopPages = null;
      _appsVersion = null;
      _legacyAgent = false;
      if (!_visiblePages().contains(_selectedPage)) {
        _selectedPage = _visiblePages().first;
      }
      _status = 'Conectando...';
      _connectionError = null;
    });

    try {
      await api.verifyConnection();
    } on ApiException catch (error) {
      _failConnection(_connectionErrorMessage(error, server.port));
      return;
    } on FormatException catch (error) {
      _failConnection(_connectionErrorMessage(error, server.port));
      return;
    }

    if (!mounted) return;

    final WebSocketChannel channel;
    try {
      channel = connectWebSocket(
        server.replace(
          scheme: server.scheme == 'https' ? 'wss' : 'ws',
          path: '/ws/stats',
        ),
        token,
      );
      await channel.ready.timeout(ApiService.connectionTimeout);
    } catch (error) {
      _failConnection(_connectionErrorMessage(error, server.port));
      return;
    }

    if (!mounted) {
      await channel.sink.close();
      return;
    }

    setState(() {
      _channel = channel;
      // One subscription consumes settings even if no metrics page is mounted.
      final stats = StreamController<Map<String, dynamic>>.broadcast();
      _watchStats(channel).listen(
        (event) {
          if (identical(_channel, channel) &&
              _foreground &&
              event.containsKey('cpu')) {
            stats.add(event);
          }
        },
        onError: stats.addError,
        onDone: stats.close,
      );
      _statsStream = stats.stream;
      _pingApi = api;
      _sentView = null;
      _connecting = false;
      _status = 'Conectado';
      _connectionError = null;
      _shouldReconnect = true;
    });
    _syncView();

    try {
      await _applyAppSettings(await api.getSettings());
    } on ApiException catch (error) {
      _showMessage('No se pudieron sincronizar los ajustes: ${error.message}');
    } on FormatException catch (error) {
      _showMessage('No se pudieron leer los ajustes: ${error.message}');
    }
  }

  void _failConnection(String message) {
    if (!mounted) return;
    setState(() {
      _connecting = false;
      _status = 'Error de conexión';
      _connectionError = message;
    });
    _showMessage(message);
  }

  String _connectionErrorMessage(Object error, int port) {
    final text = error.toString().toLowerCase();
    if (error is TimeoutException ||
        text.contains('tardó demasiado') ||
        text.contains('timeout') ||
        text.contains('timed out')) {
      return 'El PC no respondió a tiempo en el puerto $port. '
          'Comprueba que el agente esté abierto y ambos dispositivos estén '
          'en la misma red. Si cambió la IP, vuelve a escanear el QR.';
    }
    if (text.contains('token') ||
        text.contains('401') ||
        text.contains('403') ||
        text.contains('no autorizado')) {
      return 'Token de acceso incorrecto. Vuelve a escanear el QR o revisa '
          'el token en pc_agent/config.json.';
    }
    if (text.contains('refused') ||
        text.contains('no such host') ||
        text.contains('failed host lookup') ||
        text.contains('unreachable') ||
        text.contains('no route')) {
      return 'No se pudo conectar al PC (puerto $port). Verifica que el '
          'agente esté abierto en esa IP y que el Firewall permita la conexión.';
    }
    return 'No se pudo conectar al PC (puerto $port). Verifica que el agente '
        'esté abierto, la dirección IP sea correcta y el Firewall permita la '
        'conexión.';
  }

  void _scheduleReconnect() {
    if (!_foreground ||
        !_shouldReconnect ||
        _reconnectTimer?.isActive == true) {
      return;
    }
    _reconnectTimer = Timer(const Duration(seconds: 5), () {
      if (mounted && _shouldReconnect && !_connecting) {
        unawaited(_connect());
      }
    });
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
    _reconnectTimer?.cancel();
    _shouldReconnect = false;
    _pingMilliseconds = null;
    _pingError = null;
    _resetMedia();
    final channel = _channel;
    _layoutTimer?.cancel();
    _channel = null;
    await channel?.sink.close();
    await _storage.clearConnection();
    _addressController.clear();
    _tokenController.clear();
    if (!mounted) return;
    setState(() {
      _statsStream = null;
      _connecting = false;
      _status = 'Desconectado';
      _connectionError = null;
    });
    _showMessage('Se olvidó la conexión guardada.');
  }

  Stream<Map<String, dynamic>> _watchStats(WebSocketChannel channel) {
    final decoded = channel.stream
        .map((event) {
          final value = jsonDecode(event as String);
          if (value is! Map) {
            throw const FormatException('Formato de estadísticas no válido.');
          }
          final message = Map<String, dynamic>.from(value);
          switch (message['type']) {
            case 'audio':
              if (_foreground &&
                  (_selectedPage == 'media' ||
                      widget.settings.media.reactiveMargins)) {
                _handleAudioFrame(message);
              }
            case 'settings_updated':
              final settings = message['settings'];
              if (settings is! Map) {
                throw const FormatException('El PC envió ajustes no válidos.');
              }
              unawaited(
                _applyAppSettings(
                  AppSettings.fromJson(Map<String, dynamic>.from(settings)),
                ),
              );
            default:
              if (message['media'] != null) {
                _applyMediaMetadata(message['media']);
                _emitPlayback();
              }
              message['ping_ms'] = _pingMilliseconds;
              if (_pingError != null) message['ping_error'] = _pingError;
          }
          return message;
        })
        .where((message) => message['type'] != 'audio');

    return decoded.transform(
      StreamTransformer<
        Map<String, dynamic>,
        Map<String, dynamic>
      >.fromHandlers(
        handleError: (error, stackTrace, sink) {
          if (mounted && identical(_channel, channel)) {
            _pingTimer?.cancel();
            final message = _connectionErrorMessage(
              error,
              _serverUri()?.port ?? 8000,
            );
            setState(() {
              _connecting = false;
              _status = 'Desconectado';
              _connectionError = message;
            });
            _scheduleReconnect();
            sink.addError(ApiException(message), stackTrace);
            return;
          }
          sink.addError(error, stackTrace);
        },
        handleDone: (sink) {
          if (mounted && identical(_channel, channel)) {
            _pingTimer?.cancel();
            setState(() {
              _connecting = false;
              _status = 'Desconectado';
              _connectionError =
                  'Se perdió la conexión con el PC. Reintentando '
                  'automáticamente...';
            });
            _scheduleReconnect();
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
      const Duration(seconds: 10),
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

  void _handleAudioFrame(Map<String, dynamic> message) {
    final rawBands = message['audio_bands'];
    _latestBands = rawBands is List
        ? rawBands.map((value) => (value as num).toDouble()).toList()
        : const [];
    _applyMediaMetadata(message['media'], keepBands: true);
    _bandsNotifier.value = _latestBands;
    _emitPlayback();
  }

  void _applyMediaMetadata(Object? media, {bool keepBands = false}) {
    if (media is! Map) return;
    _latestMedia = Map<String, dynamic>.from(media);
    if (!keepBands && _latestMedia['status'] != 'playing') {
      _latestBands = const [];
      _bandsNotifier.value = _latestBands;
    }
  }

  void _emitPlayback() {
    if (_mediaController.isClosed || !_foreground || _selectedPage != 'media') {
      return;
    }
    _mediaController.add(
      MediaPlayback(info: _latestMedia, bands: _latestBands),
    );
  }

  void _resetMedia() {
    _latestMedia = const {};
    _latestBands = const [];
    _bandsNotifier.value = _latestBands;
    _emitPlayback();
  }

  void _changeMediaSettings(MediaSettings media) {
    _changeAppSettingsLocally(widget.settings.copyWith(media: media));
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  void dispose() {
    _layoutTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _pingTimer?.cancel();
    _reconnectTimer?.cancel();
    _addressController.dispose();
    _tokenController.dispose();
    _mediaController.close();
    _bandsNotifier.dispose();
    _channel?.sink.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _visited.add(_selectedPage);
    final dashboard = _foreground && _selectedPage == 'dashboard';
    final screensByPage = <String, Widget>{
      'dashboard': DashboardScreen(
        stream: dashboard ? _statsStream : null,
        status: _status,
        connectionError: _connectionError,
        widgets: widget.settings.widgets,
        loadProcesses: dashboard ? _loadProcesses : null,
      ),
      for (final id in ['steam', 'obs', 'discord', 'console'])
        id: ModuleScreen(
          id: id,
          api: _requireApi,
          active: _foreground && _selectedPage == id && _status == 'Conectado',
        ),
      'voice': VoiceChat(
        api: _requireApi,
        active:
            _foreground && _selectedPage == 'voice' && _status == 'Conectado',
      ),
      'launcher': LauncherScreen(
        version: _appsVersion,
        loadApps: _loadApps,
        loadPrograms: _loadPrograms,
        browse: _browsePrograms,
        openApp: _openApp,
        addApp: _addApp,
        deleteApp: _deleteApp,
        connectionStatus: _status,
      ),
      'media': MediaScreen(
        stream: _mediaController.stream,
        settings: widget.settings.media,
        onAction: _sendMedia,
        onSettingsChanged: _changeMediaSettings,
      ),
      'energy': EnergyScreen(
        onAction: _sendPower,
        onPowerAction: _sendPower,
        authorizeCriticalAction: _authorizeCriticalAction,
        statsStream: _foreground && _selectedPage == 'energy'
            ? _statsStream
            : null,
        confirmCritical: widget.settings.accessibility.confirmPower,
        onConfirmCriticalChanged: (value) => _changeAppSettingsLocally(
          widget.settings.copyWith(
            accessibility: widget.settings.accessibility.copyWith(
              confirmPower: value,
            ),
          ),
        ),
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
        connectionError: _connectionError,
        onConnect: _connect,
        onScanQr: _scanQr,
        onForget: _forgetPc,
        loadNetwork: _loadSystemNetwork,
        loadPairingQr: _loadPairingQr,
        measurePing: _measureAgentPing,
        openScripts: _openScriptsDirectory,
        loadPcBackgrounds: _loadPcBackgrounds,
        loadBackgroundBytes: _loadMediaBytes,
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
        TickerMode(
          key: ValueKey(destination.id),
          enabled: _foreground && destination.id == _selectedPage,
          child: _visited.contains(destination.id)
              ? screensByPage[destination.id]!
              : const SizedBox.shrink(),
        ),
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
      overlay: _foreground && widget.settings.media.reactiveMargins
          ? ReactiveMargins(
              bands: _bandsNotifier,
              style: widget.settings.media.marginStyle,
            )
          : null,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wideLayout =
              constraints.maxWidth >= 600 && visibleDestinations.length > 1;
          return Scaffold(
            backgroundColor: Colors.transparent,
            appBar: AppBar(
              title: const Text('Pocket PC'),
              actions: [
                if (!_visiblePages().contains('settings'))
                  IconButton(
                    tooltip: 'Conexión y ajustes',
                    icon: const Icon(Icons.settings_outlined),
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => Scaffold(
                            appBar: AppBar(title: const Text('Ajustes')),
                            body: screensByPage['settings']!,
                          ),
                        ),
                      );
                    },
                  ),
              ],
            ),
            body: wideLayout
                ? Row(
                    children: [
                      NavigationRail(
                        scrollable: true,
                        selectedIndex: selectedIndex,
                        labelType: NavigationRailLabelType.all,
                        onDestinationSelected: (index) {
                          _selectPage(visibleDestinations[index].id);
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
            bottomNavigationBar: wideLayout || visibleDestinations.length == 1
                ? null
                : visibleDestinations.length > 5
                ? Material(
                    color: Theme.of(context).colorScheme.surface,
                    child: SafeArea(
                      top: false,
                      child: SizedBox(
                        height: 74,
                        child: ListView(
                          scrollDirection: Axis.horizontal,
                          children: [
                            for (final d in visibleDestinations)
                              SizedBox(
                                width: 96,
                                child: TextButton(
                                  onPressed: () => _selectPage(d.id),
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 14,
                                          vertical: 3,
                                        ),
                                        decoration: BoxDecoration(
                                          color: _selectedPage == d.id
                                              ? Theme.of(context)
                                                    .colorScheme
                                                    .secondaryContainer
                                              : null,
                                          borderRadius: BorderRadius.circular(
                                            20,
                                          ),
                                        ),
                                        child: Icon(d.icon),
                                      ),
                                      Text(
                                        d.label,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 12),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  )
                : NavigationBar(
                    selectedIndex: selectedIndex,
                    onDestinationSelected: (index) {
                      _selectPage(visibleDestinations[index].id);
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
