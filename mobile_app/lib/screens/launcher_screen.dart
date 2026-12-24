import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/services/api_service.dart';
import '../models/app_item.dart';
import '../models/program_info.dart';
import '../widgets/glass_card.dart';
import 'add_app_sheet.dart';

class LauncherScreen extends StatefulWidget {
  const LauncherScreen({
    this.version,
    required this.loadApps,
    required this.loadPrograms,
    required this.browse,
    required this.openApp,
    required this.addApp,
    required this.deleteApp,
    required this.connectionStatus,
    super.key,
  });

  final Future<List<AppItem>> Function() loadApps;
  final Future<List<ProgramInfo>> Function() loadPrograms;
  final Future<BrowseResult> Function(String path) browse;
  final Future<void> Function(String id) openApp;
  final Future<void> Function(String name, String path, String type) addApp;
  final Future<void> Function(String id) deleteApp;
  final String? version;
  final String connectionStatus;

  @override
  State<LauncherScreen> createState() => _LauncherScreenState();
}

class _LauncherScreenState extends State<LauncherScreen> {
  final _searchController = TextEditingController();
  List<AppItem> _apps = [];
  String _query = '';
  String _filter = 'all';
  String? _error;
  String? _openingId;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void didUpdateWidget(covariant LauncherScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.connectionStatus != widget.connectionStatus ||
        oldWidget.version != widget.version) {
      _refresh();
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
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

  Future<void> _open(AppItem app) async {
    setState(() => _openingId = app.id);
    try {
      await widget.openApp(app.id);
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } on FormatException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _openingId = null);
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
          loadPrograms: widget.loadPrograms,
          browse: widget.browse,
          addApp: (program) =>
              widget.addApp(program.name, program.path, program.type),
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
                    child: Text('Aplicación o archivo'),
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
                      : 'Ruta al archivo en el PC',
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
    if (name.isEmpty || path.isEmpty) {
      setState(() => _error = 'Indica un nombre y una ruta válida.');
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

  List<AppItem> get _filteredApps {
    return _apps.where((app) {
      final matchesFilter = _filter == 'all' || app.type == _filter;
      final matchesQuery =
          _query.isEmpty || app.name.toLowerCase().contains(_query);
      return matchesFilter && matchesQuery;
    }).toList();
  }

  int get _appCount => _apps.where((app) => app.type != 'script').length;
  int get _scriptCount => _apps.where((app) => app.type == 'script').length;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final apps = _filteredApps;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Lanzador', style: theme.textTheme.titleLarge),
                  const SizedBox(height: 2),
                  Text(
                    'Abre programas y scripts del PC al instante.',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            IconButton(
              onPressed: _loading ? null : _refresh,
              tooltip: 'Actualizar',
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        const SizedBox(height: 12),
        GlassCard(
          padding: const EdgeInsets.all(14),
          child: Column(
            children: [
              TextField(
                controller: _searchController,
                onChanged: (value) =>
                    setState(() => _query = value.toLowerCase()),
                decoration: const InputDecoration(
                  isDense: true,
                  prefixIcon: Icon(Icons.search),
                  hintText: 'Buscar en el catálogo',
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _showAddApps,
                  icon: const Icon(Icons.add),
                  label: const Text('Agregar app o script'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        SegmentedButton<String>(
          showSelectedIcon: false,
          segments: [
            ButtonSegment(
              value: 'all',
              icon: const Icon(Icons.apps),
              label: Text('Todos · ${_apps.length}'),
            ),
            ButtonSegment(
              value: 'app',
              icon: const Icon(Icons.window),
              label: Text('Apps · $_appCount'),
            ),
            ButtonSegment(
              value: 'script',
              icon: const Icon(Icons.code),
              label: Text('Scripts · $_scriptCount'),
            ),
          ],
          selected: {_filter},
          onSelectionChanged: (selection) =>
              setState(() => _filter = selection.first),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              _error!,
              style: TextStyle(color: theme.colorScheme.error),
            ),
          ),
        const SizedBox(height: 16),
        if (_loading && _apps.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 40),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (apps.isEmpty)
          GlassCard(
            child: Column(
              children: [
                Icon(
                  Icons.desktop_windows,
                  size: 34,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(height: 10),
                Text(
                  _apps.isEmpty
                      ? 'No hay programas todavía. Usa «Agregar app o script» o conéctate.'
                      : 'Ningún resultado para el filtro actual.',
                  textAlign: TextAlign.center,
                ),
                if (_apps.isEmpty) ...[
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: _showAddApps,
                    icon: const Icon(Icons.add),
                    label: const Text('Agregar app o script'),
                  ),
                ],
              ],
            ),
          )
        else
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: apps.length,
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 180,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              mainAxisExtent: 162,
            ),
            itemBuilder: (context, index) {
              final app = apps[index];
              return _AppCard(
                app: app,
                opening: _openingId == app.id,
                onOpen: () => _open(app),
                onDelete: () => _removeApp(app),
              );
            },
          ),
      ],
    );
  }
}

class _AppCard extends StatefulWidget {
  const _AppCard({
    required this.app,
    required this.opening,
    required this.onOpen,
    required this.onDelete,
  });

  final AppItem app;
  final bool opening;
  final VoidCallback onOpen;
  final VoidCallback onDelete;

  @override
  State<_AppCard> createState() => _AppCardState();
}

class _AppCardState extends State<_AppCard> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed != value) setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isScript = widget.app.type == 'script';
    final accent = isScript
        ? const Color(0xFFA78BFA)
        : theme.colorScheme.primary;
    final gradient = isScript
        ? const [Color(0xFFA78BFA), Color(0xFFF0ABFC)]
        : [theme.colorScheme.primary, theme.colorScheme.tertiary];
    final trimmed = widget.app.name.trim();
    final initial = trimmed.isEmpty
        ? '?'
        : String.fromCharCode(trimmed.runes.first).toUpperCase();

    return Listener(
      onPointerDown: (_) => _setPressed(true),
      onPointerUp: (_) => _setPressed(false),
      onPointerCancel: (_) => _setPressed(false),
      child: AnimatedScale(
        scale: _pressed ? 0.94 : 1,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOut,
        child: GlassCard(
          accent: accent,
          padding: const EdgeInsets.all(14),
          onTap: () {
            HapticFeedback.lightImpact();
            widget.onOpen();
          },
          onLongPress: () {
            HapticFeedback.mediumImpact();
            widget.onDelete();
          },
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 56,
                height: 56,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: gradient,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: accent.withValues(alpha: 0.45),
                      blurRadius: 18,
                      spreadRadius: -3,
                    ),
                  ],
                ),
                child: widget.opening
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : isScript
                    ? const Icon(Icons.code, size: 26, color: Colors.white)
                    : Text(
                        initial,
                        style: theme.textTheme.titleLarge?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
              ),
              const SizedBox(height: 10),
              Text(
                widget.app.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleSmall,
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 3,
                ),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: accent.withValues(alpha: 0.45)),
                ),
                child: Text(
                  isScript ? 'SCRIPT' : 'APP',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: accent,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
