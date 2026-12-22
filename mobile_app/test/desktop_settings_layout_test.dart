import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_pc_mobile/core/services/api_service.dart';
import 'package:pocket_pc_mobile/models/app_settings.dart';
import 'package:pocket_pc_mobile/screens/settings/desktop_settings_layout.dart';
import 'package:pocket_pc_mobile/screens/settings/panels/device_access_panel.dart';
import 'package:pocket_pc_mobile/screens/settings/panels/widgets_data_panel.dart';
import 'package:pocket_pc_mobile/screens/settings_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('selects the desktop settings layout at the 900px breakpoint', (
    tester,
  ) async {
    final addressController = TextEditingController();
    final tokenController = TextEditingController();
    tester.view.physicalSize = const Size(899, 800);
    tester.view.devicePixelRatio = 1;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: _settingsScreen(addressController, tokenController),
        ),
      ),
    );
    expect(find.byType(DesktopSettingsLayout), findsNothing);
    expect(find.byKey(const ValueKey('settings-filter')), findsOneWidget);

    tester.view.physicalSize = const Size(900, 800);
    await tester.pumpAndSettle();
    expect(find.byType(DesktopSettingsLayout), findsOneWidget);
    expect(
      find.byKey(const ValueKey('desktop-settings-sidebar')),
      findsOneWidget,
    );

    await tester.pumpWidget(const SizedBox.shrink());
    addressController.dispose();
    tokenController.dispose();
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  testWidgets('filters desktop navigation and changes the active panel', (
    tester,
  ) async {
    final addressController = TextEditingController();
    final tokenController = TextEditingController();
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: _settingsScreen(addressController, tokenController),
        ),
      ),
    );
    expect(find.byType(DesktopSettingsLayout), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('settings-sidebar-widgets')));
    await tester.pump();
    expect(find.byType(WidgetsDataPanel), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('desktop-settings-filter')),
      'dispositivo',
    );
    await tester.pump();
    expect(find.text('DISPOSITIVO'), findsOneWidget);
    expect(find.text('CONEXIONES'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('settings-sidebar-device')));
    await tester.pump();
    expect(find.byType(DeviceAccessPanel), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    addressController.dispose();
    tokenController.dispose();
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  testWidgets('uses color two for the active sidebar and shows status labels', (
    tester,
  ) async {
    final addressController = TextEditingController();
    final tokenController = TextEditingController();
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: _settingsScreen(addressController, tokenController),
        ),
      ),
    );

    final tileFinder = find.byKey(const ValueKey('settings-sidebar-styles'));
    final tileContext = tester.element(tileFinder);
    final activeMaterialFinder = find
        .ancestor(of: tileFinder, matching: find.byType(Material))
        .first;
    final activeMaterial = tester.widget<Material>(activeMaterialFinder);
    final secondary = Theme.of(tileContext).colorScheme.secondary;
    expect(activeMaterial.color, secondary.withValues(alpha: 0.16));
    expect(find.text('Activado'), findsWidgets);
    expect(find.text('Desactivado'), findsWidgets);

    await tester.pumpWidget(const SizedBox.shrink());
    addressController.dispose();
    tokenController.dispose();
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  testWidgets('reorders visible pages in the desktop design panel', (
    tester,
  ) async {
    final addressController = TextEditingController();
    final tokenController = TextEditingController();
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: _settingsScreen(addressController, tokenController),
        ),
      ),
    );

    await tester.tap(find.byKey(const ValueKey('settings-sidebar-pages')));
    await tester.pump();
    expect(
      tester
          .getTopLeft(find.byKey(const ValueKey('desktop-page-dashboard')))
          .dy,
      lessThan(
        tester
            .getTopLeft(find.byKey(const ValueKey('desktop-page-launcher')))
            .dy,
      ),
    );
    await tester.tap(find.byKey(const ValueKey('desktop-page-down-dashboard')));
    await tester.pump();
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('desktop-page-launcher'))).dy,
      lessThan(
        tester
            .getTopLeft(find.byKey(const ValueKey('desktop-page-dashboard')))
            .dy,
      ),
    );

    await tester.pumpWidget(const SizedBox.shrink());
    addressController.dispose();
    tokenController.dispose();
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}

Widget _settingsScreen(
  TextEditingController addressController,
  TextEditingController tokenController,
) {
  return SettingsScreen(
    settings: const AppSettings(),
    onSettingsChanged: (_) {},
    onPersistSettings: (_) async => true,
    uploadBackground: (_) async => null,
    deleteBackground: () async => null,
    addressController: addressController,
    tokenController: tokenController,
    status: 'Desconectado',
    connecting: false,
    onConnect: () async {},
    onScanQr: () async {},
    onForget: () async {},
    loadNetwork: () async => const SystemNetworkInfo(
      localIpv4: '192.168.1.15',
      localIpv4Addresses: ['192.168.1.15'],
      port: 8000,
      tailscaleActive: false,
      tailscaleIpv4: null,
    ),
    loadPairingQr: () async => Uint8List(0),
    measurePing: () async => 5,
    openScripts: () async {},
  );
}
