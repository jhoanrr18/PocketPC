import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_colorpicker/flutter_colorpicker.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme/theme_presets.dart';
import '../core/services/api_service.dart';
import '../models/app_settings.dart';
import 'settings/desktop_settings_layout.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    required this.settings,
    required this.onSettingsChanged,
    required this.onPersistSettings,
    required this.uploadBackground,
    required this.deleteBackground,
    required this.addressController,
    required this.tokenController,
    required this.status,
    required this.connecting,
    required this.onConnect,
    required this.onScanQr,
    required this.onForget,
    required this.loadNetwork,
    required this.loadPairingQr,
    required this.measurePing,
    required this.openScripts,
    super.key,
  });

  final AppSettings settings;
  final ValueChanged<AppSettings> onSettingsChanged;
  final Future<bool> Function(AppSettings settings) onPersistSettings;
  final Future<AppSettings?> Function(PlatformFile file) uploadBackground;
  final Future<AppSettings?> Function() deleteBackground;
  final TextEditingController addressController;
  final TextEditingController tokenController;
  final String status;
  final bool connecting;
  final Future<void> Function() onConnect;
  final Future<void> Function() onScanQr;
  final Future<void> Function() onForget;
  final Future<SystemNetworkInfo> Function() loadNetwork;
  final Future<Uint8List> Function() loadPairingQr;
  final Future<int> Function() measurePing;
  final Future<void> Function() openScripts;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  static const _pages = [
    (id: 'dashboard', label: 'Dashboard'),
    (id: 'launcher', label: 'Lanzador'),
    (id: 'media', label: 'Multimedia'),
    (id: 'energy', label: 'Energía'),
    (id: 'settings', label: 'Ajustes'),
  ];
  static const _textScales = [0.9, 1.0, 1.15, 1.3];

  final _filterController = TextEditingController();
  AppSettings _settings = const AppSettings();
  AppSettings _confirmedSettings = const AppSettings();
  Timer? _persistTimer;
  AppSettings? _pendingSettings;
  bool _persisting = false;

  @override
  void initState() {
    super.initState();
    _settings = widget.settings;
    _confirmedSettings = widget.settings;
  }

  @override
  void didUpdateWidget(covariant SettingsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.settings != widget.settings) {
      _settings = widget.settings;
      if (_pendingSettings == null && !_persisting) {
        _confirmedSettings = widget.settings;
      }
    }
  }

  @override
  void dispose() {
    _persistTimer?.cancel();
    _filterController.dispose();
    super.dispose();
  }

  void _changeSettings(AppSettings settings) {
    _pendingSettings = settings;
    setState(() => _settings = settings);
    widget.onSettingsChanged(settings);
    _persistTimer?.cancel();
    _persistTimer = Timer(const Duration(milliseconds: 350), _flushPending);
  }

  Future<void> _flushPending() async {
    if (_persisting) return;
    _persisting = true;
    try {
      while (_pendingSettings != null) {
        final settings = _pendingSettings!;
        _pendingSettings = null;
        var persisted = false;
        try {
          persisted = await widget.onPersistSettings(settings);
        } on ApiException catch (error) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('No se pudieron sincronizar los ajustes: $error'),
              ),
            );
          }
        } on FormatException catch (error) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('No se pudieron guardar los ajustes: $error'),
              ),
            );
          }
        }
        if (!mounted) return;
        if (persisted) {
          _confirmedSettings = settings;
        } else if (_pendingSettings == null) {
          setState(() => _settings = _confirmedSettings);
          widget.onSettingsChanged(_confirmedSettings);
        }
      }
    } finally {
      _persisting = false;
    }
  }

  bool _matches(String category, String label) {
    final query = _filterController.text.trim().toLowerCase();
    return query.isEmpty ||
        category.toLowerCase().contains(query) ||
        label.toLowerCase().contains(query);
  }

  Widget _section(String title, List<_SettingsRow> rows) {
    final visibleRows = rows
        .where((row) => _matches(title, row.label))
        .toList();
    if (visibleRows.isEmpty) return const SizedBox.shrink();

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title.toUpperCase(),
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                letterSpacing: 1.1,
                fontWeight: FontWeight.w700,
                color: Theme.of(context).colorScheme.secondary,
              ),
            ),
            const SizedBox(height: 8),
            for (final row in visibleRows) row.builder(),
          ],
        ),
      ),
    );
  }

  Widget _switchRow({
    required String keyName,
    required String title,
    required bool value,
    required ValueChanged<bool> onChanged,
    String? subtitle,
    bool enabled = true,
  }) {
    return ListTile(
      key: ValueKey(keyName),
      contentPadding: EdgeInsets.zero,
      title: Text(title),
      subtitle: subtitle == null ? null : Text(subtitle),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(value ? 'Activado' : 'Desactivado'),
          Switch(
            key: ValueKey('$keyName-switch'),
            value: value,
            onChanged: enabled ? onChanged : null,
          ),
        ],
      ),
      onTap: enabled ? () => onChanged(!value) : null,
    );
  }

  String _paletteName() {
    final colors = _settings.theme.colors.join(',');
    for (final palette in ThemePresets.palettes) {
      if (palette.colors.map(_colorHex).join(',') == colors) {
        return palette.name;
      }
    }
    return switch (_settings.theme.preset) {
      'neon' => 'Neón',
      'pastel' => 'Pastel',
      'minimal' || 'simple' => 'Minimal',
      _ => 'Personalizado',
    };
  }

  String _colorHex(Color color) =>
      '#${color.toARGB32().toRadixString(16).substring(2).toUpperCase()}';

  Future<void> _openThemeEditor() => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    clipBehavior: Clip.antiAlias,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (context) => FractionallySizedBox(
      heightFactor: 0.9,
      child: _ThemeEditorSheet(settings: _settings, onChanged: _changeSettings),
    ),
  );

  Future<void> _openBackgroundEditor() => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    clipBehavior: Clip.antiAlias,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (context) => FractionallySizedBox(
      heightFactor: 0.9,
      child: _BackgroundEditorSheet(
        settings: _settings,
        onChanged: _changeSettings,
        onUpload: widget.uploadBackground,
        onDelete: widget.deleteBackground,
      ),
    ),
  );

  void _togglePage(String id, bool enabled) {
    if (id == 'settings') return;
    final pages = List<String>.of(_settings.pages);
    if (enabled) {
      if (!pages.contains(id)) pages.add(id);
    } else {
      final otherPages = pages.where(
        (page) => page != 'settings' && page != id,
      );
      if (otherPages.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Mantén al menos otra página visible.')),
        );
        return;
      }
      pages.remove(id);
    }
    _changeSettings(_settings.copyWith(pages: pages));
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 900 ||
            MediaQuery.sizeOf(context).width >= 900) {
          return DesktopSettingsLayout(
            settings: _settings,
            onSettingsChanged: _changeSettings,
            onEditStyles: _openThemeEditor,
            onEditBackground: _openBackgroundEditor,
            status: widget.status,
            connecting: widget.connecting,
            addressController: widget.addressController,
            tokenController: widget.tokenController,
            onConnect: widget.onConnect,
            onScanQr: widget.onScanQr,
            loadNetwork: widget.loadNetwork,
            loadPairingQr: widget.loadPairingQr,
            measurePing: widget.measurePing,
            openScripts: widget.openScripts,
            onForget: widget.onForget,
          );
        }
        return _buildMobileSettings(context);
      },
    );
  }

  Widget _buildMobileSettings(BuildContext context) {
    final theme = _settings.theme;
    final accessibility = _settings.accessibility;
    final widgets = _settings.widgets;
    final rows = <Widget>[
      _section('Diseño y estilo', [
        _SettingsRow(
          label: 'Estilos y Colores',
          builder: () => ListTile(
            key: const ValueKey('setting-theme'),
            contentPadding: EdgeInsets.zero,
            title: const Text('Estilos y Colores'),
            subtitle: const Text('Paletas y combinación personalizada'),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(_paletteName()),
                const SizedBox(width: 8),
                const Icon(Icons.chevron_right),
              ],
            ),
            onTap: _openThemeEditor,
          ),
        ),
        _SettingsRow(
          label: 'Modo OLED',
          builder: () => _switchRow(
            keyName: 'setting-oled',
            title: 'Modo OLED',
            subtitle: 'Usa fondo negro puro para ahorrar batería',
            value: theme.oledMode,
            onChanged: (value) => _changeSettings(
              _settings.copyWith(theme: theme.copyWith(oledMode: value)),
            ),
          ),
        ),
        _SettingsRow(
          label: 'Fondo Multimedia',
          builder: () => ListTile(
            key: const ValueKey('setting-background'),
            contentPadding: EdgeInsets.zero,
            title: const Text('Fondo Multimedia'),
            subtitle: Text(
              _settings.background.filename ?? 'Sin fondo configurado',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: _openBackgroundEditor,
          ),
        ),
        for (final page in _pages)
          _SettingsRow(
            label: 'Páginas visibles ${page.label}',
            builder: () => _switchRow(
              keyName: 'setting-page-${page.id}',
              title: page.label,
              subtitle: 'Página visible',
              value: _settings.pages.contains(page.id),
              enabled: page.id != 'settings',
              onChanged: (value) => _togglePage(page.id, value),
            ),
          ),
      ]),
      _section('Accesibilidad', [
        _SettingsRow(
          label: 'Escala de texto',
          builder: () => ListTile(
            key: const ValueKey('setting-text-scale'),
            contentPadding: EdgeInsets.zero,
            title: const Text('Escala de texto'),
            subtitle: Text('${accessibility.textScale}x'),
            trailing: DropdownButton<double>(
              value: _textScales.contains(accessibility.textScale)
                  ? accessibility.textScale
                  : 1.0,
              items: const [
                DropdownMenuItem(value: 0.9, child: Text('Compacto 0.9x')),
                DropdownMenuItem(value: 1.0, child: Text('Normal 1.0x')),
                DropdownMenuItem(value: 1.15, child: Text('Grande 1.15x')),
                DropdownMenuItem(value: 1.3, child: Text('Extra 1.3x')),
              ],
              onChanged: (value) {
                if (value == null) return;
                _changeSettings(
                  _settings.copyWith(
                    accessibility: accessibility.copyWith(textScale: value),
                  ),
                );
              },
            ),
          ),
        ),
        _SettingsRow(
          label: 'Alto contraste',
          builder: () => _switchRow(
            keyName: 'setting-high-contrast',
            title: 'Alto contraste',
            value: accessibility.highContrast,
            onChanged: (value) => _changeSettings(
              _settings.copyWith(
                accessibility: accessibility.copyWith(highContrast: value),
              ),
            ),
          ),
        ),
        _SettingsRow(
          label: 'Reducir movimiento',
          builder: () => _switchRow(
            keyName: 'setting-reduce-motion',
            title: 'Reducir movimiento',
            subtitle: 'Pausa videos y congela los GIFs',
            value: accessibility.reduceMotion,
            onChanged: (value) => _changeSettings(
              _settings.copyWith(
                accessibility: accessibility.copyWith(reduceMotion: value),
              ),
            ),
          ),
        ),
        _SettingsRow(
          label: 'Vibración háptica',
          builder: () => _switchRow(
            keyName: 'setting-haptics',
            title: 'Vibración / háptica',
            value: accessibility.haptics,
            onChanged: (value) => _changeSettings(
              _settings.copyWith(
                accessibility: accessibility.copyWith(haptics: value),
              ),
            ),
          ),
        ),
      ]),
      _section('Widgets y datos', [
        _SettingsRow(
          label: 'CPU',
          builder: () => _switchRow(
            keyName: 'setting-widget-cpu',
            title: 'CPU',
            value: widgets.showCpu,
            onChanged: (value) => _changeSettings(
              _settings.copyWith(widgets: widgets.copyWith(showCpu: value)),
            ),
          ),
        ),
        _SettingsRow(
          label: 'RAM',
          builder: () => _switchRow(
            keyName: 'setting-widget-ram',
            title: 'RAM',
            value: widgets.showRam,
            onChanged: (value) => _changeSettings(
              _settings.copyWith(widgets: widgets.copyWith(showRam: value)),
            ),
          ),
        ),
        _SettingsRow(
          label: 'Hilos',
          builder: () => _switchRow(
            keyName: 'setting-widget-threads',
            title: 'Hilos',
            value: widgets.showThreads,
            onChanged: (value) => _changeSettings(
              _settings.copyWith(widgets: widgets.copyWith(showThreads: value)),
            ),
          ),
        ),
        _SettingsRow(
          label: 'Disco',
          builder: () => _switchRow(
            keyName: 'setting-widget-disk',
            title: 'Disco',
            value: widgets.showDisk,
            onChanged: (value) => _changeSettings(
              _settings.copyWith(widgets: widgets.copyWith(showDisk: value)),
            ),
          ),
        ),
        _SettingsRow(
          label: 'Ping',
          builder: () => _switchRow(
            keyName: 'setting-widget-ping',
            title: 'Ping',
            value: widgets.showPing,
            onChanged: (value) => _changeSettings(
              _settings.copyWith(widgets: widgets.copyWith(showPing: value)),
            ),
          ),
        ),
      ]),
      _section('Conexión y sistema', [
        _SettingsRow(
          label: 'Estado de conexión',
          builder: () => ListTile(
            key: const ValueKey('setting-connection-status'),
            contentPadding: EdgeInsets.zero,
            title: const Text('Conexión al PC'),
            trailing: Text(widget.status),
          ),
        ),
        _SettingsRow(
          label: 'Dirección del PC IP puerto',
          builder: () => Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: TextField(
              controller: widget.addressController,
              keyboardType: TextInputType.url,
              decoration: InputDecoration(
                labelText: 'Dirección del PC',
                hintText: '192.168.1.15:8000',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 18,
                ),
              ),
              onSubmitted: (_) => widget.onConnect(),
            ),
          ),
        ),
        _SettingsRow(
          label: 'Token de seguridad',
          builder: () => Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: TextField(
              controller: widget.tokenController,
              obscureText: true,
              decoration: InputDecoration(
                labelText: 'Token de seguridad',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 18,
                ),
              ),
              onSubmitted: (_) => widget.onConnect(),
            ),
          ),
        ),
        _SettingsRow(
          label: 'Escanear QR Conectar',
          builder: () => Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: widget.onScanQr,
                  icon: const Icon(Icons.qr_code_scanner),
                  label: const Text('Escanear QR'),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      vertical: 16,
                      horizontal: 12,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton.icon(
                  onPressed: widget.connecting ? null : widget.onConnect,
                  icon: Icon(widget.connecting ? Icons.sync : Icons.link),
                  label: Text(widget.connecting ? 'Conectando...' : 'Conectar'),
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      vertical: 16,
                      horizontal: 12,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        _SettingsRow(
          label: 'Olvidar PC',
          builder: () => TextButton.icon(
            onPressed: widget.onForget,
            icon: const Icon(Icons.delete_outline),
            label: const Text('Olvidar PC'),
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
        ),
      ]),
    ];

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('Ajustes', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 12),
        TextField(
          key: const ValueKey('settings-filter'),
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
            border: const OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 16),
        ...rows,
      ],
    );
  }
}

class _SettingsRow {
  const _SettingsRow({required this.label, required this.builder});

  final String label;
  final Widget Function() builder;
}

class _ThemeEditorSheet extends StatefulWidget {
  const _ThemeEditorSheet({required this.settings, required this.onChanged});

  final AppSettings settings;
  final ValueChanged<AppSettings> onChanged;

  @override
  State<_ThemeEditorSheet> createState() => _ThemeEditorSheetState();
}

class _ThemeEditorSheetState extends State<_ThemeEditorSheet> {
  late AppSettings _settings;

  @override
  void initState() {
    super.initState();
    _settings = widget.settings;
  }

  @override
  void didUpdateWidget(covariant _ThemeEditorSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.settings != widget.settings) _settings = widget.settings;
  }

  PaletteCategory get _category {
    switch (_settings.theme.preset) {
      case 'neon':
        return PaletteCategory.neon;
      case 'pastel':
        return PaletteCategory.pastel;
      case 'minimal':
      case 'simple':
        return PaletteCategory.minimal;
      default:
        return PaletteCategory.custom;
    }
  }

  String _presetName(PaletteCategory category) => switch (category) {
    PaletteCategory.neon => 'neon',
    PaletteCategory.pastel => 'pastel',
    PaletteCategory.minimal => 'minimal',
    PaletteCategory.custom => 'custom',
  };

  void _updateTheme(ThemeSettings theme) {
    final updated = _settings.copyWith(theme: theme);
    setState(() => _settings = updated);
    widget.onChanged(updated);
  }

  void _selectPalette(ThemePalette palette) {
    _updateTheme(
      _settings.theme.copyWith(
        preset: _presetName(palette.category),
        colors: palette.colors.map(_colorHex).toList(),
      ),
    );
  }

  String _colorHex(Color color) =>
      '#${color.toARGB32().toRadixString(16).substring(2).toUpperCase()}';

  Color _parseColor(String value) =>
      Color(int.parse(value.substring(1), radix: 16) | 0xFF000000);

  String _colorLabel(int index) => switch (index) {
    0 => 'Botones',
    1 => 'Letras, contornos y sidebar',
    _ => 'Relleno y fondo',
  };

  String _colorShortLabel(int index) => switch (index) {
    0 => 'Botones',
    1 => 'Letras + bordes',
    _ => 'Relleno + fondo',
  };

  Future<void> _openColorPicker(int index) async {
    final currentColors = List<String>.of(_settings.theme.colors);
    final initialColor = _parseColor(
      currentColors[index < currentColors.length ? index : 0],
    );
    final color = await showDialog<Color>(
      context: context,
      builder: (context) => _ColorSpectrumDialog(
        initialColor: initialColor,
        title: _colorLabel(index),
        category: _category,
      ),
    );
    if (color == null) return;
    final colors = List<String>.of(currentColors);
    while (colors.length <= index) {
      colors.add(currentColors.first);
    }
    colors[index] = _colorHex(color);
    _updateTheme(_settings.theme.copyWith(colors: colors));
  }

  @override
  Widget build(BuildContext context) {
    final categories = PaletteCategory.values;
    final visiblePalettes = ThemePresets.palettes
        .where((palette) => palette.category == _category)
        .toList();
    final colors = _settings.theme.colors.map(_parseColor).toList();
    final buttonColor = colors.first;
    final textAndBorderColor = colors[1];
    final surfaceColor = colors.length > 2 ? colors[2] : colors[1];
    final hasEditedColors = visiblePalettes.every(
      (palette) =>
          palette.colors.map(_colorHex).join(',') !=
          _settings.theme.colors.join(','),
    );
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Estilos y Colores',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          const Text('La vista previa se actualiza al instante.'),
          const SizedBox(height: 16),
          Container(
            key: const ValueKey('theme-mini-preview'),
            width: double.infinity,
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: surfaceColor,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: textAndBorderColor, width: 1.5),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      backgroundColor: buttonColor,
                      foregroundColor: ThemePresets.contrastTextColor(
                        buttonColor,
                      ),
                      child: const Icon(Icons.computer),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Pocket PC',
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(color: textAndBorderColor),
                          ),
                          Text(
                            'Tu panel, a tu manera',
                            style: TextStyle(color: textAndBorderColor),
                          ),
                        ],
                      ),
                    ),
                    Icon(Icons.auto_awesome, color: textAndBorderColor),
                  ],
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    for (var index = 0; index < 3; index++)
                      SizedBox(
                        width: 84,
                        child: InkWell(
                          key: ValueKey('theme-color-spot-$index'),
                          borderRadius: BorderRadius.circular(16),
                          onTap: () => _openColorPicker(index),
                          child: Tooltip(
                            message: '${_colorLabel(index)} · HEX',
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 40,
                                  height: 40,
                                  decoration: BoxDecoration(
                                    color: index < colors.length
                                        ? colors[index]
                                        : colors.first,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurface,
                                      width: 2,
                                    ),
                                  ),
                                  child: Icon(
                                    Icons.edit,
                                    size: 16,
                                    color: ThemePresets.contrastTextColor(
                                      index < colors.length
                                          ? colors[index]
                                          : colors.first,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 5),
                                Text(
                                  _colorShortLabel(index),
                                  textAlign: TextAlign.center,
                                  maxLines: 2,
                                  style: Theme.of(context).textTheme.labelSmall,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    FilledButton(
                      key: const ValueKey('theme-preview-button'),
                      onPressed: () {},
                      style: FilledButton.styleFrom(
                        backgroundColor: buttonColor,
                        foregroundColor: ThemePresets.contrastTextColor(
                          buttonColor,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: const Text('Conectar'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: [
              for (final category in categories)
                ChoiceChip(
                  label: Text(switch (category) {
                    PaletteCategory.neon => 'Neón',
                    PaletteCategory.pastel => 'Pastel',
                    PaletteCategory.minimal => 'Minimal/Simple',
                    PaletteCategory.custom => 'Personalizado',
                  }),
                  selected: _category == category,
                  onSelected: (selected) {
                    if (!selected) return;
                    if (category == PaletteCategory.custom) {
                      _updateTheme(_settings.theme.copyWith(preset: 'custom'));
                    } else {
                      final palette = ThemePresets.palettes.firstWhere(
                        (item) => item.category == category,
                      );
                      _selectPalette(palette);
                    }
                  },
                ),
            ],
          ),
          if (hasEditedColors && _category != PaletteCategory.custom) ...[
            const SizedBox(height: 8),
            Chip(
              key: const ValueKey('edited-palette-label'),
              avatar: Icon(
                Icons.tune,
                size: 16,
                color: Theme.of(context).colorScheme.secondary,
              ),
              label: Text(
                '${_category == PaletteCategory.neon
                    ? 'Neón'
                    : _category == PaletteCategory.pastel
                    ? 'Pastel'
                    : 'Minimal'} · colores ajustados',
              ),
            ),
          ],
          if (visiblePalettes.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (final palette in visiblePalettes)
                  ChoiceChip(
                    label: Text(palette.name),
                    selected:
                        _settings.theme.colors.join(',') ==
                        palette.colors.map(_colorHex).join(','),
                    onSelected: (_) => _selectPalette(palette),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 8),
          if (_category == PaletteCategory.custom) ...[
            SwitchListTile(
              key: const ValueKey('theme-three-colors'),
              contentPadding: EdgeInsets.zero,
              title: const Text('Usar 3 colores'),
              value: _settings.theme.colors.length == 3,
              onChanged: (enabled) {
                final colors = List<String>.of(_settings.theme.colors);
                if (enabled && colors.length == 2) {
                  colors.add('#F15BB5');
                } else if (!enabled && colors.length == 3) {
                  colors.removeLast();
                }
                _updateTheme(
                  _settings.theme.copyWith(preset: 'custom', colors: colors),
                );
              },
            ),
          ],
        ],
      ),
    );
  }
}

class _BackgroundEditorSheet extends StatefulWidget {
  const _BackgroundEditorSheet({
    required this.settings,
    required this.onChanged,
    required this.onUpload,
    required this.onDelete,
  });

  final AppSettings settings;
  final ValueChanged<AppSettings> onChanged;
  final Future<AppSettings?> Function(PlatformFile file) onUpload;
  final Future<AppSettings?> Function() onDelete;

  @override
  State<_BackgroundEditorSheet> createState() => _BackgroundEditorSheetState();
}

class _BackgroundEditorSheetState extends State<_BackgroundEditorSheet> {
  late AppSettings _settings;
  bool _picking = false;
  bool _deleting = false;

  @override
  void initState() {
    super.initState();
    _settings = widget.settings;
  }

  @override
  void didUpdateWidget(covariant _BackgroundEditorSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.settings != widget.settings) _settings = widget.settings;
  }

  void _updateBackground(BackgroundSettings background) {
    final updated = _settings.copyWith(background: background);
    setState(() => _settings = updated);
    widget.onChanged(updated);
  }

  Future<void> _pickBackground() async {
    setState(() => _picking = true);
    try {
      final file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['png', 'jpg', 'jpeg', 'webp', 'gif', 'mp4', 'webm'],
      );
      if (file != null) {
        final settings = await widget.onUpload(file);
        if (mounted && settings != null) setState(() => _settings = settings);
      }
    } on PlatformException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('No se pudo elegir el archivo: ${error.message}'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<void> _deleteBackground() async {
    setState(() => _deleting = true);
    try {
      final settings = await widget.onDelete();
      if (mounted && settings != null) setState(() => _settings = settings);
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final background = _settings.background;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Fondo Multimedia',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          Text(background.filename ?? 'Sin fondo configurado'),
          const SizedBox(height: 12),
          FilledButton.icon(
            key: const ValueKey('background-upload'),
            onPressed: _picking ? null : _pickBackground,
            icon: Icon(_picking ? Icons.sync : Icons.upload_file),
            label: Text(_picking ? 'Abriendo archivos...' : 'Elegir archivo'),
          ),
          if (background.type != 'none')
            TextButton.icon(
              key: const ValueKey('background-delete'),
              onPressed: _deleting ? null : _deleteBackground,
              icon: const Icon(Icons.delete_outline),
              label: Text(_deleting ? 'Eliminando...' : 'Eliminar fondo'),
            ),
          const SizedBox(height: 12),
          Text('Opacidad · ${background.opacity.toStringAsFixed(1)}'),
          Slider(
            key: const ValueKey('background-opacity'),
            value: background.opacity.clamp(0, 0.9),
            min: 0,
            max: 0.9,
            divisions: 9,
            label: background.opacity.toStringAsFixed(1),
            onChanged: (value) =>
                _updateBackground(background.copyWith(opacity: value)),
          ),
          Text('Desenfoque · ${background.blur.toStringAsFixed(0)}'),
          Slider(
            key: const ValueKey('background-blur'),
            value: background.blur.clamp(0, 20),
            min: 0,
            max: 20,
            divisions: 20,
            label: background.blur.toStringAsFixed(0),
            onChanged: (value) =>
                _updateBackground(background.copyWith(blur: value)),
          ),
          const Text(
            'Formatos: PNG, JPG, WebP, GIF, MP4 y WebM. Los límites de tamaño '
            'se validan en el PC.',
          ),
        ],
      ),
    );
  }
}

class _ColorSpectrumDialog extends StatefulWidget {
  const _ColorSpectrumDialog({
    required this.initialColor,
    required this.title,
    required this.category,
  });

  final Color initialColor;
  final String title;
  final PaletteCategory category;

  @override
  State<_ColorSpectrumDialog> createState() => _ColorSpectrumDialogState();
}

class _ColorSpectrumDialogState extends State<_ColorSpectrumDialog> {
  late final TextEditingController _hexController;
  late Color _selectedColor;

  @override
  void initState() {
    super.initState();
    _selectedColor = widget.initialColor;
    _hexController = TextEditingController(text: _colorHex(_selectedColor));
  }

  @override
  void dispose() {
    _hexController.dispose();
    super.dispose();
  }

  String _colorHex(Color color) =>
      '#${color.toARGB32().toRadixString(16).substring(2).toUpperCase()}';

  String get _paletteLabel => switch (widget.category) {
    PaletteCategory.neon => 'Paleta Neón',
    PaletteCategory.pastel => 'Paleta Pastel',
    PaletteCategory.minimal => 'Paleta Minimal',
    PaletteCategory.custom => 'Colores sugeridos',
  };

  void _updateFromPicker(Color color) {
    setState(() => _selectedColor = color);
    final hex = _colorHex(color);
    _hexController.value = TextEditingValue(
      text: hex,
      selection: TextSelection.collapsed(offset: hex.length),
    );
  }

  void _selectSwatch(Color color) {
    setState(() => _selectedColor = color);
    final hex = _colorHex(color);
    _hexController.value = TextEditingValue(
      text: hex,
      selection: TextSelection.collapsed(offset: hex.length),
    );
  }

  @override
  Widget build(BuildContext context) {
    final swatches = ThemePresets.pickerColors(widget.category);
    return AlertDialog(
      key: const ValueKey('color-picker-dialog'),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      title: Text('Elige el color para ${widget.title.toLowerCase()}'),
      content: SizedBox(
        width: 340,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  _paletteLabel,
                  style: Theme.of(context).textTheme.labelLarge,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                children: [
                  for (var index = 0; index < swatches.length; index++)
                    InkWell(
                      key: ValueKey('color-palette-swatch-$index'),
                      borderRadius: BorderRadius.circular(20),
                      onTap: () => _selectSwatch(swatches[index]),
                      child: Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          color: swatches[index],
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: _selectedColor == swatches[index]
                                ? Theme.of(context).colorScheme.onSurface
                                : Theme.of(context).colorScheme.outline,
                            width: _selectedColor == swatches[index] ? 3 : 1,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              ColorPicker(
                pickerColor: _selectedColor,
                pickerHsvColor: HSVColor.fromColor(_selectedColor),
                onColorChanged: _updateFromPicker,
                enableAlpha: false,
                displayThumbColor: true,
                labelTypes: const [],
                hexInputBar: false,
                paletteType: PaletteType.hsvWithHue,
                colorPickerWidth: 300,
                pickerAreaHeightPercent: 0.65,
                pickerAreaBorderRadius: BorderRadius.circular(14),
                portraitOnly: true,
              ),
              const SizedBox(height: 8),
              TextField(
                key: const ValueKey('color-hex-input'),
                controller: _hexController,
                maxLength: 7,
                textCapitalization: TextCapitalization.characters,
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9a-fA-F#]')),
                  LengthLimitingTextInputFormatter(7),
                ],
                decoration: InputDecoration(
                  labelText: 'HEX',
                  hintText: '#RRGGBB',
                  prefixIcon: const Icon(Icons.tag),
                  counterText: '',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                onChanged: (input) {
                  if (!RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(input)) return;
                  setState(
                    () => _selectedColor = Color(
                      int.parse(input.substring(1), radix: 16) | 0xFF000000,
                    ),
                  );
                },
              ),
              const SizedBox(height: 10),
              Container(
                height: 34,
                decoration: BoxDecoration(
                  color: _selectedColor,
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          key: const ValueKey('color-picker-apply'),
          onPressed: () => Navigator.pop(context, _selectedColor),
          child: const Text('Aplicar'),
        ),
      ],
    );
  }
}
