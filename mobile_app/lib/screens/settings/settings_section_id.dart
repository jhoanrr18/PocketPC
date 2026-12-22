import 'package:material_ui/material_ui.dart';

enum SettingsSectionId {
  pages,
  styles,
  widgets,
  connections,
  integrations,
  device,
  system,
}

extension SettingsSectionMetadata on SettingsSectionId {
  String get title => switch (this) {
    SettingsSectionId.pages => 'Páginas visibles',
    SettingsSectionId.styles => 'Estilos y fondo',
    SettingsSectionId.widgets => 'Widgets y datos',
    SettingsSectionId.connections => 'Conexión al agente',
    SettingsSectionId.integrations => 'Integraciones',
    SettingsSectionId.device => 'Accesibilidad',
    SettingsSectionId.system => 'Administración del sistema',
  };

  String get group => switch (this) {
    SettingsSectionId.pages || SettingsSectionId.styles => 'DISEÑO',
    SettingsSectionId.widgets => 'WIDGETS Y DATOS',
    SettingsSectionId.connections => 'CONEXIONES',
    SettingsSectionId.integrations => 'INTEGRACIONES',
    SettingsSectionId.device => 'DISPOSITIVO',
    SettingsSectionId.system => 'SISTEMA',
  };

  IconData get icon => switch (this) {
    SettingsSectionId.pages => Icons.dashboard_customize_outlined,
    SettingsSectionId.styles => Icons.palette_outlined,
    SettingsSectionId.widgets => Icons.monitor_heart_outlined,
    SettingsSectionId.connections => Icons.lan_outlined,
    SettingsSectionId.integrations => Icons.extension_outlined,
    SettingsSectionId.device => Icons.accessibility_new_outlined,
    SettingsSectionId.system => Icons.settings_suggest_outlined,
  };
}

const settingsSections = SettingsSectionId.values;
