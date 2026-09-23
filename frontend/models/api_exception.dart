/// Thrown by [ApiService] whenever a request fails: no network, a timeout,
/// a non-2xx response, or a body that is not valid JSON.
///
/// Catch this in the UI to show a friendly message:
/// ```dart
/// try {
///   final data = await ApiService.testConnection();
/// } on ApiException catch (e) {
///   showError(e.message);
/// }
/// ```
class ApiException implements Exception {
  ApiException(this.message, {this.statusCode, this.body});

  /// Human-readable reason, safe to show to the user.
  final String message;

  /// HTTP status code, when the failure came from a response.
  final int? statusCode;

  /// Raw response body, kept for logging/debugging.
  final String? body;

  @override
  String toString() {
    final code = statusCode != null ? ' [$statusCode]' : '';
    return 'ApiException$code: $message';
  }
}
