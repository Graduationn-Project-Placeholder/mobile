import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/services/secure_storage_service.dart';
import '../../../core/services/api_security_service.dart';

/// Authentication service with secure token handling
class AuthService {
  final ApiSecurityService _apiSecurityService;

  AuthService({ApiSecurityService? apiSecurityService})
      : _apiSecurityService = apiSecurityService ?? ApiSecurityService();

  /// Login user with email and password
  Future<bool> login({
    required String email,
    required String password,
  }) async {
    try {
      final response = await _apiSecurityService.post(
        endpoint: '/auth/login',
        body: {
          'email': email,
          'password': password,
        },
        requireAuth: false, // Don't require auth for login endpoint
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final accessToken = data['access_token'];
        final refreshToken = data['refresh_token'];

        // Store tokens securely
        await SecureStorageService.saveJwtToken(accessToken);
        await SecureStorageService.saveRefreshToken(refreshToken);

        return true;
      } else {
        return false;
      }
    } catch (e) {
      // In production, we should not fallback to mock tokens
      // For development only, you can uncomment the following lines:
      // await Future.delayed(const Duration(seconds: 1));
      // await SecureStorageService.saveJwtToken('mock_jwt_token_123');
      // await SecureStorageService.saveRefreshToken('mock_refresh_token_456');
      // return true;

      // For now, rethrow the error to handle it properly
      rethrow;
    }
  }

  /// Sign up new user
  Future<bool> signUp({
    required String name,
    required String email,
    required String password,
  }) async {
    try {
      final response = await _apiSecurityService.post(
        endpoint: '/auth/register',
        body: {
          'name': name,
          'email': email,
          'password': password,
        },
        requireAuth: false, // Don't require auth for register endpoint
      );

      return response.statusCode == 201;
    } catch (e) {
      // In production, we should not fallback to mock tokens
      // For development only, you can uncomment the following lines:
      // await Future.delayed(const Duration(seconds: 1));
      // return true;

      // For now, rethrow the error to handle it properly
      rethrow;
    }
  }

  /// Logout user and clear secure storage
  Future<void> logout() async {
    await SecureStorageService.clearAll();
  }

  /// Get current JWT token from secure storage
  Future<String?> getJwtToken() async {
    return await SecureStorageService.getJwtToken();
  }

  /// Get current refresh token from secure storage
  Future<String?> getRefreshToken() async {
    return await SecureStorageService.getRefreshToken();
  }

  /// Refresh access token using refresh token
  Future<bool> refreshToken() async {
    try {
      final refreshToken = await SecureStorageService.getRefreshToken();
      if (refreshToken == null) return false;

      final response = await _apiSecurityService.post(
        endpoint: '/auth/refresh',
        body: {
          'refresh_token': refreshToken,
        },
        requireAuth: false, // Don't require auth for refresh endpoint
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final accessToken = data['access_token'];
        await SecureStorageService.saveJwtToken(accessToken);
        return true;
      }
      return false;
    } catch (e) {
      return false;
    }
  }

  /// Check if user is authenticated
  Future<bool> isAuthenticated() async {
    return await SecureStorageService.isAuthenticated();
  }

  /// Close the API security service when done
  Future<void> dispose() async {
    await _apiSecurityService.close();
  }
}

/// Riverpod provider for authentication service
final authServiceProvider = Provider<AuthService>((ref) {
  return AuthService(
    apiSecurityService: ref.read(apiSecurityServiceProvider),
  );
});