import 'package:material_ui/material_ui.dart';

import '../core/services/api_service.dart';
import '../models/app_item.dart';
import 'add_app_sheet.dart';

class LauncherScreen extends StatefulWidget {
  const LauncherScreen({
    required this.loadApps,
    required this.discoverApps,
    required this.openApp,
    required this.addApp,
    required this.deleteApp,
    required this.connectionStatus,
    super.key,
  });

  final Future<List<AppItem>> Function() loadApps;
  final Future<List<AppItem>> Function() discoverApps;
  final Future<void> Function(String id) openApp;
  final Future<void> Function(String name, String path, String type) addApp;
  final Future<void> Function(String id) deleteApp;
  final String connectionStatus;

  @override
  State<LauncherScreen> createState() => _LauncherScreenState();
}

class _LauncherScreenState extends State<LauncherScreen> {
  List<AppItem> _apps = [];
  String? _error;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void didUpdateWidget(covariant LauncherScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.connectionStatus != widget.connectionStatus) _refresh();
  }

  Future<void> _refresh() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final apps = await widget.loadApps();
      if (mounted) setState(() => _apps = apps);
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } on FormatException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _showAddApps() async {
    final result = await showModalBottomSheet<AddAppSheetResult>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.9,
        minChildSize: 0.5,
        maxChildSize: 0.95,
        builder: (context, scrollController) => AddAppSheet(
          discoverApps: widget.discoverApps,
          addApp: (app) => widget.addApp(app.name, app.path, app.type),
          scrollController: scrollController,
        ),
      ),
    );
    if (!mounted) return;
    if (result == AddAppSheetResult.added) {
      await _refresh();
    } else if (result == AddAppSheetResult.manual) {
      await _addManualApp();
    }
  }

  Future<void> _addManualApp() async {
    final nameController = TextEditingController();
    final pathController = TextEditingController();
    var selectedType = 'app';
    final shouldSave = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Agregar manualmente'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: selectedType,
                decoration: const InputDecoration(labelText: 'Tipo'),
                items: const [
                  DropdownMenuItem(
                    value: 'app',
                    child: Text('Aplicación (.exe)'),
                  ),
                  DropdownMenuItem(
                    value: 'script',
                    child: Text('Script aprobado'),
                  ),
                ],
                onChanged: (value) {
                  if (value != null) {
                    setDialogState(() => selectedType = value);
                  }
                },
              ),
              TextField(
                controller: nameController,
                decoration: const InputDecoration(labelText: 'Nombre'),
              ),
              TextField(
                controller: pathController,
                decoration: InputDecoration(
                  labelText: selectedType == 'script'
                      ? 'Ruta dentro de pc_agent/scripts'
                      : 'Ruta al ejecutable .exe',
                  hintText: selectedType == 'script'
                      ? r'C:\...\scripts\backup.py'
                      : r'C:\Program Files\App\app.exe',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Guardar'),
            ),
          ],
        ),
      ),
    );
    final name = nameController.text.trim();
    final path = pathController.text.trim();
    final type = selectedType;
    nameController.dispose();
    pathController.dispose();
    if (shouldSave != true) return;
    final lowerPath = path.toLowerCase();
    final validPath = type == 'app'
        ? lowerPath.endsWith('.exe')
        : ['.py', '.bat', '.ps1'].any(lowerPath.endsWith);
    if (name.isEmpty || !validPath) {
      setState(
        () => _error = type == 'app'
            ? 'Indica un nombre y una ruta .exe válida.'
            : 'Indica un nombre y una ruta .py, .bat o .ps1 válida.',
      );
      return;
    }
    try {
      await widget.addApp(name, path, type);
      await _refresh();
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } on FormatException catch (error) {
      if (mounted) setState(() => _error = error.message);
    }
  }

  Future<void> _removeApp(AppItem app) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Eliminar del Lanzador'),
        content: Text('¿Eliminar ${app.name} del catálogo?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await widget.deleteApp(app.id);
      await _refresh();
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } on FormatException catch (error) {
      if (mounted) setState(() => _error = error.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Lanzador',
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            IconButton(
              onPressed: _loading ? null : _refresh,
              tooltip: 'Actualizar',
              icon: const Icon(Icons.refresh),
            ),
            IconButton(
              onPressed: _showAddApps,
              tooltip: 'Descubrir y agregar',
              icon: const Icon(Icons.add),
            ),
          ],
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(_error!, style: TextStyle(color: Colors.red.shade300)),
          ),
        if (_loading && _apps.isEmpty)
          const Center(child: CircularProgressIndicator())
        else if (_apps.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: Text('No hay aplicaciones. Conéctate al PC o agrega una.'),
            ),
          )
        else
          LayoutBuilder(
            builder: (context, constraints) {
              return GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: _apps.length,
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 180,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                  mainAxisExtent: 150,
                ),
                itemBuilder: (context, index) {
                  final app = _apps[index];
                  return Card(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () async {
                        try {
                          await widget.openApp(app.id);
                        } on ApiException catch (error) {
                          if (mounted) setState(() => _error = error.message);
                        } on FormatException catch (error) {
                          if (mounted) setState(() => _error = error.message);
                        }
                      },
                      onLongPress: () => _removeApp(app),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              app.type == 'script'
                                  ? Icons.code
                                  : Icons.apps_outlined,
                              size: 36,
                            ),
                            const SizedBox(height: 6),
                            Text(
                              app.name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              app.type == 'script' ? 'SCRIPT' : 'APP',
                              style: Theme.of(context).textTheme.labelSmall
                                  ?.copyWith(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .primary,
                                  ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              );
            },
          ),
      ],
    );
  }
}
