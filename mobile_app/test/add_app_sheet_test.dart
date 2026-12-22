import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_pc_mobile/models/program_info.dart';
import 'package:pocket_pc_mobile/screens/add_app_sheet.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('lists installed programs and confirms scripts before adding', (
    tester,
  ) async {
    const programs = [
      ProgramInfo(
        name: 'Browser',
        path: r'C:\Apps\browser.exe',
        type: 'app',
        ext: '.exe',
        source: 'menu_inicio',
      ),
      ProgramInfo(
        name: 'Backup Script',
        path: r'C:\PocketPC\scripts\backup.py',
        type: 'script',
        ext: '.py',
        source: 'scripts',
      ),
    ];
    final added = <ProgramInfo>[];
    AddAppSheetResult? result;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                result = await showModalBottomSheet<AddAppSheetResult>(
                  context: context,
                  isScrollControlled: true,
                  builder: (context) => DraggableScrollableSheet(
                    expand: false,
                    initialChildSize: 0.9,
                    builder: (context, scrollController) => AddAppSheet(
                      loadPrograms: () async => programs,
                      browse: (_) async => const BrowseResult(
                        path: '',
                        parent: null,
                        entries: [],
                      ),
                      addApp: (program) async {
                        added.add(program);
                      },
                      scrollController: scrollController,
                    ),
                  ),
                );
              },
              child: const Text('Open selector'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open selector'));
    await tester.pumpAndSettle();
    expect(find.text('Browser'), findsOneWidget);
    expect(find.text('Backup Script'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'browser');
    await tester.pumpAndSettle();
    expect(find.text('Browser'), findsOneWidget);
    expect(find.text('Backup Script'), findsNothing);
    await tester.enterText(find.byType(TextField), '');
    await tester.pumpAndSettle();

    await tester.tap(find.text('Backup Script'));
    await tester.pumpAndSettle();
    expect(find.text('Aprobar script'), findsOneWidget);
    await tester.tap(find.text('Aprobar y agregar'));
    await tester.pumpAndSettle();

    expect(added, hasLength(1));
    expect(added.single.path, r'C:\PocketPC\scripts\backup.py');
    expect(result, AddAppSheetResult.added);
  });
}
