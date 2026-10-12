import 'dart:async';
import 'package:local_auth/local_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../security/security_config.dart';

/// Service for handling biometric authentication (fingerprint/face ID)
class BiometricAuthService {
  final LocalAuthentication _auth = LocalAuthentication();
  bool _isCheckingBiometrics = false;

  /// Check if biometric authentication is available on the device
  Future<bool> canCheckBiometrics() async {
    try {
      return await _auth.canCheckBiometrics;
    } catch (e) {
      return false;
    }
  }

  /// Get list of available biometric types on the device
  Future<List<BiometricType>> getAvailableBiometrics() async {
    try {
      return await _auth.getAvailableBiometrics();
    } catch (e) {
      return [];
    }
  }

  /// Authenticate user using biometrics
  Future<bool> authenticate({
    String? localizedReason,
    String? errorMessage,
    bool stickyAuth = true,
  }) async {
    try {
      final bool isAvailable = await canCheckBiometrics();
      if (!isAvailable) {
        return false;
      }

      final List<BiometricType> availableBiometrics =
          await getAvailableBiometrics();
      if (availableBiometrics.isEmpty) {
        return false;
      }

      final String reason = localizedReason ??
          SecurityConfig.biometricAuthTitle +
              ': ' +
              SecurityConfig.biometricAuthSubtitle;

      final bool authenticated = await _auth.authenticate(
        localizedReason: reason,
        options: AuthenticationOptions(
          stickyAuth: stickyAuth,
          biometricOnly: true,
        ),
      );

      return authenticated;
    } catch (e) {
      return false;
    }
  }

  /// Check if biometric authentication is enabled in app settings
  Future<bool> isBiometricEnabled() async {
    // In a real app, you would check secure storage for this setting
    // For now, we'll return true if biometrics are available
    return await canCheckBiometrics();
  }

  /// Enable or disable biometric authentication in app settings
  Future<void> setBiometricEnabled(bool enabled) async {
    // In a real app, you would store this preference in secure storage
    // await SecureStorageService.write(
    //   key: SecurityConfig.biometricEnabledKey,
    //   value: enabled.toString(),
    // );
  }

  /// Get biometric enabled status from app settings
  Future<bool> getBiometricEnabled() async {
    // In a real app, you would read this from secure storage
    // final String? enabledStr =
    //     await SecureStorageService.read(key: SecurityConfig.biometricEnabledKey);
    // return enabledStr == 'true';
    return await isBiometricEnabled();
  }
}

/// Riverpod provider for biometric authentication service
final biometricAuthServiceProvider =
    Provider<BiometricAuthService>((ref) {
  return BiometricAuthService();
});