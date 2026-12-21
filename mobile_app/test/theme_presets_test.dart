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

  test('provides neon, pastel, and minimal preset palettes', () {
    expect(
      ThemePresets.palettes
          .where((palette) => palette.category == PaletteCategory.neon)
          .length,
      2,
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
      ThemePresets.palettes.every(
        (palette) => palette.colors.length >= 2 && palette.colors.length <= 3,
      ),
      isTrue,
    );
  });
}
