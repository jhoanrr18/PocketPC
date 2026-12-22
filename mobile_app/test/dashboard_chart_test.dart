import 'dart:async';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pocket_pc_mobile/screens/dashboard_screen.dart';
import 'package:pocket_pc_mobile/models/app_settings.dart';

Map<String, dynamic> _stats(double cpu, double ram) => {
  'cpu': cpu,
  'ram': {'porcentaje': ram, 'usada_gb': 4.0, 'total_gb': 8.0},
  'hilos_activos': 20,
  'disco': {'porcentaje': 50.0, 'usado_gb': 100.0, 'total_gb': 200.0},
};

void main() {
  testWidgets('renders the live chart after receiving samples', (
    tester,
  ) async {
    final controller = StreamController<Map<String, dynamic>>();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DashboardScreen(stream: controller.stream, status: 'Conectado'),
        ),
      ),
    );

    controller.add(_stats(15, 40));
    await tester.pump();
    controller.add(_stats(28, 42));
    await tester.pump();

    expect(find.text('Gráfica en vivo'), findsOneWidget);
    expect(find.byType(LineChart), findsNothing);

    await tester.tap(find.byTooltip('Líneas en tiempo real'));
    await tester.pumpAndSettle();
    expect(find.byType(LineChart), findsOneWidget);

    await controller.close();
  });

  testWidgets('hides disabled dashboard metric cards', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DashboardScreen(
            stream: null,
            status: 'Desconectado',
            widgets: const DashboardWidgets(
              showCpu: false,
              showRam: false,
              showThreads: false,
              showDisk: false,
              showPing: false,
            ),
          ),
        ),
      ),
    );

    expect(find.byType(LineChart), findsNothing);
    expect(find.text('CPU'), findsNothing);
    expect(find.text('RAM'), findsNothing);
  });

  testWidgets('renders measured round-trip ping in the dashboard', (
    tester,
  ) async {
    final controller = StreamController<Map<String, dynamic>>();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DashboardScreen(stream: controller.stream, status: 'Conectado'),
        ),
      ),
    );

    controller.add({..._stats(12, 35), 'ping_ms': 24});
    await tester.pump();

    expect(find.text('24 ms'), findsOneWidget);
    await controller.close();
  });

  testWidgets('shows a useful state when ping is not yet available', (
    tester,
  ) async {
    final controller = StreamController<Map<String, dynamic>>();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DashboardScreen(stream: controller.stream, status: 'Conectado'),
        ),
      ),
    );

    controller.add({..._stats(12, 35), 'ping_error': 'Error de red'});
    await tester.pump();

    expect(find.text('Sin conexión'), findsOneWidget);
    await controller.close();
  });
}
