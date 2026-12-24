import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/services/api_service.dart';

class ModuleScreen extends StatefulWidget {
  const ModuleScreen({
    super.key,
    required this.id,
    required this.api,
    required this.active,
  });
  final String id;
  final ApiService Function() api;
  final bool active;
  @override
  State<ModuleScreen> createState() => _ModuleState();
}

class _ModuleState extends State<ModuleScreen> {
  Timer? timer;
  Map<String, dynamic> data = {};
  String? error;
  bool busy = false;
  int generation = 0;

  @override
  void initState() {
    super.initState();
    sync();
  }

  @override
  void didUpdateWidget(ModuleScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active != oldWidget.active) sync();
  }

  void sync() {
    timer?.cancel();
    generation++;
    busy = false;
    if (!widget.active) {
      data = {};
      return;
    }
    refresh();
    timer = Timer.periodic(
      Duration(seconds: widget.id == 'steam' ? 20 : 6),
      (_) => refresh(),
    );
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Future<void> refresh([Future<void> Function(ApiService)? action]) async {
    if (busy || !widget.active) return;
    final current = generation;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final api = widget.api();
      if (action != null) await action(api);
      final id = widget.id;
      final result = await api.module(
        id == 'console' ? '/system/network' : '/integrations/$id',
      );
      if (id == 'console') {
        result['items'] = (await api.module('/system/logs'))['items'];
      }
      if (mounted && current == generation) data = result;
    } catch (e) {
      if (mounted && current == generation) error = e.toString();
    } finally {
      if (mounted && current == generation) setState(() => busy = false);
    }
  }

  Future<void> obs(String action, [String? value]) async {
    if (action != 'set_scene') {
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(
            action.endsWith('stream')
                ? '¿Cambiar la transmisión en vivo?'
                : '¿Cambiar la grabación?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Confirmar'),
            ),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    await refresh((api) async {
      await api.module('/integrations/obs/action', {
        'action': action,
        'value': ?value,
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final id = widget.id;
    final title = const {
      'obs': 'OBS Studio',
      'steam': 'Steam',
      'discord': 'Discord',
      'console': 'Consola / Agente',
    }[id]!;
    final games = data['games'] as List? ?? [];
    final items = data['items'] as List? ?? [];
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Actualizar',
                      onPressed: busy || !widget.active
                          ? null
                          : () => refresh(),
                      icon: const Icon(Icons.refresh),
                    ),
                  ],
                ),
                if (busy) const LinearProgressIndicator(),
                if (!widget.active) const Text('Conecta el PC desde Ajustes.'),
                if (error != null) Text(error!),
                if (data.isNotEmpty) ...[
                  if (id == 'console') ...[
                    Text(
                      "Red local · ${data['local_ipv4'] ?? 'Sin IP'} · Puerto ${data['port']}",
                    ),
                    Text(
                      data['usb_connected'] == true
                          ? 'USB conectado'
                          : 'USB sin conexión',
                    ),
                    Wrap(
                      children: [
                        for (final a in [
                          'play_pause',
                          'volume_down',
                          'volume_up',
                        ])
                          IconButton(
                            tooltip: const {
                              'play_pause': 'Pausa o reproducción',
                              'volume_down': 'Bajar volumen',
                              'volume_up': 'Subir volumen',
                            }[a],
                            onPressed: busy
                                ? null
                                : () => refresh((api) => api.sendMedia(a)),
                            icon: Icon(
                              a == 'play_pause'
                                  ? Icons.play_arrow
                                  : a == 'volume_up'
                                  ? Icons.volume_up
                                  : Icons.volume_down,
                            ),
                          ),
                      ],
                    ),
                    const Text('Actividad reciente'),
                    for (final item in items.reversed.take(12))
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Text(
                          "${item['time']}  ${item['message']}",
                          style: const TextStyle(fontFamily: 'monospace'),
                        ),
                      ),
                  ],
                  if (id == 'discord' || id == 'steam')
                    Text(data['running'] == true ? 'En ejecución' : 'Cerrado'),
                  if (id == 'discord') ...[
                    Text(data['user']?['name'] ?? 'Cuenta sin vincular'),
                    FilledButton.icon(
                      icon: const Icon(Icons.open_in_new),
                      label: const Text('Abrir Discord'),
                      onPressed: busy
                          ? null
                          : () => refresh((api) async {
                              final apps = await api.getApps();
                              final app = apps
                                  .where(
                                    (a) => a.name.toLowerCase().contains(
                                      'discord',
                                    ),
                                  )
                                  .firstOrNull;
                              if (app == null) {
                                throw const ApiException(
                                  'Agrega Discord a tus atajos desde el PC.',
                                );
                              }
                              await api.openApp(app.id);
                            }),
                    ),
                  ],
                  if (id == 'steam') Text('${games.length} juegos instalados'),
                  if (id == 'obs')
                    if (data['connected'] != true)
                      Text(data['detail'] ?? 'Activa WebSocket en OBS.')
                    else ...[
                      Text("Escena · ${data['scene']}"),
                      Wrap(
                        spacing: 8,
                        children: [
                          for (final scene in data['scenes'])
                            ChoiceChip(
                              label: Text(scene),
                              selected: data['scene'] == scene,
                              onSelected: busy
                                  ? null
                                  : (_) => obs('set_scene', scene),
                            ),
                        ],
                      ),
                      Wrap(
                        spacing: 8,
                        children: [
                          FilledButton(
                            onPressed: busy
                                ? null
                                : () => obs(
                                    data['recording']
                                        ? 'stop_record'
                                        : 'start_record',
                                  ),
                            child: Text(
                              data['recording']
                                  ? 'Detener grabación'
                                  : 'Grabar',
                            ),
                          ),
                          OutlinedButton(
                            onPressed: busy
                                ? null
                                : () => obs(
                                    data['streaming']
                                        ? 'stop_stream'
                                        : 'start_stream',
                                  ),
                            child: Text(
                              data['streaming']
                                  ? 'Finalizar directo'
                                  : 'Transmitir',
                            ),
                          ),
                        ],
                      ),
                    ],
                ],
              ],
            ),
          ),
        ),
        for (final game in games)
          Card(
            child: ListTile(
              title: Text(game['name']),
              trailing: const Icon(Icons.play_circle),
              onTap: busy
                  ? null
                  : () => refresh((api) async {
                      await api.module('/action/steam/launch', {
                        'appid': game['appid'],
                      });
                    }),
            ),
          ),
      ],
    );
  }
}
