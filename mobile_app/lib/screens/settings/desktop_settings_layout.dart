import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../core/services/api_service.dart';
import '../../models/app_settings.dart';
import 'panels/connections_panel.dart';
import 'panels/design_pages_panel.dart';
import 'panels/design_styles_panel.dart';
import 'panels/device_access_panel.dart';
import 'panels/integrations_panel.dart';
import 'panels/system_admin_panel.dart';
import 'panels/widgets_data_panel.dart';
import 'settings_section_id.dart';
import 'settings_sidebar.dart';

class DesktopSettingsLayout extends StatefulWidget {
  const DesktopSettingsLayout({
    required this.settings,
    required this.onSettingsChanged,
    required this.onEditStyles,
    required this.onEditBackground,
    required this.status,
    required this.connecting,
    required this.addressController,
    required this.tokenController,
    required this.onConnect,
    required this.onScanQr,
    required this.loadNetwork,
    required this.loadPairingQr,
    required this.measurePing,
    required this.openScripts,
    required this.onForget,
    this.connectionError,
    super.key,
  });

  final AppSettings settings;
  final ValueChanged<AppSettings> onSettingsChanged;
  final VoidCallback onEditStyles;
  final VoidCallback onEditBackground;
  final String status;
  final bool connecting;
  final String? connectionError;
  final TextEditingController addressController;
  final TextEditingController tokenController;
  final Future<void> Function() onConnect;
  final Future<void> Function() onScanQr;
  final Future<SystemNetworkInfo> Function() loadNetwork;
  final Future<Uint8List> Function() loadPairingQr;
  final Future<int> Function() measurePing;
  final Future<void> Function() openScripts;
  final Future<void> Function() onForget;

  @override
  State<DesktopSettingsLayout> createState() => _DesktopSettingsLayoutState();
}

class _DesktopSettingsLayoutState extends State<DesktopSettingsLayout> {
  SettingsSectionId _selected = SettingsSectionId.styles;

  Map<SettingsSectionId, String> get _statuses {
    final dashboardWidgets = widget.settings.widgets;
    final enabledWidgets = [
      dashboardWidgets.showCpu,
      dashboardWidgets.showRam,
      dashboardWidgets.showThreads,
      dashboardWidgets.showDisk,
      dashboardWidgets.showPing,
    ].where((enabled) => enabled).length;
    final accessibility = widget.settings.accessibility;
    final deviceOptionsEnabled =
        widget.settings.theme.oledMode ||
        accessibility.highContrast ||
        accessibility.reduceMotion ||
        accessibility.haptics ||
        accessibility.textScale != 1.0;
    final connected = widget.status == 'Conectado';
    return {
      SettingsSectionId.pages: widget.settings.pages.length > 1
          ? 'Activado'
          : 'Desactivado',
      SettingsSectionId.styles: 'Activado',
      SettingsSectionId.widgets: enabledWidgets > 0
          ? 'Activado'
          : 'Desactivado',
      SettingsSectionId.connections: connected ? 'Activado' : 'Desactivado',
      SettingsSectionId.integrations: 'Pendiente',
      SettingsSectionId.device: deviceOptionsEnabled
          ? 'Activado'
          : 'Desactivado',
      SettingsSectionId.system: connected ? 'Activado' : 'Desactivado',
    };
  }

  Widget _selectedPanel() {
    switch (_selected) {
      case SettingsSectionId.pages:
        return DesignPagesPanel(
          settings: widget.settings,
          onChanged: widget.onSettingsChanged,
        );
      case SettingsSectionId.styles:
        return DesignStylesPanel(
          settings: widget.settings,
          onEditStyles: widget.onEditStyles,
          onEditBackground: widget.onEditBackground,
        );
      case SettingsSectionId.widgets:
        return WidgetsDataPanel(
          settings: widget.settings,
          onChanged: widget.onSettingsChanged,
          measurePing: widget.measurePing,
        );
      case SettingsSectionId.connections:
        return ConnectionsPanel(
          status: widget.status,
          connecting: widget.connecting,
          errorMessage: widget.connectionError,
          addressController: widget.addressController,
          tokenController: widget.tokenController,
          onConnect: widget.onConnect,
          onScanQr: widget.onScanQr,
          loadNetwork: widget.loadNetwork,
          loadPairingQr: widget.loadPairingQr,
        );
      case SettingsSectionId.integrations:
        return const IntegrationsPanel();
      case SettingsSectionId.device:
        return DeviceAccessPanel(
          settings: widget.settings,
          onChanged: widget.onSettingsChanged,
        );
      case SettingsSectionId.system:
        return SystemAdminPanel(
          status: widget.status,
          address: widget.addressController.text.trim().isEmpty
              ? 'Dirección sin configurar'
              : widget.addressController.text.trim(),
          openScripts: widget.openScripts,
          onForget: widget.onForget,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.tertiary;
    return Row(
      key: const ValueKey('desktop-settings-layout'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: 270,
          child: SettingsSidebar(
            selected: _selected,
            statuses: _statuses,
            onSelected: (section) => setState(() => _selected = section),
          ),
        ),
        VerticalDivider(width: 1, color: accent.withValues(alpha: 0.45)),
        Expanded(
          child: SingleChildScrollView(
            key: const ValueKey('desktop-settings-panel-scroll'),
            padding: const EdgeInsets.fromLTRB(32, 28, 32, 36),
            child: Align(
              alignment: Alignment.topLeft,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1040),
                child: _selectedPanel(),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
