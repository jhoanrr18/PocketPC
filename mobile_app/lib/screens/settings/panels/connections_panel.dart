import 'dart:async';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../../core/services/api_service.dart';

class ConnectionsPanel extends StatefulWidget {
  const ConnectionsPanel({
    required this.status,
    required this.connecting,
    required this.addressController,
    required this.tokenController,
    required this.onConnect,
    required this.onScanQr,
    required this.loadNetwork,
    required this.loadPairingQr,
    this.errorMessage,
    super.key,
  });

  final String status;
  final bool connecting;
  final String? errorMessage;
  final TextEditingController addressController;
  final TextEditingController tokenController;
  final Future<void> Function() onConnect;
  final Future<void> Function() onScanQr;
  final Future<SystemNetworkInfo> Function() loadNetwork;
  final Future<Uint8List> Function() loadPairingQr;

  @override
  State<ConnectionsPanel> createState() => _ConnectionsPanelState();
}

class _ConnectionsPanelState extends State<ConnectionsPanel> {
  Timer? _refreshTimer;
  SystemNetworkInfo? _network;
  String? _networkError;
  bool _loadingNetwork = false;
  bool _loadingQr = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!TickerMode.valuesOf(context).enabled) {
      _refreshTimer?.cancel();
      return;
    }
    if (_refreshTimer?.isActive == true) return;
    _refreshNetwork();
    _refreshTimer = Timer.periodic(
      const Duration(seconds: 15),
      (_) => _refreshNetwork(),
    );
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  Future<void> _refreshNetwork() async {
    if (_loadingNetwork) return;
    setState(() {
      _loadingNetwork = true;
      _networkError = null;
    });
    try {
      final network = await widget.loadNetwork();
      if (mounted) setState(() => _network = network);
    } on ApiException catch (error) {
      if (mounted) setState(() => _networkError = error.message);
    } on FormatException catch (error) {
      if (mounted) setState(() => _networkError = error.message);
    } finally {
      if (mounted) setState(() => _loadingNetwork = false);
    }
  }

  Future<void> _showPairingQr() async {
    setState(() => _loadingQr = true);
    try {
      final bytes = await widget.loadPairingQr();
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('QR de emparejamiento'),
          content: SizedBox(
            width: 280,
            height: 280,
            child: Image.memory(bytes, fit: BoxFit.contain),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cerrar'),
            ),
          ],
        ),
      );
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('No se pudo cargar el QR: ${error.message}')),
        );
      }
    } on FormatException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('No se pudo cargar el QR: ${error.message}')),
        );
      }
    } finally {
      if (mounted) setState(() => _loadingQr = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Conexión al agente', style: theme.textTheme.headlineSmall),
        const SizedBox(height: 8),
        const Text('Dirección y estado de red del agente Pocket PC.'),
        const SizedBox(height: 20),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      widget.status == 'Conectado'
                          ? Icons.check_circle_outline
                          : Icons.info_outline,
                      color: widget.status == 'Conectado'
                          ? theme.colorScheme.primary
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 12),
                    Text(
                      'Agente: ${widget.status}',
                      style: theme.textTheme.titleMedium,
                    ),
                    const Spacer(),
                    IconButton(
                      tooltip: 'Actualizar estado de red',
                      onPressed: _loadingNetwork ? null : _refreshNetwork,
                      icon: Icon(_loadingNetwork ? Icons.sync : Icons.refresh),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (_network != null) ...[
                  Text(
                    'IPv4 local: ${_network!.localIpv4 ?? 'No detectada'}'
                    ':${_network!.port}',
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _network!.tailscaleActive
                        ? 'Tailscale activo · ${_network!.tailscaleIpv4}'
                        : 'Tailscale no detectado',
                  ),
                ] else
                  Text(
                    _networkError ??
                        (_loadingNetwork
                            ? 'Consultando interfaces de red...'
                            : 'Estado de red no disponible.'),
                    style: theme.textTheme.bodySmall,
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        if (widget.errorMessage != null && !widget.connecting)
          Card(
            margin: const EdgeInsets.only(bottom: 16),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.error_outline, color: theme.colorScheme.error),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      widget.errorMessage!,
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  ),
                ],
              ),
            ),
          ),
        TextField(
          key: const ValueKey('desktop-agent-address'),
          controller: widget.addressController,
          enabled: !widget.connecting,
          keyboardType: TextInputType.url,
          decoration: const InputDecoration(
            labelText: 'Dirección del PC',
            hintText: '192.168.1.15:8000',
          ),
          onSubmitted: (_) => widget.onConnect(),
        ),
        const SizedBox(height: 14),
        TextField(
          key: const ValueKey('desktop-agent-token'),
          controller: widget.tokenController,
          enabled: !widget.connecting,
          obscureText: true,
          decoration: const InputDecoration(labelText: 'Token de seguridad'),
          onSubmitted: (_) => widget.onConnect(),
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            OutlinedButton.icon(
              key: const ValueKey('desktop-scan-qr'),
              onPressed: widget.connecting ? null : widget.onScanQr,
              icon: const Icon(Icons.qr_code_scanner),
              label: const Text('Escanear QR'),
            ),
            OutlinedButton.icon(
              key: const ValueKey('desktop-show-qr'),
              onPressed: _loadingQr ? null : _showPairingQr,
              icon: Icon(_loadingQr ? Icons.sync : Icons.qr_code_2),
              label: Text(_loadingQr ? 'Cargando QR...' : 'Mostrar QR'),
            ),
            FilledButton.icon(
              key: const ValueKey('desktop-connect'),
              onPressed: widget.connecting ? null : widget.onConnect,
              icon: widget.connecting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.link),
              label: Text(widget.connecting ? 'Conectando...' : 'Conectar'),
            ),
          ],
        ),
        if (widget.connecting)
          const Padding(
            padding: EdgeInsets.only(top: 12),
            child: Text('Conectando al PC...'),
          ),
      ],
    );
  }
}
