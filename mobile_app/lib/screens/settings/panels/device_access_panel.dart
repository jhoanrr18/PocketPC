import 'package:material_ui/material_ui.dart';

import '../../../models/app_settings.dart';

class DeviceAccessPanel extends StatelessWidget {
  const DeviceAccessPanel({
    required this.settings,
    required this.onChanged,
    super.key,
  });

  final AppSettings settings;
  final ValueChanged<AppSettings> onChanged;

  @override
  Widget build(BuildContext context) {
    final access = settings.accessibility;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Dispositivo y accesibilidad',
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 8),
        const Text(
          'Opciones de visualización y accesibilidad sincronizadas entre dispositivos.',
        ),
        const SizedBox(height: 20),
        Card(
          child: Column(
            children: [
              SwitchListTile(
                key: const ValueKey('desktop-setting-oled'),
                secondary: const Icon(Icons.dark_mode_outlined),
                title: const Text('Modo OLED'),
                subtitle: const Text(
                  'Fondo negro puro; conserva los acentos de color.',
                ),
                value: settings.theme.oledMode,
                onChanged: (enabled) => onChanged(
                  settings.copyWith(
                    theme: settings.theme.copyWith(oledMode: enabled),
                  ),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.format_size),
                title: const Text('Escala de texto'),
                subtitle: Text('${access.textScale}x'),
                trailing: DropdownButton<double>(
                  value: const [0.9, 1.0, 1.15, 1.3].contains(access.textScale)
                      ? access.textScale
                      : 1.0,
                  items: const [
                    DropdownMenuItem(value: 0.9, child: Text('0.9x')),
                    DropdownMenuItem(value: 1.0, child: Text('1.0x')),
                    DropdownMenuItem(value: 1.15, child: Text('1.15x')),
                    DropdownMenuItem(value: 1.3, child: Text('1.3x')),
                  ],
                  onChanged: (value) {
                    if (value == null) return;
                    onChanged(
                      settings.copyWith(
                        accessibility: access.copyWith(textScale: value),
                      ),
                    );
                  },
                ),
              ),
              SwitchListTile(
                key: const ValueKey('desktop-setting-high-contrast'),
                title: const Text('Alto contraste'),
                value: access.highContrast,
                onChanged: (value) => onChanged(
                  settings.copyWith(
                    accessibility: access.copyWith(highContrast: value),
                  ),
                ),
              ),
              SwitchListTile(
                key: const ValueKey('desktop-setting-reduce-motion'),
                title: const Text('Reducir movimiento'),
                subtitle: const Text('Pausa videos y congela los GIFs.'),
                value: access.reduceMotion,
                onChanged: (value) => onChanged(
                  settings.copyWith(
                    accessibility: access.copyWith(reduceMotion: value),
                  ),
                ),
              ),
              SwitchListTile(
                key: const ValueKey('desktop-setting-haptics'),
                title: const Text('Vibración / háptica'),
                value: access.haptics,
                onChanged: (value) => onChanged(
                  settings.copyWith(
                    accessibility: access.copyWith(haptics: value),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
