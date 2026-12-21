import 'package:local_auth/local_auth.dart';
import 'package:flutter/foundation.dart';

abstract interface class DeviceAuthenticator {
  Future<bool> isDeviceSupported();
  Future<bool> authenticate();
}

class BiometricAuthException implements Exception {
  const BiometricAuthException(this.message);

  final String message;
}

class BiometricAuthService {
  BiometricAuthService({DeviceAuthenticator? authenticator})
    : _authenticator = authenticator ?? _LocalDeviceAuthenticator();

  final DeviceAuthenticator _authenticator;

  Future<bool> authorizeCriticalAction() async {
    if (kIsWeb) return true;
    try {
      if (!await _authenticator.isDeviceSupported()) return true;
      return await _authenticator.authenticate();
    } on LocalAuthException catch (error) {
      switch (error.code) {
        case LocalAuthExceptionCode.noBiometricHardware:
        case LocalAuthExceptionCode.noBiometricsEnrolled:
        case LocalAuthExceptionCode.noCredentialsSet:
          return true;
        case LocalAuthExceptionCode.userCanceled:
        case LocalAuthExceptionCode.systemCanceled:
          return false;
        default:
          throw BiometricAuthException(
            error.description ?? 'No se pudo completar la autenticación local.',
          );
      }
    }
  }
}

class _LocalDeviceAuthenticator implements DeviceAuthenticator {
  final _localAuth = LocalAuthentication();

  @override
  Future<bool> isDeviceSupported() => _localAuth.isDeviceSupported();

  @override
  Future<bool> authenticate() {
    return _localAuth.authenticate(
      localizedReason: 'Confirma tu identidad para la acción de energía.',
      sensitiveTransaction: true,
    );
  }
}
