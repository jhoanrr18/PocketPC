import 'package:material_ui/material_ui.dart';

import '../core/services/api_service.dart';
import '../models/app_item.dart';

enum AddAppSheetResult { added, manual }

class AddAppSheet extends StatefulWidget {
  const AddAppSheet({
    required this.discoverApps,
    required this.addApp,
    required this.scrollController,
    super.key,
  });

  final Future<List<AppItem>> Function() discoverApps;
  final Future<void> Function(AppItem app) addApp;
  final ScrollController scrollController;

  @override
  State<AddAppSheet> createState() => _AddAppSheetState();
}

class _AddAppSheetState extends State<AddAppSheet> {
  final _searchController = TextEditingController();
  List<AppItem> _apps = [];
  String _query = '';
  String _filter = 'all';
  String? _error;
  String? _addingId;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadApps();
  }

  Future<void> _loadApps() async {
    try {
      final apps = await widget.discoverApps();
      if (!mounted) return;
      setState(() {
        _apps = apps;
        _error = null;
        _loading = false;
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.message;
        _loading = false;
      });
    } on FormatException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.message;
        _loading = false;
      });
    }
  }

  Future<void> _addApp(AppItem app) async {
    if (app.type == 'script') {
      final approved = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Aprobar script'),
          content: Text(
            'Al agregar "${app.name}", autorizas su ejecución en el PC sin '
            'argumentos. Añádelo solo si confías en su contenido.\n\n${app.path}',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Aprobar y agregar'),
            ),
          ],
        ),
      );
      if (approved != true || !mounted) return;
    }

    setState(() {
      _addingId = app.id;
      _error = null;
    });
    try {
      await widget.addApp(app);
      if (mounted) {
        Navigator.pop(context, AddAppSheetResult.added);
      }
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } on FormatException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _addingId = null);
    }
  }

  List<AppItem> get _filteredApps {
    return _apps.where((app) {
      final matchesFilter = _filter == 'all' || app.type == _filter;
      final matchesQuery = app.name.toLowerCase().contains(_query);
      return matchesFilter && matchesQuery;
    }).toList();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final apps = _filteredApps;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        16,
        16,
        MediaQuery.viewInsetsOf(context).bottom + 12,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Agregar al Lanzador',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              IconButton(
                tooltip: 'Cerrar',
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          TextField(
            controller: _searchController,
            onChanged: (value) => setState(() => _query = value.toLowerCase()),
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              labelText: 'Buscar',
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final option in [
                (label: 'Todos', value: 'all'),
                (label: 'Apps', value: 'app'),
                (label: 'Scripts', value: 'script'),
              ])
                ChoiceChip(
                  label: Text(option.label),
                  selected: _filter == option.value,
                  onSelected: (_) => setState(() => _filter = option.value),
                ),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            'Los scripts se buscan solo en pc_agent/scripts y se ejecutan '
            'sin argumentos.',
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                _error!,
                style: TextStyle(color: Colors.red.shade300),
              ),
            ),
          if (_loading) const LinearProgressIndicator(),
          Expanded(
            child: _loading
                ? const SizedBox.shrink()
                : apps.isEmpty
                ? const Center(child: Text('No se encontraron elementos.'))
                : ListView.builder(
                    controller: widget.scrollController,
                    itemCount: apps.length,
                    itemBuilder: (context, index) {
                      final app = apps[index];
                      return Card(
                        key: ValueKey('discover-${app.id}'),
                        child: ListTile(
                          leading: Icon(
                            app.type == 'script'
                                ? Icons.code
                                : Icons.apps_outlined,
                          ),
                          title: Text(app.name),
                          subtitle: Text(
                            app.type == 'script' ? 'Script aprobado' : 'App',
                          ),
                          trailing: IconButton(
                            tooltip: 'Agregar ${app.name}',
                            onPressed: _addingId == null
                                ? () => _addApp(app)
                                : null,
                            icon: _addingId == app.id
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.add_circle_outline),
                          ),
                        ),
                      );
                    },
                  ),
          ),
          TextButton.icon(
            onPressed: _addingId == null
                ? () => Navigator.pop(context, AddAppSheetResult.manual)
                : null,
            icon: const Icon(Icons.edit_outlined),
            label: const Text('Agregar manualmente'),
          ),
        ],
      ),
    );
  }
}
