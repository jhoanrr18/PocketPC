import 'package:material_ui/material_ui.dart';

import '../../../models/app_settings.dart';

class DesignPagesPanel extends StatelessWidget {
  const DesignPagesPanel({
    required this.settings,
    required this.onChanged,
    super.key,
  });

  final AppSettings settings;
  final ValueChanged<AppSettings> onChanged;

  static const _pages = [
    (id: 'dashboard', title: 'Dashboard', icon: Icons.dashboard_outlined),
    (id: 'launcher', title: 'Lanzador', icon: Icons.apps_outlined),
    (id: 'media', title: 'Multimedia', icon: Icons.music_note_outlined),
    (id: 'energy', title: 'Energía', icon: Icons.power_settings_new),
    (id: 'settings', title: 'Ajustes', icon: Icons.settings_outlined),
  ];

  List<String> _orderedVisiblePages() {
    final visible = settings.pages
        .where((id) => id != 'settings' && _pages.any((page) => page.id == id))
        .toList();
    if (visible.isEmpty) visible.add('dashboard');
    return [...visible, 'settings'];
  }

  void _togglePage(BuildContext context, String id, bool enabled) {
    if (id == 'settings') return;
    final pages = _orderedVisiblePages();
    pages.remove('settings');
    if (enabled) {
      if (!pages.contains(id)) pages.add(id);
    } else {
      pages.remove(id);
      if (pages.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Mantén al menos otra página visible.')),
        );
        return;
      }
    }
    onChanged(settings.copyWith(pages: [...pages, 'settings']));
  }

  void _movePage(String id, int offset) {
    final pages = _orderedVisiblePages();
    final index = pages.indexOf(id);
    final target = index + offset;
    if (index < 0 || target < 0 || target >= pages.length - 1) return;
    pages.removeAt(index);
    pages.insert(target, id);
    onChanged(settings.copyWith(pages: pages));
  }

  @override
  Widget build(BuildContext context) {
    final visiblePages = _orderedVisiblePages();
    final orderedPages = [
      ...visiblePages.where((id) => id != 'settings'),
      ..._pages
          .where(
            (page) => page.id != 'settings' && !visiblePages.contains(page.id),
          )
          .map((page) => page.id),
      'settings',
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Páginas visibles',
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 8),
        const Text(
          'Elige qué secciones aparecen y ordena las páginas visibles. '
          'Ajustes siempre estará disponible.',
        ),
        const SizedBox(height: 20),
        Card(
          child: Column(
            children: [
              for (final id in orderedPages)
                Builder(
                  key: ValueKey('desktop-page-$id'),
                  builder: (context) {
                    final page = _pages.firstWhere((item) => item.id == id);
                    final isVisible = visiblePages.contains(id);
                    final index = visiblePages.indexOf(id);
                    final canMoveUp = isVisible && index > 0;
                    final canMoveDown =
                        isVisible &&
                        index >= 0 &&
                        index < visiblePages.length - 2;
                    return Row(
                      children: [
                        Expanded(
                          child: ListTile(
                            leading: Icon(page.icon),
                            title: Text(page.title),
                            subtitle: Text(
                              id == 'settings'
                                  ? 'Siempre visible'
                                  : isVisible
                                  ? 'Página visible'
                                  : 'Oculta',
                            ),
                          ),
                        ),
                        IconButton(
                          key: ValueKey('desktop-page-up-$id'),
                          tooltip: 'Mover ${page.title} arriba',
                          onPressed: canMoveUp ? () => _movePage(id, -1) : null,
                          icon: const Icon(Icons.arrow_upward),
                        ),
                        IconButton(
                          key: ValueKey('desktop-page-down-$id'),
                          tooltip: 'Mover ${page.title} abajo',
                          onPressed: canMoveDown
                              ? () => _movePage(id, 1)
                              : null,
                          icon: const Icon(Icons.arrow_downward),
                        ),
                        Switch(
                          key: ValueKey('desktop-page-switch-$id'),
                          value: isVisible,
                          onChanged: id == 'settings'
                              ? null
                              : (enabled) => _togglePage(context, id, enabled),
                        ),
                        const SizedBox(width: 16),
                      ],
                    );
                  },
                ),
            ],
          ),
        ),
      ],
    );
  }
}
