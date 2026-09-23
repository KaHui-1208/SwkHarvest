import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config/api_config.dart';
import '../models/api_exception.dart';

/// Single entry point for calling the SwkHarvest Node.js backend.
///
/// Feature code should call a named method (e.g. [testConnection]). When you add
/// a new backend route, add its path to [ApiEndpoints] and a matching method
/// here that delegates to [getJson] / [postJson].
///
/// Every method:
///   * prefixes the path with [ApiConfig.baseUrl];
///   * applies [ApiConfig.timeout];
///   * returns the decoded JSON object on success;
///   * throws [ApiException] on any failure.
class ApiService {
  ApiService._();

  // ---------------------------------------------------------------------------
  // Endpoints
  // ---------------------------------------------------------------------------

  /// `GET /api/test` — confirms the backend is up and reachable.
  ///
  /// Returns the backend payload, e.g.
  /// `{ "success": true, "message": "SwkHarvest API connection successful" }`.
  static Future<Map<String, dynamic>> testConnection() {
    return getJson(ApiEndpoints.test);
  }

  // ---------------------------------------------------------------------------
  // Generic helpers
  // ---------------------------------------------------------------------------

  /// Sends `GET {baseUrl}{path}` and returns the decoded JSON object.
  static Future<Map<String, dynamic>> getJson(String path) {
    return _send(() => http.get(_uri(path)), path);
  }

  /// Sends `POST {baseUrl}{path}` with a JSON body and returns the decoded
  /// JSON object.
  static Future<Map<String, dynamic>> postJson(
    String path,
    Map<String, dynamic> body,
  ) {
    return _send(
      () => http.post(
        _uri(path),
        headers: const {'Content-Type': 'application/json'},
        body: jsonEncode(body),
      ),
      path,
    );
  }

  // ---------------------------------------------------------------------------
  // Internals
  // ---------------------------------------------------------------------------

  static Uri _uri(String path) => Uri.parse('${ApiConfig.baseUrl}$path');

  static Future<Map<String, dynamic>> _send(
    Future<http.Response> Function() request,
    String path,
  ) async {
    http.Response response;
    try {
      response = await request().timeout(ApiConfig.timeout);
    } on TimeoutException {
      throw ApiException('Request timed out. Is the backend running?');
    } catch (e) {
      throw ApiException('Cannot reach the backend at ${ApiConfig.baseUrl}$path: $e');
    }
    return _parse(response);
  }

  static Map<String, dynamic> _parse(http.Response response) {
    final isSuccess = response.statusCode >= 200 && response.statusCode < 300;

    dynamic decoded;
    if (response.body.isNotEmpty) {
      try {
        decoded = jsonDecode(response.body);
      } catch (_) {
        throw ApiException(
          isSuccess ? 'Backend returned a non-JSON response' : 'HTTP ${response.statusCode}',
          statusCode: response.statusCode,
          body: response.body,
        );
      }
    }

    if (!isSuccess) {
      final message = decoded is Map && decoded['message'] is String
          ? decoded['message'] as String
          : 'HTTP ${response.statusCode}';
      throw ApiException(message, statusCode: response.statusCode, body: response.body);
    }

    if (decoded is Map<String, dynamic>) return decoded;
    if (decoded is Map) return Map<String, dynamic>.from(decoded);
    return <String, dynamic>{'data': decoded};
  }
}
