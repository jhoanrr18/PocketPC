import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_pc_mobile/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('shows connection form and validates an empty address', (
    tester,
  ) async {
    await tester.pumpWidget(const PocketPcApp());

    expect(find.text('Pocket PC'), findsOneWidget);
    expect(find.text('Dirección del PC'), findsOneWidget);
    expect(find.text('Token de seguridad'), findsOneWidget);

    await tester.tap(find.text('Conectar'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(
      find.text('Ingresa una dirección válida, por ejemplo 192.168.1.15:8000.'),
      findsOneWidget,
    );
  });
}
