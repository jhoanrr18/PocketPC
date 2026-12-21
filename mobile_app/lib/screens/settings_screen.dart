import 'package:material_ui/material_ui.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({
    required this.addressController,
    required this.tokenController,
    required this.status,
    required this.connecting,
    required this.onConnect,
    required this.onScanQr,
    required this.onForget,
    super.key,
  });

  final TextEditingController addressController;
  final TextEditingController tokenController;
  final String status;
  final bool connecting;
  final Future<void> Function() onConnect;
  final Future<void> Function() onScanQr;
  final Future<void> Function() onForget;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Conexión y ajustes',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 12),
        Text('Estado: $status'),
        const SizedBox(height: 16),
        TextField(
          controller: addressController,
          keyboardType: TextInputType.url,
          decoration: const InputDecoration(
            labelText: 'Dirección del PC',
            hintText: '192.168.1.15:8000',
            border: OutlineInputBorder(),
          ),
          onSubmitted: (_) => onConnect(),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: tokenController,
          obscureText: true,
          decoration: const InputDecoration(
            labelText: 'Token de seguridad',
            border: OutlineInputBorder(),
          ),
          onSubmitted: (_) => onConnect(),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: onScanQr,
          icon: const Icon(Icons.qr_code_scanner),
          label: const Text('Escanear QR'),
        ),
        FilledButton.icon(
          onPressed: connecting ? null : onConnect,
          icon: Icon(connecting ? Icons.sync : Icons.link),
          label: Text(connecting ? 'Conectando...' : 'Conectar'),
        ),
        const SizedBox(height: 8),
        TextButton.icon(
          onPressed: onForget,
          icon: const Icon(Icons.delete_outline),
          label: const Text('Olvidar PC'),
        ),
      ],
    );
  }
}
