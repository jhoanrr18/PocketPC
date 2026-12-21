const _defaultPages = ['dashboard', 'launcher', 'media', 'energy', 'settings'];

const _defaultColors = ['#00F5D4', '#9B5DE5', '#F15BB5'];

Map<String, dynamic> _readObject(Object? value, String field) {
  if (value == null) return const {};
  if (value is! Map) {
    throw FormatException('El campo "$field" debe ser un objeto.');
  }
  try {
    return Map<String, dynamic>.from(value);
  } on TypeError {
    throw FormatException('El campo "$field" contiene claves no válidas.');
  }
}

String _readString(
  Map<String, dynamic> json,
  String key, {
  required String fallback,
}) {
  final value = json[key];
  if (value == null) return fallback;
  if (value is! String) {
    throw FormatException('El campo "$key" debe ser texto.');
  }
  return value;
}

bool _readBool(
  Map<String, dynamic> json,
  String key, {
  required bool fallback,
}) {
  final value = json[key];
  if (value == null) return fallback;
  if (value is! bool) {
    throw FormatException('El campo "$key" debe ser verdadero o falso.');
  }
  return value;
}

double _readDouble(
  Map<String, dynamic> json,
  String key, {
  required double fallback,
  required double minimum,
  required double maximum,
}) {
  final value = json[key];
  if (value == null) return fallback;
  if (value is! num || value < minimum || value > maximum) {
    throw FormatException('El valor de "$key" está fuera de rango.');
  }
  return value.toDouble();
}

List<String> _readStringList(
  Map<String, dynamic> json,
  String key, {
  required List<String> fallback,
  int? minLength,
  int? maxLength,
  Set<String>? allowedValues,
}) {
  final value = json[key];
  if (value == null) return List.of(fallback);
  if (value is! List || value.any((item) => item is! String)) {
    throw FormatException('El campo "$key" debe ser una lista de texto.');
  }
  final result = List<String>.from(value);
  if ((minLength != null && result.length < minLength) ||
      (maxLength != null && result.length > maxLength) ||
      (allowedValues != null &&
          result.any((item) => !allowedValues.contains(item))) ||
      result.toSet().length != result.length) {
    throw FormatException('El campo "$key" contiene valores no válidos.');
  }
  return result;
}

class AppSettings {
  const AppSettings({
    this.theme = const ThemeSettings(),
    this.background = const BackgroundSettings(),
    this.accessibility = const AccessibilitySettings(),
    this.pages = _defaultPages,
    this.widgets = const DashboardWidgets(),
  });

  final ThemeSettings theme;
  final BackgroundSettings background;
  final AccessibilitySettings accessibility;
  final List<String> pages;
  final DashboardWidgets widgets;

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    return AppSettings(
      theme: ThemeSettings.fromJson(_readObject(json['theme'], 'theme')),
      background: BackgroundSettings.fromJson(
        _readObject(json['background'], 'background'),
      ),
      accessibility: AccessibilitySettings.fromJson(
        _readObject(json['accessibility'], 'accessibility'),
      ),
      pages: _readStringList(
        json,
        'pages',
        fallback: _defaultPages,
        minLength: 1,
        allowedValues: _defaultPages.toSet(),
      ),
      widgets: DashboardWidgets.fromJson(
        _readObject(json['widgets'], 'widgets'),
      ),
    );
  }

  Map<String, dynamic> toJson() => {
    'theme': theme.toJson(),
    'background': background.toJson(),
    'accessibility': accessibility.toJson(),
    'pages': List<String>.of(pages),
    'widgets': widgets.toJson(),
  };

  AppSettings copyWith({
    ThemeSettings? theme,
    BackgroundSettings? background,
    AccessibilitySettings? accessibility,
    List<String>? pages,
    DashboardWidgets? widgets,
  }) {
    return AppSettings(
      theme: theme ?? this.theme,
      background: background ?? this.background,
      accessibility: accessibility ?? this.accessibility,
      pages: pages ?? this.pages,
      widgets: widgets ?? this.widgets,
    );
  }
}

class ThemeSettings {
  const ThemeSettings({
    this.preset = 'neon',
    this.colors = _defaultColors,
    this.oledMode = false,
  });

  final String preset;
  final List<String> colors;
  final bool oledMode;

  factory ThemeSettings.fromJson(Map<String, dynamic> json) {
    final preset = _readString(json, 'preset', fallback: 'neon');
    if (!{
      'neon',
      'pastel',
      'minimal',
      'simple',
      'oled',
      'custom',
    }.contains(preset)) {
      throw const FormatException('El preset de color no es válido.');
    }
    final colors = _readStringList(
      json,
      'colors',
      fallback: _defaultColors,
      minLength: 2,
      maxLength: 3,
    );
    if (colors.any((color) => !RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(color))) {
      throw const FormatException('Hay un color hexadecimal no válido.');
    }
    return ThemeSettings(
      preset: preset,
      colors: colors,
      oledMode: _readBool(json, 'oledMode', fallback: false),
    );
  }

  Map<String, dynamic> toJson() => {
    'preset': preset,
    'colors': List<String>.of(colors),
    'oledMode': oledMode,
  };

  ThemeSettings copyWith({
    String? preset,
    List<String>? colors,
    bool? oledMode,
  }) {
    return ThemeSettings(
      preset: preset ?? this.preset,
      colors: colors ?? this.colors,
      oledMode: oledMode ?? this.oledMode,
    );
  }
}

class BackgroundSettings {
  const BackgroundSettings({
    this.type = 'none',
    this.filename,
    this.opacity = 0.45,
    this.blur = 6,
  });

  final String type;
  final String? filename;
  final double opacity;
  final double blur;

  factory BackgroundSettings.fromJson(Map<String, dynamic> json) {
    final type = _readString(json, 'type', fallback: 'none');
    if (!{'none', 'image', 'gif', 'video'}.contains(type)) {
      throw const FormatException('El tipo de fondo no es válido.');
    }
    final filenameValue = json['filename'];
    if (filenameValue != null && filenameValue is! String) {
      throw const FormatException('El nombre del fondo no es válido.');
    }
    final filename = filenameValue as String?;
    if ((type == 'none') != (filename == null)) {
      throw const FormatException(
        'El tipo y el archivo de fondo no coinciden.',
      );
    }
    if (filename != null) {
      final match = RegExp(r'^[0-9a-f]{32}\.(png|jpg|jpeg|webp|gif|mp4|webm)$')
          .firstMatch(filename);
      if (match == null) {
        throw const FormatException('El nombre del fondo no es seguro.');
      }
      final extension = match.group(1);
      final expectedType = extension == 'gif'
          ? 'gif'
          : {'mp4', 'webm'}.contains(extension)
          ? 'video'
          : 'image';
      if (type != expectedType) {
        throw const FormatException(
          'El tipo y el archivo de fondo no coinciden.',
        );
      }
    }
    return BackgroundSettings(
      type: type,
      filename: filename,
      opacity: _readDouble(
        json,
        'opacity',
        fallback: 0.45,
        minimum: 0,
        maximum: 1,
      ),
      blur: _readDouble(json, 'blur', fallback: 6, minimum: 0, maximum: 30),
    );
  }

  Map<String, dynamic> toJson() => {
    'type': type,
    'filename': filename,
    'opacity': opacity,
    'blur': blur,
  };

  BackgroundSettings copyWith({
    String? type,
    String? filename,
    bool clearFilename = false,
    double? opacity,
    double? blur,
  }) {
    return BackgroundSettings(
      type: type ?? this.type,
      filename: clearFilename ? null : filename ?? this.filename,
      opacity: opacity ?? this.opacity,
      blur: blur ?? this.blur,
    );
  }
}

class AccessibilitySettings {
  const AccessibilitySettings({
    this.textScale = 1,
    this.highContrast = false,
    this.reduceMotion = false,
    this.haptics = true,
  });

  final double textScale;
  final bool highContrast;
  final bool reduceMotion;
  final bool haptics;

  factory AccessibilitySettings.fromJson(Map<String, dynamic> json) {
    return AccessibilitySettings(
      textScale: _readDouble(
        json,
        'textScale',
        fallback: 1,
        minimum: 0.5,
        maximum: 2,
      ),
      highContrast: _readBool(json, 'highContrast', fallback: false),
      reduceMotion: _readBool(json, 'reduceMotion', fallback: false),
      haptics: _readBool(json, 'haptics', fallback: true),
    );
  }

  Map<String, dynamic> toJson() => {
    'textScale': textScale,
    'highContrast': highContrast,
    'reduceMotion': reduceMotion,
    'haptics': haptics,
  };

  AccessibilitySettings copyWith({
    double? textScale,
    bool? highContrast,
    bool? reduceMotion,
    bool? haptics,
  }) {
    return AccessibilitySettings(
      textScale: textScale ?? this.textScale,
      highContrast: highContrast ?? this.highContrast,
      reduceMotion: reduceMotion ?? this.reduceMotion,
      haptics: haptics ?? this.haptics,
    );
  }
}

class DashboardWidgets {
  const DashboardWidgets({
    this.showCpu = true,
    this.showRam = true,
    this.showThreads = true,
    this.showDisk = true,
    this.showPing = true,
  });

  final bool showCpu;
  final bool showRam;
  final bool showThreads;
  final bool showDisk;
  final bool showPing;

  factory DashboardWidgets.fromJson(Map<String, dynamic> json) {
    return DashboardWidgets(
      showCpu: _readBool(json, 'showCpu', fallback: true),
      showRam: _readBool(json, 'showRam', fallback: true),
      showThreads: _readBool(json, 'showThreads', fallback: true),
      showDisk: _readBool(json, 'showDisk', fallback: true),
      showPing: _readBool(json, 'showPing', fallback: true),
    );
  }

  Map<String, dynamic> toJson() => {
    'showCpu': showCpu,
    'showRam': showRam,
    'showThreads': showThreads,
    'showDisk': showDisk,
    'showPing': showPing,
  };

  DashboardWidgets copyWith({
    bool? showCpu,
    bool? showRam,
    bool? showThreads,
    bool? showDisk,
    bool? showPing,
  }) {
    return DashboardWidgets(
      showCpu: showCpu ?? this.showCpu,
      showRam: showRam ?? this.showRam,
      showThreads: showThreads ?? this.showThreads,
      showDisk: showDisk ?? this.showDisk,
      showPing: showPing ?? this.showPing,
    );
  }
}
