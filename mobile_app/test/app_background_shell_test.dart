import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pocket_pc_mobile/core/theme/theme_presets.dart';
import 'package:pocket_pc_mobile/models/app_settings.dart';
import 'package:pocket_pc_mobile/widgets/app_background_shell.dart';

void main() {
  testWidgets('renders the selected theme behind transparent content', (
    tester,
  ) async {
    const settings = AppSettings(
      theme: ThemeSettings(
        preset: 'pastel',
        colors: ['#FFB5A7', '#FCD5CE', '#B5EAD7'],
      ),
    );
    final theme = ThemePresets.buildTheme(settings);
    Color? inheritedCardColor;

    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        home: AppBackgroundShell(
          settings: settings,
          child: Scaffold(
            backgroundColor: Colors.transparent,
            body: Builder(
              builder: (context) {
                inheritedCardColor = Theme.of(context).cardTheme.color;
                return Card(
                  key: const ValueKey('themed-card'),
                  child: const Text('Pastel surface'),
                );
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final shellColors = tester
        .widgetList<ColoredBox>(find.byType(ColoredBox))
        .map((box) => box.color);

    expect(shellColors, contains(theme.scaffoldBackgroundColor));
    expect(inheritedCardColor, theme.cardTheme.color);
    expect(find.text('Pastel surface'), findsOneWidget);
  });

  testWidgets('renders child safely while the background is unavailable', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: AppBackgroundShell(
          settings: const AppSettings(
            background: BackgroundSettings(
              type: 'image',
              filename: 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa.png',
            ),
          ),
          child: const Scaffold(body: Text('Pocket PC content')),
        ),
      ),
    );

    expect(find.text('Pocket PC content'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('OLED mode suppresses multimedia and stays pure black', (
    tester,
  ) async {
    const settings = AppSettings(
      theme: ThemeSettings(
        preset: 'custom',
        colors: ['#FF0055', '#00F5D4', '#9B5DE5'],
        oledMode: true,
      ),
      background: BackgroundSettings(
        type: 'image',
        filename: 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa.png',
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemePresets.buildTheme(settings),
        home: AppBackgroundShell(
          settings: settings,
          mediaUri: Uri.parse('http://127.0.0.1:8000/media/background.png'),
          token: 'test-token',
          child: const Scaffold(
            backgroundColor: Colors.transparent,
            body: Text('OLED screen'),
          ),
        ),
      ),
    );

    final shellColors = tester
        .widgetList<ColoredBox>(find.byType(ColoredBox))
        .map((box) => box.color);
    expect(shellColors, contains(const Color(0xFF000000)));
    expect(find.byType(Image), findsNothing);
    expect(find.text('OLED screen'), findsOneWidget);
  });

  testWidgets('handles static GIF download failures safely', (tester) async {
    var requestedFilename = '';
    Object? reportedError;
    const filename = 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb.gif';
    const settings = AppSettings(
      background: BackgroundSettings(type: 'gif', filename: filename),
      accessibility: AccessibilitySettings(reduceMotion: true),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: AppBackgroundShell(
          settings: settings,
          mediaUri: Uri.parse('http://127.0.0.1:8000/media/$filename'),
          token: 'test-token',
          loadMediaBytes: (name) async {
            requestedFilename = name;
            throw Exception('Media unavailable');
          },
          onBackgroundError: (error) => reportedError = error,
          child: const Scaffold(body: Text('Static background')),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(requestedFilename, filename);
    expect(reportedError, isA<Exception>());
    expect(find.text('Static background'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('applies the configured text scale to its content', (
    tester,
  ) async {
    const settings = AppSettings(
      accessibility: AccessibilitySettings(textScale: 1.5),
    );
    double? observedScale;

    await tester.pumpWidget(
      MaterialApp(
        home: AppBackgroundShell(
          settings: settings,
          child: Builder(
            builder: (context) {
              observedScale = MediaQuery.textScalerOf(context).scale(10);
              return const Scaffold(body: Text('Scaled text'));
            },
          ),
        ),
      ),
    );

    expect(observedScale, 15);
  });
}
