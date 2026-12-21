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
    final cardSurface = Color.alphaBlend(
      secondary.withValues(alpha: 0.13),
      const Color(0xFF1E293B),
    );
    final background = settings.theme.oledMode
        ? const Color(0xFF000000)
        : Color.alphaBlend(
            secondary.withValues(alpha: 0.055),
            Color.alphaBlend(
              primary.withValues(alpha: 0.065),
              const Color(0xFF0F172A),
            ),
          );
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
          surfaceContainerLowest: background,
          surfaceContainerLow: Color.alphaBlend(
            primary.withValues(alpha: 0.06),
            background,
          ),
          surfaceContainer: cardSurface,
          surfaceContainerHigh: Color.alphaBlend(
            tertiary.withValues(alpha: 0.10),
            cardSurface,
          ),
          surfaceContainerHighest: cardSurface,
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
      cardTheme: CardThemeData(
        color: cardSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: tertiary.withValues(alpha: 0.32), width: 1),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: cardSurface,
        indicatorColor: primary.withValues(alpha: 0.22),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: selected
                ? primary
                : scheme.onSurface.withValues(alpha: 0.72),
          );
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            color: selected
                ? primary
                : scheme.onSurface.withValues(alpha: 0.72),
            fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
          );
        }),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: cardSurface,
        indicatorColor: primary.withValues(alpha: 0.22),
        selectedIconTheme: IconThemeData(color: primary),
        unselectedIconTheme: IconThemeData(
          color: scheme.onSurface.withValues(alpha: 0.72),
        ),
        selectedLabelTextStyle: TextStyle(
          color: primary,
          fontWeight: FontWeight.w700,
        ),
        unselectedLabelTextStyle: TextStyle(
          color: scheme.onSurface.withValues(alpha: 0.72),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return contrastTextColor(primary);
          }
          return null;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return primary.withValues(alpha: 0.78);
          }
          return null;
        }),
      ),
      inputDecorationTheme: InputDecorationTheme(
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 18,
        ),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: scheme.outline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: primary, width: 1.5),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStatePropertyAll(primary),
          foregroundColor: WidgetStatePropertyAll(contrastTextColor(primary)),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.all(Radius.circular(14)),
            ),
          ),
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          ),
        ),
      ),
    );
  }

  static Color _parseColor(String value) {
    return Color(int.parse(value.substring(1), radix: 16) | 0xFF000000);
  }
}
