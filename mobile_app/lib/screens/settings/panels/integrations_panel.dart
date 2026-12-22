import 'package:material_ui/material_ui.dart';

class IntegrationsPanel extends StatelessWidget {
  const IntegrationsPanel({super.key});

  static const _integrations = [
    (
      name: 'OBS Studio',
      detail: 'Escenas y estado de transmisión',
      icon: Icons.live_tv_outlined,
    ),
    (
      name: 'Discord',
      detail: 'Silenciar y activar audio',
      icon: Icons.headset_mic_outlined,
    ),
    (
      name: 'Steam',
      detail: 'Acceso rápido a juegos',
      icon: Icons.sports_esports_outlined,
    ),
    (
      name: 'Webhooks',
      detail: 'Eventos para servicios externos',
      icon: Icons.webhook_outlined,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Integraciones', style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 8),
        const Text(
          'Estos módulos requieren soporte de conexión en el agente. '
          'Se muestran como pendientes y no ejecutan acciones hasta que ese soporte exista.',
        ),
        const SizedBox(height: 20),
        for (final integration in _integrations)
          Card(
            margin: const EdgeInsets.only(bottom: 12),
            child: ListTile(
              leading: Icon(integration.icon),
              title: Text(integration.name),
              subtitle: Text(integration.detail),
              trailing: const Chip(
                avatar: Icon(Icons.hourglass_top, size: 16),
                label: Text('Pendiente'),
              ),
            ),
          ),
      ],
    );
  }
}
