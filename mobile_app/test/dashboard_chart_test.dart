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
  testWidgets('renders CPU and RAM chart after receiving live samples', (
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

    expect(find.byType(LineChart), findsOneWidget);
    expect(find.text('CPU y RAM · últimos 60 segundos'), findsOneWidget);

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
}
