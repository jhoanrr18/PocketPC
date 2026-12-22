import 'package:material_ui/material_ui.dart';

import '../../../core/services/api_service.dart';
import '../../../models/app_settings.dart';

class WidgetsDataPanel extends StatefulWidget {
  const WidgetsDataPanel({
    required this.settings,
    required this.onChanged,
    required this.measurePing,
    super.key,
  });

  final AppSettings settings;
  final ValueChanged<AppSettings> onChanged;
  final Future<int> Function() measurePing;

  @override
  State<WidgetsDataPanel> createState() => _WidgetsDataPanelState();
}

class _WidgetsDataPanelState extends State<WidgetsDataPanel> {
  bool _measuring = false;
  int? _pingMilliseconds;
  String? _pingError;

  Future<void> _measurePing() async {
    setState(() {
      _measuring = true;
      _pingError = null;
    });
    try {
      final ping = await widget.measurePing();
      if (mounted) setState(() => _pingMilliseconds = ping);
    } on ApiException catch (error) {
      if (mounted) setState(() => _pingError = error.message);
    } on FormatException catch (error) {
      if (mounted) setState(() => _pingError = error.message);
    } finally {
      if (mounted) setState(() => _measuring = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final widgets = widget.settings.widgets;
    final options = [
      (title: 'CPU', value: widgets.showCpu),
      (title: 'RAM', value: widgets.showRam),
      (title: 'Hilos', value: widgets.showThreads),
      (title: 'Disco', value: widgets.showDisk),
      (title: 'Ping', value: widgets.showPing),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Widgets y datos',
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 8),
        const Text('Controla qué métricas aparecen en el Dashboard.'),
        const SizedBox(height: 20),
        Card(
          child: Column(
            children: [
              for (final option in options)
                SwitchListTile(
                  key: ValueKey('desktop-widget-${option.title.toLowerCase()}'),
                  title: Text(option.title),
                  subtitle: Text('${option.title} en el Dashboard'),
                  value: option.value,
                  onChanged: (enabled) {
                    final updated = switch (option.title) {
                      'CPU' => widgets.copyWith(showCpu: enabled),
                      'RAM' => widgets.copyWith(showRam: enabled),
                      'Hilos' => widgets.copyWith(showThreads: enabled),
                      'Disco' => widgets.copyWith(showDisk: enabled),
                      _ => widgets.copyWith(showPing: enabled),
                    };
                    widget.onChanged(
                      widget.settings.copyWith(widgets: updated),
                    );
                  },
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Row(
              children: [
                const Icon(Icons.speed_outlined),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _pingMilliseconds == null
                            ? 'Latencia del agente'
                            : 'Ping: $_pingMilliseconds ms',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text(
                        _pingError ??
                            'Mide el tiempo real de respuesta de /stats.',
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                OutlinedButton.icon(
                  key: const ValueKey('measure-agent-ping'),
                  onPressed: _measuring ? null : _measurePing,
                  icon: Icon(_measuring ? Icons.sync : Icons.network_ping),
                  label: Text(_measuring ? 'Midiendo...' : 'Medir ping'),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
