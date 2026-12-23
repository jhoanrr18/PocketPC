import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_pc_mobile/main.dart';
import 'package:pocket_pc_mobile/screens/settings_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('uses bottom navigation on a phone and rail on a tablet', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    await tester.pumpWidget(const PocketPcApp());

    expect(find.text('Pocket PC'), findsOneWidget);
    expect(find.byType(SettingsScreen, skipOffstage: false), findsNothing);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(NavigationRail), findsNothing);

    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('settings-filter')),
      'Conexión y PC',
    );
    await tester.pump();
    expect(find.text('Dirección del PC'), findsOneWidget);
    expect(find.text('Token de seguridad'), findsOneWidget);

    tester.view.physicalSize = const Size(900, 844);
    await tester.pumpAndSettle();
    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  testWidgets('validates an empty address in connection settings', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    await tester.pumpWidget(const PocketPcApp());
    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('settings-filter')),
      'Conectar',
    );
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Conectar'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(
      find.text(
        'Ingresa una dirección IPv4 y puerto válidos, por ejemplo 192.168.1.15:8000.',
      ),
      findsOneWidget,
    );
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}
