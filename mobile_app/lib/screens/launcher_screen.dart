import 'package:material_ui/material_ui.dart';

import '../core/services/api_service.dart';
import '../models/app_item.dart';

class LauncherScreen extends StatefulWidget {
  const LauncherScreen({
    required this.loadApps,
    required this.openApp,
    required this.addApp,
    required this.deleteApp,
    required this.connectionStatus,
    super.key,
  });

  final Future<List<AppItem>> Function() loadApps;
  final Future<void> Function(String id) openApp;
  final Future<void> Function(String name, String path) addApp;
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

  Future<void> _addApp() async {
    final nameController = TextEditingController();
    final pathController = TextEditingController();
    final shouldSave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Agregar aplicación'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameController,
              decoration: const InputDecoration(labelText: 'Nombre'),
            ),
            TextField(
              controller: pathController,
              decoration: const InputDecoration(
                labelText: 'Ruta al ejecutable .exe',
                hintText: r'C:\Program Files\App\app.exe',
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
    );
    final name = nameController.text.trim();
    final path = pathController.text.trim();
    nameController.dispose();
    pathController.dispose();
    if (shouldSave != true) return;
    if (name.isEmpty || !path.toLowerCase().endsWith('.exe')) {
      setState(() => _error = 'Indica un nombre y una ruta .exe válida.');
      return;
    }
    try {
      await widget.addApp(name, path);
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
        title: const Text('Eliminar aplicación'),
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
              onPressed: _addApp,
              tooltip: 'Agregar aplicación',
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
              final columns = constraints.maxWidth >= 900
                  ? 4
                  : constraints.maxWidth >= 600
                  ? 3
                  : 2;
              return GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: _apps.length,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                  childAspectRatio: 1.3,
                ),
                itemBuilder: (context, index) {
                  final app = _apps[index];
                  return Card(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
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
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(Icons.apps, size: 32),
                            const SizedBox(height: 8),
                            Text(app.name, textAlign: TextAlign.center),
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
