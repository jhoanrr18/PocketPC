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
      colors: [Color(0xFFFF2A6D), Color(0xFF21122E), Color(0xFF05D9E8)],
    ),
    ThemePalette(
      name: 'Plasma',
      category: PaletteCategory.neon,
      colors: [Color(0xFFB6FF00), Color(0xFF1B1231), Color(0xFFFF00C8)],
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
      colors: [Color(0xFF3B82F6), Color(0xFF172033), Color(0xFF64748B)],
    ),
    ThemePalette(
      name: 'Esmeralda',
      category: PaletteCategory.minimal,
      colors: [Color(0xFF10B981), Color(0xFF102820), Color(0xFF34D399)],
    ),
  ];

  static const neonPickerColors = [
    Color(0xFF00F5D4),
    Color(0xFF00C2FF),
    Color(0xFFB6FF00),
    Color(0xFFFF00C8),
    Color(0xFFFF2A6D),
    Color(0xFF9B5DE5),
  ];

  static const pastelPickerColors = [
    Color(0xFFFFB5A7),
    Color(0xFFFCD5CE),
    Color(0xFFB5EAD7),
    Color(0xFFCDB4DB),
    Color(0xFFFFC8DD),
    Color(0xFFA2D2FF),
  ];

  static const minimalPickerColors = [
    Color(0xFF3B82F6),
    Color(0xFF64748B),
    Color(0xFF10B981),
    Color(0xFF34D399),
    Color(0xFF334155),
    Color(0xFFE2E8F0),
  ];

  static List<Color> pickerColors(PaletteCategory category) =>
      switch (category) {
        PaletteCategory.neon => neonPickerColors,
        PaletteCategory.pastel => pastelPickerColors,
        PaletteCategory.minimal => minimalPickerColors,
        PaletteCategory.custom => [...neonPickerColors, ...pastelPickerColors],
      };

  static Color contrastTextColor(Color background) {
    return ThemeData.estimateBrightnessForColor(background) == Brightness.light
        ? Colors.black
        : Colors.white;
  }

  static Color visibleAccent(Color accent, Color fallback) {
    return ThemeData.estimateBrightnessForColor(accent) == Brightness.light
        ? accent
        : fallback;
  }

  static ThemeData buildTheme(AppSettings settings) {
    final colors = settings.theme.colors.map(_parseColor).toList();
    final primary = colors.first;
    final secondary = colors[1];
    final tertiary = colors.length > 2 ? colors[2] : secondary;
    final selectedNavigationColor = visibleAccent(
      primary,
      const Color(0xFFF1F5F9),
    );
    final cardSurface = Color.alphaBlend(
      secondary.withValues(alpha: 0.26),
      const Color(0xFF1E293B),
    );
    final background = settings.theme.oledMode
        ? const Color(0xFF000000)
        : Color.alphaBlend(
            secondary.withValues(alpha: 0.16),
            const Color(0xFF0F172A),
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
          primaryContainer: primary.withValues(alpha: 0.22),
          onPrimaryContainer: const Color(0xFFF1F5F9),
          secondaryContainer: cardSurface,
          onSecondaryContainer: const Color(0xFFF1F5F9),
          tertiaryContainer: Color.alphaBlend(
            secondary.withValues(alpha: 0.10),
            cardSurface,
          ),
          onTertiaryContainer: const Color(0xFFF1F5F9),
          surface: background,
          surfaceContainerLowest: background,
          surfaceContainerLow: Color.alphaBlend(
            secondary.withValues(alpha: 0.10),
            background,
          ),
          surfaceContainer: cardSurface,
          surfaceContainerHigh: Color.alphaBlend(
            secondary.withValues(alpha: 0.10),
            cardSurface,
          ),
          surfaceContainerHighest: cardSurface,
          onSurface: settings.accessibility.highContrast
              ? Colors.white
              : const Color(0xFFF1F5F9),
          onSurfaceVariant: settings.accessibility.highContrast
              ? Colors.white
              : const Color(0xFFCBD5E1),
          outline: settings.accessibility.highContrast
              ? Colors.white
              : tertiary.withValues(alpha: 0.62),
        );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: background,
      cardTheme: CardThemeData(
        color: cardSurface,
        surfaceTintColor: secondary,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: tertiary.withValues(alpha: 0.72), width: 1),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: cardSurface,
        selectedColor: primary.withValues(alpha: 0.24),
        labelStyle: const TextStyle(color: Color(0xFFF1F5F9)),
        secondaryLabelStyle: const TextStyle(color: Color(0xFFF1F5F9)),
        side: BorderSide(color: tertiary.withValues(alpha: 0.62)),
        shape: const StadiumBorder(),
      ),
      listTileTheme: ListTileThemeData(
        textColor: scheme.onSurface,
        iconColor: tertiary,
        subtitleTextStyle: TextStyle(color: scheme.onSurfaceVariant),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: cardSurface,
        indicatorColor: primary.withValues(alpha: 0.20),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: selected ? selectedNavigationColor : scheme.onSurfaceVariant,
          );
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            color: selected ? selectedNavigationColor : scheme.onSurfaceVariant,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
          );
        }),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: cardSurface,
        indicatorColor: primary.withValues(alpha: 0.20),
        selectedIconTheme: IconThemeData(color: selectedNavigationColor),
        unselectedIconTheme: IconThemeData(color: scheme.onSurfaceVariant),
        selectedLabelTextStyle: TextStyle(
          color: selectedNavigationColor,
          fontWeight: FontWeight.w700,
        ),
        unselectedLabelTextStyle: TextStyle(color: scheme.onSurfaceVariant),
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
        labelStyle: TextStyle(color: scheme.onSurfaceVariant),
        floatingLabelStyle: TextStyle(
          color: visibleAccent(primary, scheme.onSurface),
        ),
        hintStyle: TextStyle(color: scheme.onSurfaceVariant),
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
          borderSide: BorderSide(color: tertiary, width: 1.5),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: contrastTextColor(primary),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: selectedNavigationColor,
          side: BorderSide(color: tertiary.withValues(alpha: 0.72)),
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
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: selectedNavigationColor),
      ),
      dividerColor: tertiary.withValues(alpha: 0.72),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: tertiary,
        selectionColor: primary.withValues(alpha: 0.30),
        selectionHandleColor: tertiary,
      ),
      textTheme: ThemeData.dark().textTheme.apply(
        bodyColor: scheme.onSurface,
        displayColor: scheme.onSurface,
      ),
    );
  }

  static Color _parseColor(String value) {
    return Color(int.parse(value.substring(1), radix: 16) | 0xFF000000);
  }
}
