import 'dart:io';

/// Security configuration constants and settings
class SecurityConfig {
  // API Security
  static const int apiTimeoutSeconds = 30;
  static const int maxRetryAttempts = 3;
  static const Duration retryDelay = Duration(seconds: 2);

  // Rate Limiting
  static const int maxRequestsPerMinute = 60;
  static const int maxRequestsPerHour = 1000;

  // Certificate Pinning (for production)
  static const bool enableCertificatePinning = true;
  static const List<String> trustedCertificateSha256Fingerprints = [
    // Add production certificate fingerprints here
    // Example: 'AB:CD:EF:12:34:56:78:90:...',
  ];

  // Token Settings
  static const int accessTokenExpiryMinutes = 60;
  static const int refreshTokenExpiryDays = 7;
  static const int tokenRefreshThresholdMinutes = 5;

  // Encryption Settings
  static const int encryptionKeyLength = 32; // AES-256
  static const String encryptionAlgorithm = 'AES';
  static const String encryptionMode = 'GCM';

  // Secure Storage Keys
  static const String _jwtTokenKey = 'smartgov_jwt_token';
  static const String _refreshTokenKey = 'smartgov_refresh_token';
  static const String _deviceIdKey = 'smartgov_device_id';
  static const String _biometricEnabledKey = 'smartgov_biometric_enabled';

  static String get jwtTokenKey => _jwtTokenKey;
  static String get refreshTokenKey => _refreshTokenKey;
  static String get deviceIdKey => _deviceIdKey;
  static String get biometricEnabledKey => _biometricEnabledKey;

  // Platform-specific settings
  static bool get isMobilePlatform =>
      Platform.isAndroid || Platform.isIOS;

  static bool get isDesktopPlatform =>
      Platform.isWindows || Platform.isMacOS || Platform.isLinux;

  // Biometric Authentication
  static const String biometricAuthTitle = 'Biometric Authentication';
  static const String biometricAuthSubtitle = 'Use fingerprint or face ID to unlock';
  static const String biometricAuthCancel = 'Cancel';

  // Security Headers
  static Map<String, String> get securityHeaders => {
        'X-Content-Type-Options': 'nosniff',
        'X-Frame-Options': 'DENY',
        'X-XSS-Protection': '1; mode=block',
        'Strict-Transport-Security': 'max-age=31536000; includeSubDomains',
      };
}