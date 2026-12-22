import 'package:material_ui/material_ui.dart';

class SystemAdminPanel extends StatefulWidget {
  const SystemAdminPanel({
    required this.status,
    required this.address,
    required this.openScripts,
    required this.onForget,
    super.key,
  });

  final String status;
  final String address;
  final Future<void> Function() openScripts;
  final Future<void> Function() onForget;

  @override
  State<SystemAdminPanel> createState() => _SystemAdminPanelState();
}

class _SystemAdminPanelState extends State<SystemAdminPanel> {
  bool _openingScripts = false;
  bool _forgetting = false;

  Future<void> _openScripts() async {
    setState(() => _openingScripts = true);
    try {
      await widget.openScripts();
    } finally {
      if (mounted) setState(() => _openingScripts = false);
    }
  }

  Future<void> _forgetPc() async {
    setState(() => _forgetting = true);
    try {
      await widget.onForget();
    } finally {
      if (mounted) setState(() => _forgetting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Administración del sistema',
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 8),
        const Text('Estado del agente local y herramientas administrativas.'),
        const SizedBox(height: 20),
        Card(
          child: ListTile(
            leading: const Icon(Icons.computer_outlined),
            title: const Text('Agente Pocket PC'),
            subtitle: Text('Estado: ${widget.status} · ${widget.address}'),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Row(
              children: [
                const Icon(Icons.folder_open_outlined),
                const SizedBox(width: 14),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Carpeta pc_agent/scripts'),
                      Text(
                        'Abre la carpeta permitida en el Explorador de Windows.',
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                FilledButton.icon(
                  key: const ValueKey('open-agent-scripts'),
                  onPressed: _openingScripts ? null : _openScripts,
                  icon: Icon(_openingScripts ? Icons.sync : Icons.open_in_new),
                  label: Text(
                    _openingScripts ? 'Abriendo...' : 'Abrir carpeta',
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
        OutlinedButton.icon(
          key: const ValueKey('forget-pc-desktop'),
          onPressed: _forgetting ? null : _forgetPc,
          icon: const Icon(Icons.link_off),
          label: Text(_forgetting ? 'Olvidando...' : 'Olvidar PC'),
          style: OutlinedButton.styleFrom(
            foregroundColor: Theme.of(context).colorScheme.error,
            side: BorderSide(color: Theme.of(context).colorScheme.error),
          ),
        ),
      ],
    );
  }
}
