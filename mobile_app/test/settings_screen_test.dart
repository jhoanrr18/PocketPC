import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_colorpicker/flutter_colorpicker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pocket_pc_mobile/models/app_settings.dart';
import 'package:pocket_pc_mobile/screens/settings_screen.dart';

void main() {
  testWidgets('filters setting rows by category and label', (tester) async {
    await tester.pumpWidget(_settingsHarness());

    await tester.enterText(
      find.byKey(const ValueKey('settings-filter')),
      'Accesibilidad',
    );
    await tester.pump();

    expect(find.text('Reducir movimiento'), findsOneWidget);
    expect(find.text('CPU'), findsNothing);
  });

  testWidgets('updates OLED locally and persists after the debounce', (
    tester,
  ) async {
    AppSettings? changedSettings;
    AppSettings? persistedSettings;
    await tester.pumpWidget(
      _settingsHarness(
        onChanged: (settings) => changedSettings = settings,
        onPersist: (settings) async => persistedSettings = settings,
      ),
    );

    await tester.tap(find.byKey(const ValueKey('setting-oled-switch')));
    await tester.pump();

    expect(changedSettings?.theme.oledMode, isTrue);
    expect(persistedSettings, isNull);

    await tester.pump(const Duration(milliseconds: 400));
    expect(persistedSettings?.theme.oledMode, isTrue);
  });

  testWidgets('applies a selected theme palette immediately', (tester) async {
    AppSettings? changedSettings;
    await tester.pumpWidget(
      _settingsHarness(onChanged: (settings) => changedSettings = settings),
    );

    await tester.tap(find.byKey(const ValueKey('setting-theme')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pastel'));
    await tester.pump();
    await tester.tap(find.widgetWithText(ChoiceChip, 'Aurora'));
    await tester.pump();

    expect(changedSettings?.theme.preset, 'pastel');
    expect(changedSettings?.theme.colors, ['#FFB5A7', '#FCD5CE', '#B5EAD7']);
  });

  testWidgets('opens the spectrum and applies a typed HEX color', (
    tester,
  ) async {
    AppSettings? changedSettings;
    await tester.pumpWidget(
      _settingsHarness(onChanged: (settings) => changedSettings = settings),
    );

    await tester.tap(find.byKey(const ValueKey('setting-theme')));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Botones · HEX'), findsOneWidget);
    expect(find.byTooltip('Fondo y contenedores · HEX'), findsOneWidget);
    expect(find.byTooltip('Bordes y sidebar · HEX'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('theme-color-spot-0')));
    await tester.pumpAndSettle();

    expect(find.byType(ColorPicker), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('color-hex-input')),
      '#FF0055',
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('color-picker-apply')));
    await tester.pumpAndSettle();

    expect(changedSettings?.theme.colors.first, '#FF0055');
    expect(changedSettings?.theme.preset, 'neon');
    expect(find.byKey(const ValueKey('edited-palette-label')), findsOneWidget);
    expect(
      tester
          .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Neón'))
          .selected,
      isTrue,
    );
    expect(
      tester
          .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Personalizado'))
          .selected,
      isFalse,
    );
  });

  testWidgets('keeps pastel selected when its colors are edited', (
    tester,
  ) async {
    AppSettings? changedSettings;
    await tester.pumpWidget(
      _settingsHarness(onChanged: (settings) => changedSettings = settings),
    );

    await tester.tap(find.byKey(const ValueKey('setting-theme')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pastel'));
    await tester.pump();
    await tester.tap(find.widgetWithText(ChoiceChip, 'Aurora'));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('theme-color-spot-1')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('color-hex-input')),
      '#E8B4FF',
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('color-picker-apply')));
    await tester.pumpAndSettle();

    expect(changedSettings?.theme.preset, 'pastel');
    expect(changedSettings?.theme.colors[1], '#E8B4FF');
    expect(
      tester
          .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Pastel'))
          .selected,
      isTrue,
    );
    expect(find.byKey(const ValueKey('edited-palette-label')), findsOneWidget);
  });

  testWidgets('shows neon swatches and applies a neon color in place', (
    tester,
  ) async {
    AppSettings? changedSettings;
    await tester.pumpWidget(
      _settingsHarness(onChanged: (settings) => changedSettings = settings),
    );

    await tester.tap(find.byKey(const ValueKey('setting-theme')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('theme-color-spot-0')));
    await tester.pumpAndSettle();

    expect(find.text('Paleta Neón'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('color-palette-swatch-2')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('color-picker-apply')));
    await tester.pumpAndSettle();

    expect(changedSettings?.theme.colors.first, '#B6FF00');
    expect(changedSettings?.theme.preset, 'neon');
  });

  testWidgets('updates accessibility toggles immediately', (tester) async {
    AppSettings? changedSettings;
    await tester.pumpWidget(
      _settingsHarness(onChanged: (settings) => changedSettings = settings),
    );

    await tester.enterText(
      find.byKey(const ValueKey('settings-filter')),
      'Accesibilidad',
    );
    await tester.pump();
    await tester.tap(
      find.byKey(const ValueKey('setting-reduce-motion-switch')),
    );
    await tester.pump();
    expect(changedSettings?.accessibility.reduceMotion, isTrue);

    await tester.tap(
      find.byKey(const ValueKey('setting-high-contrast-switch')),
    );
    await tester.pump();
    expect(changedSettings?.accessibility.highContrast, isTrue);
  });

  testWidgets('does not allow hiding the last non-settings page', (
    tester,
  ) async {
    AppSettings? changedSettings;
    await tester.pumpWidget(
      _settingsHarness(
        settings: const AppSettings(pages: ['dashboard', 'settings']),
        onChanged: (settings) => changedSettings = settings,
      ),
    );
    await tester.enterText(
      find.byKey(const ValueKey('settings-filter')),
      'Dashboard',
    );
    await tester.pump();

    await tester.tap(
      find.byKey(const ValueKey('setting-page-dashboard-switch')),
    );
    await tester.pump();

    expect(changedSettings, isNull);
    expect(find.text('Mantén al menos otra página visible.'), findsOneWidget);
  });
}

Widget _settingsHarness({
  AppSettings settings = const AppSettings(),
  ValueChanged<AppSettings>? onChanged,
  Future<void> Function(AppSettings)? onPersist,
}) {
  return MaterialApp(
    home: Scaffold(
      body: SettingsScreen(
        settings: settings,
        onSettingsChanged: onChanged ?? (_) {},
        onPersistSettings: onPersist ?? (_) async {},
        uploadBackground: (_) async => settings,
        deleteBackground: () async => settings,
        addressController: TextEditingController(),
        tokenController: TextEditingController(),
        status: 'Desconectado',
        connecting: false,
        onConnect: () async {},
        onScanQr: () async {},
        onForget: () async {},
      ),
    ),
  );
}
