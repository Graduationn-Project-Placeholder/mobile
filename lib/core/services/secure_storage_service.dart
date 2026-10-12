import 'dart:async';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Secure storage service for sensitive data using platform-native secure storage
class SecureStorageService {
  static const _storage = FlutterSecureStorage();

  /// Secure storage keys
  static const _jwtTokenKey = 'jwt_token';
  static const _refreshTokenKey = 'refresh_token';
  static const _userIdKey = 'user_id';
  static const _encryptionKeyKey = 'encryption_key';

  /// Save JWT token securely
  static Future<void> saveJwtToken(String token) async {
    await _storage.write(key: _jwtTokenKey, value: token);
  }

  /// Retrieve JWT token from secure storage
  static Future<String?> getJwtToken() async {
    return await _storage.read(key: _jwtTokenKey);
  }

  /// Delete JWT token from secure storage
  static Future<void> deleteJwtToken() async {
    await _storage.delete(key: _jwtTokenKey);
  }

  /// Save refresh token securely
  static Future<void> saveRefreshToken(String token) async {
    await _storage.write(key: _refreshTokenKey, value: token);
  }

  /// Retrieve refresh token from secure storage
  static Future<String?> getRefreshToken() async {
    return await _storage.read(key: _refreshTokenKey);
  }

  /// Delete refresh token from secure storage
  static Future<void> deleteRefreshToken() async {
    await _storage.delete(key: _refreshTokenKey);
  }

  /// Save user ID securely
  static Future<void> saveUserId(String userId) async {
    await _storage.write(key: _userIdKey, value: userId);
  }

  /// Retrieve user ID from secure storage
  static Future<String?> getUserId() async {
    return await _storage.read(key: _userIdKey);
  }

  /// Delete user ID from secure storage
  static Future<void> deleteUserId() async {
    await _storage.delete(key: _userIdKey);
  }

  /// Save encryption key securely
  static Future<void> saveEncryptionKey(String key) async {
    await _storage.write(key: _encryptionKeyKey, value: key);
  }

  /// Retrieve encryption key from secure storage
  static Future<String?> getEncryptionKey() async {
    return await _storage.read(key: _encryptionKeyKey);
  }

  /// Delete encryption key from secure storage
  static Future<void> deleteEncryptionKey() async {
    await _storage.delete(key: _encryptionKeyKey);
  }

  /// Clear all secure storage data (for logout/security breach)
  static Future<void> clearAll() async {
    await _storage.deleteAll();
  }

  /// Check if user has valid authentication data
  static Future<bool> isAuthenticated() async {
    final token = await getJwtToken();
    return token != null && token.isNotEmpty;
  }
}