import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_pc_mobile/core/services/storage_service.dart';
import 'package:pocket_pc_mobile/models/pc_connection.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _token = 'pocket-pc-test-token-with-at-least-32-characters';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('parses valid QR connection data', () {
    final connection = PcConnection.fromQrPayload(
      '{"ip":"192.168.1.15","port":8000,"token":"$_token"}',
    );

    expect(connection.ip, '192.168.1.15');
    expect(connection.port, 8000);
    expect(connection.token, _token);
    expect(connection.address, '192.168.1.15:8000');
  });

  test('rejects invalid QR data', () {
    expect(
      () => PcConnection.fromQrPayload(
        '{"ip":"localhost","port":8000,"token":"$_token"}',
      ),
      throwsFormatException,
    );
    expect(
      () => PcConnection.fromQrPayload(
        '{"ip":"192.168.1.15","port":70000,"token":"$_token"}',
      ),
      throwsFormatException,
    );
  });

  test('saves, reloads, and clears a connection', () async {
    final storage = StorageService();
    const connection = PcConnection(
      ip: '192.168.1.15',
      port: 8000,
      token: _token,
    );

    await storage.saveConnection(connection);
    final saved = await storage.loadConnection();
    expect(saved?.ip, connection.ip);
    expect(saved?.port, connection.port);
    expect(saved?.token, connection.token);

    await storage.clearConnection();
    expect(await storage.loadConnection(), isNull);
  });

  test('rejects an incomplete saved connection', () async {
    SharedPreferences.setMockInitialValues({'pc_ip': '192.168.1.15'});

    expect(StorageService().loadConnection(), throwsFormatException);
  });
}
