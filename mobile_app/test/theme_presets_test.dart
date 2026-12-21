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
    expect(theme.cardTheme.color, isNot(const Color(0xFF000000)));
  });

  test(
    'tints the non-OLED surfaces and navigation with the selected palette',
    () {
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
      final expectedBackground = Color.alphaBlend(
        const Color(0xFF00F5D4).withValues(alpha: 0.055),
        Color.alphaBlend(
          const Color(0xFFFF0055).withValues(alpha: 0.065),
          const Color(0xFF0F172A),
        ),
      );
      final expectedCard = Color.alphaBlend(
        const Color(0xFF00F5D4).withValues(alpha: 0.13),
        const Color(0xFF1E293B),
      );

      expect(theme.scaffoldBackgroundColor, expectedBackground);
      expect(theme.cardTheme.color, expectedCard);
      expect(theme.cardTheme.shape, isA<RoundedRectangleBorder>());
      final cardShape = theme.cardTheme.shape! as RoundedRectangleBorder;
      expect(
        cardShape.side.color,
        const Color(0xFF9B5DE5).withValues(alpha: 0.32),
      );
      expect(theme.navigationBarTheme.indicatorColor, isNotNull);
      expect(selectedIcon?.color, const Color(0xFFFF0055));
      expect(
        theme.inputDecorationTheme.focusedBorder,
        isA<OutlineInputBorder>(),
      );
    },
  );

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
