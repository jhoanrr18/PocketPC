import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_pc_mobile/core/services/storage_service.dart';
import 'package:pocket_pc_mobile/models/app_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('uses safe defaults and round-trips the backend settings shape', () {
    const settings = AppSettings();
    final decoded = AppSettings.fromJson(settings.toJson());

    expect(decoded.theme.preset, 'neon');
    expect(decoded.theme.colors, ['#00F5D4', '#70DAFF', '#081322']);
    expect(decoded.background.type, 'none');
    expect(decoded.background.filename, isNull);
    expect(decoded.accessibility.textScale, 1);
    expect(decoded.pages, [
      'dashboard',
      'launcher',
      'media',
      'energy',
      'settings',
    ]);
    expect(decoded.widgets.showPing, isTrue);
    expect(decoded.toJson(), settings.toJson());
  });

  test('copyWith updates nested settings without replacing other values', () {
    const settings = AppSettings();

    final updated = settings.copyWith(
      theme: settings.theme.copyWith(
        preset: 'pastel',
        colors: ['#FFB5A7', '#FCD5CE'],
      ),
      accessibility: settings.accessibility.copyWith(reduceMotion: true),
    );

    expect(updated.theme.preset, 'pastel');
    expect(updated.theme.colors, ['#FFB5A7', '#FCD5CE']);
    expect(updated.accessibility.reduceMotion, isTrue);
    expect(updated.background, settings.background);
    expect(updated.pages, settings.pages);
  });

  test('caches and restores the last settings locally', () async {
    final storage = StorageService();
    const settings = AppSettings(
      theme: ThemeSettings(preset: 'pastel', colors: ['#FFB5A7', '#FCD5CE']),
      accessibility: AccessibilitySettings(textScale: 1.25),
    );

    await storage.saveAppSettings(settings);

    expect((await storage.loadAppSettings())?.toJson(), settings.toJson());
  });

  test('rejects invalid colors, page names, and media paths', () {
    final invalidColor = AppSettings().toJson()
      ..['theme']['colors'] = ['red', '#112233'];
    final invalidPage = AppSettings().toJson()
      ..['pages'] = ['dashboard', '../settings'];
    final invalidMediaPath = AppSettings().toJson()
      ..['background'] = {
        'type': 'image',
        'filename': '../secret.png',
        'opacity': 0.45,
        'blur': 6,
      };

    expect(() => AppSettings.fromJson(invalidColor), throwsFormatException);
    expect(() => AppSettings.fromJson(invalidPage), throwsFormatException);
    expect(() => AppSettings.fromJson(invalidMediaPath), throwsFormatException);
  });
}
