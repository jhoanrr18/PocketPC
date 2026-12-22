import 'package:material_ui/material_ui.dart';

import '../../../models/app_settings.dart';

class DesignStylesPanel extends StatelessWidget {
  const DesignStylesPanel({
    required this.settings,
    required this.onEditStyles,
    required this.onEditBackground,
    super.key,
  });

  final AppSettings settings;
  final VoidCallback onEditStyles;
  final VoidCallback onEditBackground;

  @override
  Widget build(BuildContext context) {
    final background = settings.background;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Estilos y fondo',
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 8),
        const Text('Los cambios se sincronizan con el teléfono y el agente.'),
        const SizedBox(height: 20),
        Card(
          child: ListTile(
            leading: const Icon(Icons.palette_outlined),
            title: const Text('Estilos y colores'),
            subtitle: Text(
              'Paleta ${settings.theme.preset} · ${settings.theme.colors.join('  ')}',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: onEditStyles,
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: ListTile(
            leading: const Icon(Icons.wallpaper_outlined),
            title: const Text('Fondo multimedia'),
            subtitle: Text(
              background.filename ?? 'Sin imagen, GIF o video configurado',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: onEditBackground,
          ),
        ),
      ],
    );
  }
}
