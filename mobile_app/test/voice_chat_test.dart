import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pocket_pc_mobile/core/services/api_service.dart';
import 'package:pocket_pc_mobile/screens/voice_chat.dart';

class FakeAgent extends ApiService {
  FakeAgent() : super(baseUri: Uri.parse('http://localhost'), token: 'test');
  final actions = <String>[];
  @override
  Future<Map<String, dynamic>> module(
    String path, [
    Map<String, dynamic>? body,
  ]) async {
    expect(path, '/mobile/command');
    expect(body?['transcript'], 'reinicia');
    return {
      'requires_confirmation': true,
      'action': 'restart',
      'message': 'Reiniciar el PC',
    };
  }

  @override
  Future<void> sendPower(String action, {int? seconds}) async {
    actions.add(action);
  }
}

void main() {
  test('PCM16 mono WAV header matches Cactus', () {
    final bytes = voiceWav(Uint8List(32000));
    final header = ByteData.sublistView(bytes);
    expect(header.getUint16(22, Endian.little), 1);
    expect(header.getUint32(24, Endian.little), 16000);
    expect(header.getUint16(34, Endian.little), 16);
    expect(header.getUint32(40, Endian.little), 32000);
  });
  testWidgets('critical actions wait for confirmation', (tester) async {
    final api = FakeAgent();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: VoiceChat(api: () => api, active: true)),
      ),
    );
    for (final label in ['Cancelar', 'Confirmar']) {
      await tester.enterText(find.byType(TextField), 'reinicia');
      await tester.tap(find.byIcon(Icons.send));
      await tester.pumpAndSettle();
      expect(find.text('Requiere confirmación'), findsOneWidget);
      expect(api.actions, isEmpty);
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }
    expect(api.actions, ['restart']);
  });
}
