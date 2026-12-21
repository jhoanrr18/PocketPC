import 'package:flutter_test/flutter_test.dart';
import 'package:local_auth/local_auth.dart';
import 'package:pocket_pc_mobile/core/services/biometric_auth_service.dart';

class _FakeAuthenticator implements DeviceAuthenticator {
  _FakeAuthenticator({required this.supported, this.result = true, this.error});

  final bool supported;
  final bool result;
  final LocalAuthException? error;
  bool authenticateCalled = false;

  @override
  Future<bool> isDeviceSupported() async => supported;

  @override
  Future<bool> authenticate() async {
    authenticateCalled = true;
    if (error != null) throw error!;
    return result;
  }
}

void main() {
  test(
    'allows confirmation when device authentication is unavailable',
    () async {
      final authenticator = _FakeAuthenticator(supported: false);

      final allowed = await BiometricAuthService(authenticator: authenticator)
          .authorizeCriticalAction();

      expect(allowed, isTrue);
      expect(authenticator.authenticateCalled, isFalse);
    },
  );

  test('uses the device authenticator when available', () async {
    final authenticator = _FakeAuthenticator(supported: true, result: false);

    final allowed = await BiometricAuthService(authenticator: authenticator)
        .authorizeCriticalAction();

    expect(allowed, isFalse);
    expect(authenticator.authenticateCalled, isTrue);
  });

  test('allows confirmation when no credentials are enrolled', () async {
    final authenticator = _FakeAuthenticator(
      supported: true,
      error: const LocalAuthException(
        code: LocalAuthExceptionCode.noBiometricsEnrolled,
      ),
    );

    expect(
      await BiometricAuthService(authenticator: authenticator)
          .authorizeCriticalAction(),
      isTrue,
    );
  });
}
