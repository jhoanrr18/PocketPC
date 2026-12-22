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
    final buttonColor = colors[0];
    final outlineAndAccentColor = colors[1];
    final surfaceColor = colors.length > 2 ? colors[2] : outlineAndAccentColor;
    final hasMultimediaBackground =
        settings.background.filename != null &&
        settings.background.type != 'none';
    final background = settings.theme.oledMode
        ? const Color(0xFF000000)
        : hasMultimediaBackground
        ? Colors.transparent
        : surfaceColor;
    final contentColor = settings.theme.oledMode || hasMultimediaBackground
        ? const Color(0xFFF1F5F9)
        : contrastTextColor(surfaceColor);
    final baseTextTheme = ThemeData.dark().textTheme.apply(
      bodyColor: contentColor,
      displayColor: contentColor,
    );
    final scheme =
        ColorScheme.fromSeed(
          seedColor: buttonColor,
          brightness: Brightness.dark,
        ).copyWith(
          primary: buttonColor,
          onPrimary: contrastTextColor(buttonColor),
          secondary: outlineAndAccentColor,
          onSecondary: contrastTextColor(outlineAndAccentColor),
          tertiary: outlineAndAccentColor,
          onTertiary: contrastTextColor(outlineAndAccentColor),
          primaryContainer: buttonColor.withValues(alpha: 0.22),
          onPrimaryContainer: const Color(0xFFF1F5F9),
          secondaryContainer: surfaceColor,
          onSecondaryContainer: contrastTextColor(surfaceColor),
          tertiaryContainer: surfaceColor,
          onTertiaryContainer: contrastTextColor(surfaceColor),
          surface: background,
          surfaceContainerLowest: background,
          surfaceContainerLow: surfaceColor,
          surfaceContainer: surfaceColor,
          surfaceContainerHigh: surfaceColor,
          surfaceContainerHighest: surfaceColor,
          onSurface: settings.accessibility.highContrast
              ? (ThemeData.estimateBrightnessForColor(contentColor) ==
                        Brightness.light
                    ? Colors.black
                    : Colors.white)
              : contentColor,
          onSurfaceVariant: settings.accessibility.highContrast
              ? (ThemeData.estimateBrightnessForColor(contentColor) ==
                        Brightness.light
                    ? Colors.black
                    : Colors.white)
              : contentColor.withValues(alpha: 0.78),
          outline: outlineAndAccentColor.withValues(alpha: 0.72),
        );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: background,
      cardTheme: CardThemeData(
        color: surfaceColor,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(
            color: outlineAndAccentColor.withValues(alpha: 0.72),
            width: 1,
          ),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: surfaceColor,
        selectedColor: outlineAndAccentColor.withValues(alpha: 0.20),
        labelStyle: const TextStyle(color: Color(0xFFF1F5F9)),
        secondaryLabelStyle: const TextStyle(color: Color(0xFFF1F5F9)),
        side: BorderSide(color: outlineAndAccentColor.withValues(alpha: 0.72)),
        shape: const StadiumBorder(),
      ),
      listTileTheme: ListTileThemeData(
        textColor: scheme.onSurface,
        iconColor: outlineAndAccentColor,
        subtitleTextStyle: TextStyle(color: scheme.onSurfaceVariant),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surfaceColor,
        indicatorColor: outlineAndAccentColor.withValues(alpha: 0.20),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: selected ? outlineAndAccentColor : scheme.onSurfaceVariant,
          );
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            color: selected ? outlineAndAccentColor : scheme.onSurfaceVariant,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
          );
        }),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: surfaceColor,
        indicatorColor: outlineAndAccentColor.withValues(alpha: 0.20),
        selectedIconTheme: IconThemeData(color: outlineAndAccentColor),
        unselectedIconTheme: IconThemeData(color: scheme.onSurfaceVariant),
        selectedLabelTextStyle: TextStyle(
          color: outlineAndAccentColor,
          fontWeight: FontWeight.w700,
        ),
        unselectedLabelTextStyle: TextStyle(color: scheme.onSurfaceVariant),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return contrastTextColor(buttonColor);
          }
          return null;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return buttonColor.withValues(alpha: 0.78);
          }
          return null;
        }),
      ),
      inputDecorationTheme: InputDecorationTheme(
        labelStyle: TextStyle(color: scheme.onSurfaceVariant),
        floatingLabelStyle: TextStyle(color: outlineAndAccentColor),
        hintStyle: TextStyle(color: scheme.onSurfaceVariant),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 18,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(
            color: outlineAndAccentColor.withValues(alpha: 0.72),
          ),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(
            color: outlineAndAccentColor.withValues(alpha: 0.72),
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: outlineAndAccentColor, width: 1.5),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: buttonColor,
          foregroundColor: contrastTextColor(buttonColor),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: outlineAndAccentColor,
          side: BorderSide(
            color: outlineAndAccentColor.withValues(alpha: 0.72),
          ),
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
      iconTheme: IconThemeData(color: outlineAndAccentColor),
      filledButtonTheme: FilledButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStatePropertyAll(buttonColor),
          foregroundColor: WidgetStatePropertyAll(
            contrastTextColor(buttonColor),
          ),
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
        style: TextButton.styleFrom(foregroundColor: outlineAndAccentColor),
      ),
      dividerColor: outlineAndAccentColor.withValues(alpha: 0.72),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: outlineAndAccentColor,
        selectionColor: buttonColor.withValues(alpha: 0.30),
        selectionHandleColor: outlineAndAccentColor,
      ),
      textTheme: baseTextTheme.copyWith(
        headlineLarge: baseTextTheme.headlineLarge?.copyWith(
          color: outlineAndAccentColor,
        ),
        headlineMedium: baseTextTheme.headlineMedium?.copyWith(
          color: outlineAndAccentColor,
        ),
        headlineSmall: baseTextTheme.headlineSmall?.copyWith(
          color: outlineAndAccentColor,
        ),
        titleLarge: baseTextTheme.titleLarge?.copyWith(
          color: outlineAndAccentColor,
        ),
        titleMedium: baseTextTheme.titleMedium?.copyWith(
          color: outlineAndAccentColor,
        ),
        titleSmall: baseTextTheme.titleSmall?.copyWith(
          color: outlineAndAccentColor,
        ),
      ),
    );
  }

  static Color _parseColor(String value) {
    return Color(int.parse(value.substring(1), radix: 16) | 0xFF000000);
  }
}
