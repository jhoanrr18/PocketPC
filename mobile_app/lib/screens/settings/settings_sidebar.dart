import 'package:material_ui/material_ui.dart';

import 'settings_section_id.dart';

class SettingsSidebar extends StatefulWidget {
  const SettingsSidebar({
    required this.selected,
    required this.statuses,
    required this.onSelected,
    super.key,
  });

  final SettingsSectionId selected;
  final Map<SettingsSectionId, String> statuses;
  final ValueChanged<SettingsSectionId> onSelected;

  @override
  State<SettingsSidebar> createState() => _SettingsSidebarState();
}

class _SettingsSidebarState extends State<SettingsSidebar> {
  final _filterController = TextEditingController();

  @override
  void dispose() {
    _filterController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = _filterController.text.trim().toLowerCase();
    final matchingSections = settingsSections.where((section) {
      return query.isEmpty ||
          section.title.toLowerCase().contains(query) ||
          section.group.toLowerCase().contains(query);
    }).toList();
    final groups = matchingSections.map((section) => section.group).toSet();

    return Container(
      key: const ValueKey('desktop-settings-sidebar'),
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Centro de administración',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  'Configura Pocket PC',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 18),
                TextField(
                  key: const ValueKey('desktop-settings-filter'),
                  controller: _filterController,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    labelText: 'Filtrar ajustes',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: _filterController.text.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Limpiar filtro',
                            onPressed: () {
                              _filterController.clear();
                              setState(() {});
                            },
                            icon: const Icon(Icons.close),
                          ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 18),
              children: [
                for (final group in groups) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 18, 12, 7),
                    child: Text(
                      group,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        letterSpacing: 1.1,
                        fontWeight: FontWeight.w700,
                        color: Theme.of(context).colorScheme.tertiary,
                      ),
                    ),
                  ),
                  for (final section in matchingSections.where(
                    (item) => item.group == group,
                  ))
                    _SidebarItem(
                      section: section,
                      selected: widget.selected == section,
                      status: widget.statuses[section] ?? '',
                      onTap: () => widget.onSelected(section),
                    ),
                ],
                if (matchingSections.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(12),
                    child: Text('No se encontraron ajustes.'),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SidebarItem extends StatelessWidget {
  const _SidebarItem({
    required this.section,
    required this.selected,
    required this.status,
    required this.onTap,
  });

  final SettingsSectionId section;
  final bool selected;
  final String status;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: selected
            ? scheme.secondary.withValues(alpha: 0.16)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: ListTile(
          key: ValueKey('settings-sidebar-${section.name}'),
          dense: true,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          leading: Icon(
            section.icon,
            color: selected ? scheme.secondary : null,
          ),
          title: Text(
            section.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: selected ? scheme.secondary : null,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
          trailing: SizedBox(
            width: 72,
            child: Text(
              status,
              textAlign: TextAlign.end,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: selected ? scheme.secondary : scheme.onSurfaceVariant,
              ),
            ),
          ),
          selected: selected,
          onTap: onTap,
        ),
      ),
    );
  }
}
