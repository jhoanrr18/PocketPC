import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_pc_mobile/core/services/storage_service.dart';
import 'package:pocket_pc_mobile/models/pc_connection.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _token = 'pocket-pc-test-token-with-at-least-32-characters';

class _MemoryTokenStore implements SecureTokenStore {
  String? token;

  @override
  Future<String?> readToken() async => token;

  @override
  Future<void> writeToken(String token) async {
    this.token = token;
  }

  @override
  Future<void> deleteToken() async {
    token = null;
  }
}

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
        '{"ip":"192.168.1.999","port":8000,"token":"$_token"}',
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
    final tokenStore = _MemoryTokenStore();
    final storage = StorageService(secureTokenStore: tokenStore);
    const connection = PcConnection(
      ip: '192.168.1.15',
      port: 8000,
      token: _token,
    );

    await storage.saveConnection(connection);
    final preferences = await SharedPreferences.getInstance();
    expect(preferences.getString('pc_token'), isNull);
    expect(tokenStore.token, connection.token);

    final saved = await storage.loadConnection();
    expect(saved?.ip, connection.ip);
    expect(saved?.port, connection.port);
    expect(saved?.token, connection.token);

    await storage.clearConnection();
    expect(await storage.loadConnection(), isNull);
    expect(tokenStore.token, isNull);
  });

  test('rejects an incomplete saved connection', () async {
    SharedPreferences.setMockInitialValues({'pc_ip': '192.168.1.15'});

    expect(
      StorageService(secureTokenStore: _MemoryTokenStore()).loadConnection(),
      throwsFormatException,
    );
  });

  test('migrates a legacy token out of shared preferences', () async {
    SharedPreferences.setMockInitialValues({
      'pc_ip': '192.168.1.15',
      'pc_port': 8000,
      'pc_token': _token,
    });
    final tokenStore = _MemoryTokenStore();

    final saved = await StorageService(secureTokenStore: tokenStore)
        .loadConnection();

    final preferences = await SharedPreferences.getInstance();
    expect(saved?.token, _token);
    expect(tokenStore.token, _token);
    expect(preferences.getString('pc_token'), isNull);
  });
}
