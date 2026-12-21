import 'package:material_ui/material_ui.dart';

class EnergyScreen extends StatelessWidget {
  const EnergyScreen({
    required this.onAction,
    required this.authorizeCriticalAction,
    super.key,
  });

  final Future<void> Function(String action) onAction;
  final Future<bool> Function() authorizeCriticalAction;

  Future<void> _confirm(
    BuildContext context,
    String action,
    String label,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('$label el PC?'),
        content: const Text(
          'El apagado o reinicio se programará en 30 segundos y se puede cancelar.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Volver'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(label),
          ),
        ],
      ),
    );
    if (confirmed == true && await authorizeCriticalAction()) {
      await onAction(action);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('Energía', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        const Text('Las acciones críticas solicitan confirmación.'),
        const SizedBox(height: 16),
        OutlinedButton.icon(
          onPressed: () => onAction('lock'),
          icon: const Icon(Icons.lock),
          label: const Text('Bloquear pantalla'),
        ),
        OutlinedButton.icon(
          onPressed: () => onAction('sleep'),
          icon: const Icon(Icons.bedtime),
          label: const Text('Suspender'),
        ),
        FilledButton.tonalIcon(
          onPressed: () => _confirm(context, 'restart', 'Reiniciar'),
          icon: const Icon(Icons.restart_alt),
          label: const Text('Reiniciar en 30 s'),
        ),
        FilledButton.tonalIcon(
          onPressed: () => _confirm(context, 'shutdown', 'Apagar'),
          icon: const Icon(Icons.power_settings_new),
          label: const Text('Apagar en 30 s'),
        ),
        TextButton.icon(
          onPressed: () => onAction('cancel'),
          icon: const Icon(Icons.cancel_outlined),
          label: const Text('Cancelar apagado/reinicio'),
        ),
      ],
    );
  }
}
