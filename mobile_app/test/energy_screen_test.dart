import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pocket_pc_mobile/screens/energy_screen.dart';

void main() {
  testWidgets('hides cancellation until an action is scheduled', (
    tester,
  ) async {
    final actions = <String>[];
    final powerActions = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: EnergyScreen(
            onAction: (action) async => actions.add(action),
            onPowerAction: (action) async {
              powerActions.add(action);
              return true;
            },
            authorizeCriticalAction: () async => true,
          ),
        ),
      ),
    );

    expect(find.byType(GridView), findsOneWidget);
    expect(find.text('Bloquear pantalla'), findsOneWidget);
    expect(find.text('Suspender'), findsOneWidget);
    expect(find.text('Reiniciar en 30 s'), findsOneWidget);
    expect(find.text('Apagar en 30 s'), findsOneWidget);
    expect(find.byKey(const ValueKey('scheduled-power-banner')), findsNothing);
    expect(find.text('Cancelar apagado/reinicio'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('energy-Bloquear pantalla')));
    await tester.pump();
    expect(actions, ['lock']);
    expect(powerActions, isEmpty);
  });

  testWidgets('shows a live countdown only after scheduling succeeds', (
    tester,
  ) async {
    var authorized = false;
    var scheduleSucceeds = true;
    final powerActions = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: EnergyScreen(
            onAction: (_) async {},
            onPowerAction: (action) async {
              powerActions.add(action);
              return scheduleSucceeds;
            },
            authorizeCriticalAction: () async => authorized,
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const ValueKey('energy-Reiniciar en 30 s')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Reiniciar'));
    await tester.pumpAndSettle();
    expect(powerActions, isEmpty);
    expect(find.byKey(const ValueKey('scheduled-power-banner')), findsNothing);

    authorized = true;
    scheduleSucceeds = false;
    await tester.tap(find.byKey(const ValueKey('energy-Reiniciar en 30 s')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Reiniciar'));
    await tester.pumpAndSettle();
    expect(powerActions, ['restart']);
    expect(find.byKey(const ValueKey('scheduled-power-banner')), findsNothing);

    scheduleSucceeds = true;
    await tester.tap(find.byKey(const ValueKey('energy-Apagar en 30 s')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Apagar'));
    await tester.pumpAndSettle();

    expect(powerActions, ['restart', 'shutdown']);
    expect(find.text('Apagando en 30 s'), findsOneWidget);

    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Apagando en 29 s'), findsOneWidget);

    await tester.ensureVisible(
      find.byKey(const ValueKey('scheduled-power-cancel')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('scheduled-power-cancel')));
    await tester.pumpAndSettle();
    expect(powerActions, ['restart', 'shutdown', 'cancel']);
    expect(find.byKey(const ValueKey('scheduled-power-banner')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('energy-Reiniciar en 30 s')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Reiniciar'));
    await tester.pumpAndSettle();
    for (var second = 0; second < 30; second++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(find.byKey(const ValueKey('scheduled-power-banner')), findsNothing);
  });
}
