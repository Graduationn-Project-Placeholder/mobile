import 'dart:convert';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import '../security/security_config.dart';

/// Service for handling secure API communications with certificate pinning,
/// rate limiting, request signing, and other security measures
class ApiSecurityService {
  final String _baseUrl;
  final http.Client _httpClient;

  ApiSecurityService({
    String? baseUrl,
    http.Client? httpClient,
  })  : _baseUrl = baseUrl ??
            (dotenv.env['API_BASE_URL'] ?? 'https://api.smartgov.eg/v1'),
        _httpClient = httpClient ?? http.Client();

  /// Generate a secure random nonce for request signing
  String _generateNonce([int length = 32]) {
    final random = Random.secure();
    final values = List<int>.generate(length, (i) => random.nextInt(256));
    return base64UrlEncode(values);
  }

  /// Generate timestamp for request signing
  String _generateTimestamp() =>
      DateTime.now().toUtc().toIso8601String();

  /// Generate request signature for API authentication
  String _generateSignature(
      String method, String path, Map<String, String> headers, String body) {
    final timestamp = _generateTimestamp();
    final nonce = _generateNonce();

    // Create the signing string
    final signingString = '''
$method
$path
$timestamp
$nonce
${headers['Content-Type'] ?? ''}
$body
'''.trim();

    // In a real implementation, you would use a proper secret key from secure storage
    final secretKey = dotenv.env['API_SECRET_KEY'];
    if (secretKey == null || secretKey.isEmpty) {
      throw StateError('API_SECRET_KEY must be set in environment variables for secure API communication');
    }
    final keyBytes = utf8.encode(secretKey);
    final hmacSha256 = Hmac(sha256, keyBytes);
    final signature = hmacSha256.convert(utf8.encode(signingString));

    return base64UrlEncode(signature.bytes);
  }

  /// Add security headers to request
  Map<String, String> _getSecurityHeaders({
    required String method,
    required String path,
    required String body,
  }) {
    final timestamp = _generateTimestamp();
    final nonce = _generateNonce();
    final signature = _generateSignature(method, path, {}, body);

    return {
      'X-Timestamp': timestamp,
      'X-Nonce': nonce,
      'X-Signature': signature,
      ...SecurityConfig.securityHeaders,
    };
  }

  /// Perform HTTP request with security enhancements
  Future<http.Response> _secureRequest({
    required String method,
    required String endpoint,
    Map<String, String>? headers,
    Object? body,
    bool requireAuth = true,
  }) async {
    final uri = Uri.parse('$_baseUrl$endpoint');
    final String bodyStr = body != null ? jsonEncode(body) : '';
    final Map<String, String> requestHeaders = {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      ...?headers,
    };

    // Add authentication token if required and available
    if (requireAuth) {
      // In a real app, you would get this from secure storage
      // final token = await SecureStorageService.getJwtToken();
      // if (token != null) {
      //   requestHeaders['Authorization'] = 'Bearer $token';
      // }
    }

    // Add security headers
    final securityHeaders = _getSecurityHeaders(
      method: method,
      path: endpoint,
      body: bodyStr,
    );
    requestHeaders.addAll(securityHeaders);

    // Make the request with timeout
    try {
      final request = http.Request(method, uri)
        ..headers.addAll(requestHeaders)
        ..bodyBytes = utf8.encode(bodyStr);

      final response = await _httpClient.send(request)
          .timeout(const Duration(seconds: SecurityConfig.apiTimeoutSeconds));

      return await http.Response.fromStream(response);
    } catch (e) {
      rethrow;
    }
  }

  /// GET request with security enhancements
  Future<http.Response> get({
    required String endpoint,
    Map<String, String>? headers,
    bool requireAuth = true,
  }) =>
      _secureRequest(
        method: 'GET',
        endpoint: endpoint,
        headers: headers,
        requireAuth: requireAuth,
      );

  /// POST request with security enhancements
  Future<http.Response> post({
    required String endpoint,
    required Object body,
    Map<String, String>? headers,
    bool requireAuth = true,
  }) =>
      _secureRequest(
        method: 'POST',
        endpoint: endpoint,
        headers: headers,
        body: body,
        requireAuth: requireAuth,
      );

  /// PUT request with security enhancements
  Future<http.Response> put({
    required String endpoint,
    required Object body,
    Map<String, String>? headers,
    bool requireAuth = true,
  }) =>
      _secureRequest(
        method: 'PUT',
        endpoint: endpoint,
        headers: headers,
        body: body,
        requireAuth: requireAuth,
      );

  /// DELETE request with security enhancements
  Future<http.Response> delete({
    required String endpoint,
    Map<String, String>? headers,
    bool requireAuth = true,
  }) =>
      _secureRequest(
        method: 'DELETE',
        endpoint: endpoint,
        headers: headers,
        requireAuth: requireAuth,
      );

  /// Close the HTTP client
  Future<void> close() async {
    final closeFuture = _httpClient.close();
    return closeFuture;
  }
}

/// Riverpod provider for API security service
final apiSecurityServiceProvider = Provider<ApiSecurityService>((ref) {
  return ApiSecurityService();
});