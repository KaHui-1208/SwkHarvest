import 'dart:convert';
import 'package:http/http.dart' as http;

class ApiService {
  // Android Emulator
  // static const String baseUrl = 'http://10.0.2.2:5000/api';
  static const String baseUrl = 'http://localhost:5000/api'; // Localhost for testing on web


  static Future<Map<String, dynamic>> testConnection() async {
    final response = await http.get(
      Uri.parse('$baseUrl/test'),
    );

    if (response.statusCode == 200) {
      return jsonDecode(response.body) as Map<String, dynamic>;
    } else {
      throw Exception(
        'API request failed: ${response.statusCode}',
      );
    }
  }

  /// Registers a new user in the backend / MongoDB users collection.
  ///
  /// Returns the decoded response body on success. Throws [ApiException]
  /// with a readable message when the backend rejects the request.
  static Future<Map<String, dynamic>> register(
    Map<String, dynamic> payload,
  ) async {
    final http.Response response;
    try {
      response = await http
          .post(
            Uri.parse('$baseUrl/auth/register'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode(payload),
          )
          .timeout(const Duration(seconds: 20));
    } catch (e) {
      throw ApiException('Could not reach the server. Is the backend running?');
    }

    Map<String, dynamic> body;
    try {
      body = jsonDecode(response.body) as Map<String, dynamic>;
    } catch (_) {
      body = {};
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return body;
    }

    throw ApiException(
      (body['message'] as String?) ??
          'Registration failed (${response.statusCode})',
    );
  }

  /// Authenticates a user against the backend / MongoDB users collection.
  /// [identifier] may be an email address or a phone number.
  ///
  /// Returns the decoded response body (`{ success, message, user }`) on
  /// success. Throws [ApiException] with a readable message otherwise.
  static Future<Map<String, dynamic>> login(
    String identifier,
    String password,
  ) async {
    final http.Response response;
    try {
      response = await http
          .post(
            Uri.parse('$baseUrl/auth/login'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'identifier': identifier, 'password': password}),
          )
          .timeout(const Duration(seconds: 20));
    } catch (e) {
      throw ApiException('Could not reach the server. Is the backend running?');
    }

    Map<String, dynamic> body;
    try {
      body = jsonDecode(response.body) as Map<String, dynamic>;
    } catch (_) {
      body = {};
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return body;
    }

    throw ApiException(
      (body['message'] as String?) ?? 'Login failed (${response.statusCode})',
    );
  }

  /// Runs OCR on the uploaded MyKAD image(s) and returns the detected IC number.
  ///
  /// [frontDataUrl] / [backDataUrl] are `data:image/...;base64,...` strings.
  /// Returns the detected IC number (e.g. `950212-13-5819`). Throws
  /// [ApiException] when nothing readable is found.
  static Future<String> scanIc(
    String frontDataUrl, {
    String? backDataUrl,
  }) async {
    final http.Response response;
    try {
      response = await http
          .post(
            Uri.parse('$baseUrl/auth/scan-ic'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'front': frontDataUrl,
              'back': ?backDataUrl,
            }),
          )
          .timeout(const Duration(seconds: 60));
    } catch (e) {
      throw ApiException('Could not reach the server. Is the backend running?');
    }

    Map<String, dynamic> body;
    try {
      body = jsonDecode(response.body) as Map<String, dynamic>;
    } catch (_) {
      body = {};
    }

    if (response.statusCode >= 200 &&
        response.statusCode < 300 &&
        body['icNumber'] is String) {
      return body['icNumber'] as String;
    }

    throw ApiException(
      (body['message'] as String?) ??
          'Could not detect the IC number (${response.statusCode})',
    );
  }

  /// OCRs an uploaded SSM business certificate and checks the registration
  /// number on it against [expected].
  ///
  /// Returns the raw body: `{ success, match, detected, candidates, message }`.
  /// `match` is `true` when the certificate carries [expected], `false` when a
  /// number was read but it differs. Throws [ApiException] when nothing readable
  /// is found or the request fails.
  static Future<Map<String, dynamic>> verifySsmCertificate(
    String certificateDataUrl, {
    required String expected,
  }) async {
    final http.Response response;
    try {
      response = await http
          .post(
            Uri.parse('$baseUrl/auth/verify-ssm'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'certificate': certificateDataUrl,
              'expected': expected,
            }),
          )
          .timeout(const Duration(seconds: 60));
    } catch (e) {
      throw ApiException('Could not reach the server. Is the backend running?');
    }

    Map<String, dynamic> body;
    try {
      body = jsonDecode(response.body) as Map<String, dynamic>;
    } catch (_) {
      body = {};
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return body;
    }

    throw ApiException(
      (body['message'] as String?) ??
          'Could not read the certificate (${response.statusCode})',
    );
  }
}

class ApiException implements Exception {
  ApiException(this.message);

  final String message;

  @override
  String toString() => message;
}
