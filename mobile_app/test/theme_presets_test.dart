import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_pc_mobile/core/theme/theme_presets.dart';
import 'package:pocket_pc_mobile/models/app_settings.dart';

void main() {
  test('builds a pure black background in OLED mode', () {
    final settings = const AppSettings().copyWith(
      theme: const ThemeSettings().copyWith(oledMode: true),
    );

    final theme = ThemePresets.buildTheme(settings);

    expect(theme.scaffoldBackgroundColor, const Color(0xFF000000));
    expect(theme.cardTheme.color, const Color(0xFFF15BB5));
  });

  test('makes pastel tones visible on the canvas and cards', () {
    const settings = AppSettings(
      theme: ThemeSettings(
        preset: 'pastel',
        colors: ['#FFB5A7', '#FCD5CE', '#B5EAD7'],
      ),
    );

    final theme = ThemePresets.buildTheme(settings);

    expect(theme.scaffoldBackgroundColor, const Color(0xFFB5EAD7));
    expect(theme.cardTheme.color, const Color(0xFFB5EAD7));
  });

  test('assigns each custom palette color to its fixed UI role', () {
    const settings = AppSettings(
      theme: ThemeSettings(
        preset: 'custom',
        colors: ['#FF0055', '#00F5D4', '#9B5DE5'],
      ),
    );

    final theme = ThemePresets.buildTheme(settings);
    final selectedIcon = theme.navigationBarTheme.iconTheme!.resolve({
      WidgetState.selected,
    });

    expect(theme.scaffoldBackgroundColor, const Color(0xFF9B5DE5));
    expect(theme.cardTheme.color, const Color(0xFF9B5DE5));
    expect(theme.cardTheme.shape, isA<RoundedRectangleBorder>());
    final cardShape = theme.cardTheme.shape! as RoundedRectangleBorder;
    expect(
      cardShape.side.color,
      const Color(0xFF00F5D4).withValues(alpha: 0.72),
    );
    expect(
      theme.navigationBarTheme.indicatorColor,
      const Color(0xFF00F5D4).withValues(alpha: 0.20),
    );
    expect(selectedIcon?.color, const Color(0xFF00F5D4));
    expect(
      theme.navigationRailTheme.selectedIconTheme?.color,
      const Color(0xFF00F5D4),
    );
    final titleStyle = theme.textTheme.titleLarge!;
    expect(titleStyle.color, const Color(0xFF00F5D4));
    expect(theme.colorScheme.primary, const Color(0xFFFF0055));
    expect(theme.colorScheme.secondary, const Color(0xFF00F5D4));
    expect(
      theme.switchTheme.trackColor!.resolve({WidgetState.selected}),
      const Color(0xFFFF0055).withValues(alpha: 0.78),
    );
    final focusedBorder =
        theme.inputDecorationTheme.focusedBorder! as OutlineInputBorder;
    expect(focusedBorder.borderSide.color, const Color(0xFF00F5D4));
    final enabledBorder =
        theme.inputDecorationTheme.enabledBorder! as OutlineInputBorder;
    expect(
      enabledBorder.borderSide.color,
      const Color(0xFF00F5D4).withValues(alpha: 0.72),
    );
    expect(
      theme.filledButtonTheme.style!.backgroundColor!.resolve({}),
      const Color(0xFFFF0055),
    );
    expect(
      theme.elevatedButtonTheme.style!.backgroundColor!.resolve({}),
      const Color(0xFFFF0055),
    );
  });

  test('uses the media image instead of the color-3 scaffold fill', () {
    const settings = AppSettings(
      theme: ThemeSettings(
        preset: 'custom',
        colors: ['#FF0055', '#00F5D4', '#9B5DE5'],
      ),
      background: BackgroundSettings(
        type: 'image',
        filename: 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa.png',
      ),
    );

    expect(
      ThemePresets.buildTheme(settings).scaffoldBackgroundColor,
      Colors.transparent,
    );
    expect(
      ThemePresets.buildTheme(
        settings.copyWith(theme: settings.theme.copyWith(oledMode: true)),
      ).scaffoldBackgroundColor,
      const Color(0xFF000000),
    );
  });

  test('chooses readable foreground colors for light and dark accents', () {
    expect(
      ThemePresets.contrastTextColor(const Color(0xFFFFB5A7)),
      Colors.black,
    );
    expect(
      ThemePresets.contrastTextColor(const Color(0xFF102030)),
      Colors.white,
    );

    final pastelTheme = ThemePresets.buildTheme(
      const AppSettings(
        theme: ThemeSettings(preset: 'pastel', colors: ['#FFB5A7', '#FCD5CE']),
      ),
    );
    expect(pastelTheme.colorScheme.onPrimary, Colors.black);
  });

  test('provides distinct neon, pastel, and minimal preset palettes', () {
    expect(
      ThemePresets.palettes
          .where((palette) => palette.category == PaletteCategory.neon)
          .length,
      3,
    );
    expect(
      ThemePresets.palettes
          .where((palette) => palette.category == PaletteCategory.pastel)
          .length,
      2,
    );
    expect(
      ThemePresets.palettes
          .where((palette) => palette.category == PaletteCategory.minimal)
          .length,
      2,
    );
    expect(
      ThemePresets.palettes.every((palette) => palette.colors.length == 3),
      isTrue,
    );
    expect(ThemePresets.neonPickerColors, contains(const Color(0xFFB6FF00)));
    expect(
      ThemePresets.neonPickerColors,
      isNot(ThemePresets.pastelPickerColors),
    );
  });
}
