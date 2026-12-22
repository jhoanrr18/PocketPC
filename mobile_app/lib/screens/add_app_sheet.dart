import 'package:material_ui/material_ui.dart';

import '../core/services/api_service.dart';
import '../models/program_info.dart';

enum AddAppSheetResult { added, manual }

/// Selector de programas del PC. Permite elegir entre los programas
/// instalados (Menú Inicio / Escritorio / pc_agent/scripts) o navegar por
/// cualquier carpeta para elegir un archivo sin importar su extensión.
class AddAppSheet extends StatefulWidget {
  const AddAppSheet({
    required this.loadPrograms,
    required this.browse,
    required this.addApp,
    required this.scrollController,
    super.key,
  });

  final Future<List<ProgramInfo>> Function() loadPrograms;
  final Future<BrowseResult> Function(String path) browse;
  final Future<void> Function(ProgramInfo program) addApp;
  final ScrollController scrollController;

  @override
  State<AddAppSheet> createState() => _AddAppSheetState();
}

class _AddAppSheetState extends State<AddAppSheet> {
  final _searchController = TextEditingController();

  String _mode = 'installed';
  String _query = '';

  List<ProgramInfo> _programs = const [];
  bool _loadingPrograms = true;
  String? _programsError;

  BrowseResult? _browse;
  bool _loadingBrowse = false;
  String? _browseError;

  String? _addingPath;

  @override
  void initState() {
    super.initState();
    _loadPrograms();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadPrograms() async {
    try {
      final programs = await widget.loadPrograms();
      if (!mounted) return;
      setState(() {
        _programs = programs;
        _programsError = null;
        _loadingPrograms = false;
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _programsError = error.message;
        _loadingPrograms = false;
      });
    } on FormatException catch (error) {
      if (!mounted) return;
      setState(() {
        _programsError = error.message;
        _loadingPrograms = false;
      });
    }
  }

  Future<void> _loadBrowse(String path) async {
    setState(() {
      _loadingBrowse = true;
      _browseError = null;
    });
    try {
      final result = await widget.browse(path);
      if (!mounted) return;
      setState(() {
        _browse = result;
        _loadingBrowse = false;
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _browseError = error.message;
        _loadingBrowse = false;
      });
    } on FormatException catch (error) {
      if (!mounted) return;
      setState(() {
        _browseError = error.message;
        _loadingBrowse = false;
      });
    }
  }

  void _selectMode(String mode) {
    if (_mode == mode) return;
    setState(() {
      _mode = mode;
      _query = '';
      _searchController.clear();
    });
    if (mode == 'browse' && _browse == null) _loadBrowse('');
  }

  void _setError(String message) {
    setState(() {
      if (_mode == 'installed') {
        _programsError = message;
      } else {
        _browseError = message;
      }
    });
  }

  Future<void> _add(ProgramInfo program) async {
    if (program.isDir) return;
    if (program.type == 'script') {
      final approved = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Aprobar script'),
          content: Text(
            'Al agregar "${program.name}", autorizas su ejecución en el PC sin '
            'argumentos. Añádelo solo si confías en su contenido.\n\n'
            '${program.path}',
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
      _addingPath = program.path;
      _programsError = null;
      _browseError = null;
    });
    try {
      await widget.addApp(program);
      if (mounted) Navigator.pop(context, AddAppSheetResult.added);
    } on ApiException catch (error) {
      if (mounted) _setError(error.message);
    } on FormatException catch (error) {
      if (mounted) _setError(error.message);
    } finally {
      if (mounted) setState(() => _addingPath = null);
    }
  }

  List<ProgramInfo> get _visiblePrograms => _programs
      .where((p) => _query.isEmpty || p.name.toLowerCase().contains(_query))
      .toList();

  List<ProgramInfo> get _visibleEntries => (_browse?.entries ?? const [])
      .where((e) => _query.isEmpty || e.name.toLowerCase().contains(_query))
      .toList();

  String _sourceLabel(ProgramInfo program) {
    final parts = <String>[];
    switch (program.source) {
      case 'menu_inicio':
        parts.add('Menú Inicio');
      case 'escritorio':
        parts.add('Escritorio');
      case 'scripts':
        parts.add('pc_agent/scripts');
      default:
        break;
    }
    if (program.ext.isNotEmpty) parts.add(program.ext.toUpperCase());
    return parts.isEmpty ? program.path : parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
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
                  'Agregar app o script',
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
          const SizedBox(height: 8),
          SegmentedButton<String>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(
                value: 'installed',
                icon: Icon(Icons.desktop_windows),
                label: Text('Instalados'),
              ),
              ButtonSegment(
                value: 'browse',
                icon: Icon(Icons.folder_open),
                label: Text('Explorar PC'),
              ),
            ],
            selected: {_mode},
            onSelectionChanged: (selection) => _selectMode(selection.first),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _searchController,
            onChanged: (value) => setState(() => _query = value.toLowerCase()),
            decoration: InputDecoration(
              isDense: true,
              prefixIcon: const Icon(Icons.search),
              hintText: _mode == 'installed'
                  ? 'Buscar programas instalados'
                  : 'Buscar en la carpeta actual',
            ),
          ),
          if (_mode == 'browse') ...[
            const SizedBox(height: 8),
            _BrowseBar(
              result: _browse,
              onUp: _browse?.parent == null
                  ? null
                  : () => _loadBrowse(_browse!.parent!),
              onRoots: () => _loadBrowse(''),
            ),
          ],
          const SizedBox(height: 8),
          Expanded(child: _buildContent()),
          TextButton.icon(
            onPressed: _addingPath == null
                ? () => Navigator.pop(context, AddAppSheetResult.manual)
                : null,
            icon: const Icon(Icons.edit_outlined),
            label: const Text('Escribir la ruta manualmente'),
          ),
        ],
      ),
    );
  }

  Widget _buildContent() {
    if (_mode == 'installed') {
      final error = _programsError;
      if (_loadingPrograms) return const LinearProgressIndicator();
      if (error != null) return _Message(text: error, isError: true);
      final programs = _visiblePrograms;
      if (programs.isEmpty) {
        return const _Message(text: 'No se encontraron programas.');
      }
      return ListView.builder(
        controller: widget.scrollController,
        itemCount: programs.length,
        itemBuilder: (context, index) {
          final program = programs[index];
          return _ProgramTile(
            icon: program.type == 'script' ? Icons.code : Icons.apps_outlined,
            title: program.name,
            subtitle: _sourceLabel(program),
            key: ValueKey('program-${program.path}'),
            busy: _addingPath == program.path,
            onTap: _addingPath == null ? () => _add(program) : null,
          );
        },
      );
    }

    final error = _browseError;
    if (_loadingBrowse && _browse == null) {
      return const LinearProgressIndicator();
    }
    if (error != null && _browse == null) {
      return _Message(text: error, isError: true);
    }
    final entries = _visibleEntries;
    return Stack(
      children: [
        if (_browse == null)
          const _Message(text: 'Explora las carpetas del PC.')
        else if (entries.isEmpty)
          const _Message(text: 'No hay archivos en esta carpeta.')
        else
          ListView.builder(
            controller: widget.scrollController,
            itemCount: entries.length,
            itemBuilder: (context, index) {
              final entry = entries[index];
              if (entry.isDir) {
                return _ProgramTile(
                  key: ValueKey('dir-${entry.path}'),
                  icon: Icons.folder,
                  title: entry.name,
                  subtitle: entry.path,
                  trailing: const Icon(Icons.chevron_right),
                  onTap: _addingPath == null
                      ? () => _loadBrowse(entry.path)
                      : null,
                );
              }
              return _ProgramTile(
                key: ValueKey('file-${entry.path}'),
                icon: _entryIcon(entry),
                title: entry.name,
                subtitle: entry.ext.isEmpty
                    ? entry.path
                    : '${entry.ext.toUpperCase()} · ${entry.path}',
                busy: _addingPath == entry.path,
                onTap: _addingPath == null ? () => _add(entry) : null,
              );
            },
          ),
        if (_loadingBrowse && _browse != null)
          const Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: LinearProgressIndicator(),
          ),
        if (error != null && _browse != null)
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: _Message(text: error, isError: true),
          ),
      ],
    );
  }

  IconData _entryIcon(ProgramInfo entry) {
    switch (entry.type) {
      case 'script':
        return Icons.code;
      case 'dir':
        return Icons.folder;
      default:
        return entry.ext == '.lnk' || entry.ext == '.url'
            ? Icons.link
            : Icons.insert_drive_file_outlined;
    }
  }
}

class _BrowseBar extends StatelessWidget {
  const _BrowseBar({required this.result, required this.onUp, required this.onRoots});

  final BrowseResult? result;
  final VoidCallback? onUp;
  final VoidCallback onRoots;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        IconButton(
          tooltip: 'Nivel superior',
          visualDensity: VisualDensity.compact,
          onPressed: onUp,
          icon: const Icon(Icons.arrow_upward),
        ),
        IconButton(
          tooltip: 'Raíces',
          visualDensity: VisualDensity.compact,
          onPressed: onRoots,
          icon: const Icon(Icons.home_outlined),
        ),
        const SizedBox(width: 4),
        Expanded(
          child: Text(
            (result?.path.isEmpty ?? true) ? 'Accesos rápidos' : result!.path,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelMedium,
          ),
        ),
      ],
    );
  }
}

class _ProgramTile extends StatelessWidget {
  const _ProgramTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.trailing,
    this.busy = false,
    super.key,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;
  final Widget? trailing;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: accent.withValues(alpha: 0.16),
          child: Icon(icon, color: accent, size: 20),
        ),
        title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(
          subtitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        onTap: onTap,
        trailing: busy
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : trailing ??
                  Icon(Icons.add_circle_outline, color: accent),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.text, this.isError = false});

  final String text;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: isError ? TextStyle(color: theme.colorScheme.error) : null,
        ),
      ),
    );
  }
}
