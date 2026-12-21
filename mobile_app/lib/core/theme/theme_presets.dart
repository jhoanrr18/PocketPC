import 'package:material_ui/material_ui.dart';

import '../../models/app_settings.dart';

enum PaletteCategory { neon, pastel, minimal, custom }

class ThemePalette {
  const ThemePalette({
    required this.name,
    required this.category,
    required this.colors,
  });

  final String name;
  final PaletteCategory category;
  final List<Color> colors;
}

abstract final class ThemePresets {
  static const palettes = [
    ThemePalette(
      name: 'Cyber Mint',
      category: PaletteCategory.neon,
      colors: [Color(0xFF00F5D4), Color(0xFF9B5DE5), Color(0xFFF15BB5)],
    ),
    ThemePalette(
      name: 'Synthwave',
      category: PaletteCategory.neon,
      colors: [Color(0xFFFF2A6D), Color(0xFF05D9E8), Color(0xFF7700FF)],
    ),
    ThemePalette(
      name: 'Aurora',
      category: PaletteCategory.pastel,
      colors: [Color(0xFFFFB5A7), Color(0xFFFCD5CE), Color(0xFFB5EAD7)],
    ),
    ThemePalette(
      name: 'Lavanda',
      category: PaletteCategory.pastel,
      colors: [Color(0xFFCDB4DB), Color(0xFFFFC8DD), Color(0xFFA2D2FF)],
    ),
    ThemePalette(
      name: 'Pizarra',
      category: PaletteCategory.minimal,
      colors: [Color(0xFF3B82F6), Color(0xFF64748B)],
    ),
    ThemePalette(
      name: 'Esmeralda',
      category: PaletteCategory.minimal,
      colors: [Color(0xFF10B981), Color(0xFF0F172A)],
    ),
  ];

  static Color contrastTextColor(Color background) {
    return ThemeData.estimateBrightnessForColor(background) == Brightness.light
        ? Colors.black
        : Colors.white;
  }

  static ThemeData buildTheme(AppSettings settings) {
    final colors = settings.theme.colors.map(_parseColor).toList();
    final primary = colors.first;
    final secondary = colors[1];
    final tertiary = colors.length > 2 ? colors[2] : secondary;
    final background = settings.theme.oledMode
        ? const Color(0xFF000000)
        : const Color(0xFF0F172A);
    final scheme =
        ColorScheme.fromSeed(
          seedColor: primary,
          brightness: Brightness.dark,
        ).copyWith(
          primary: primary,
          onPrimary: contrastTextColor(primary),
          secondary: secondary,
          onSecondary: contrastTextColor(secondary),
          tertiary: tertiary,
          onTertiary: contrastTextColor(tertiary),
          surface: background,
          onSurface: settings.accessibility.highContrast
              ? Colors.white
              : const Color(0xFFE2E8F0),
          outline: settings.accessibility.highContrast
              ? Colors.white
              : const Color(0xFF64748B),
        );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: background,
      cardTheme: CardThemeData(color: const Color(0xCC1E293B)),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStatePropertyAll(primary),
          foregroundColor: WidgetStatePropertyAll(contrastTextColor(primary)),
        ),
      ),
    );
  }

  static Color _parseColor(String value) {
    return Color(int.parse(value.substring(1), radix: 16) | 0xFF000000);
  }
}
