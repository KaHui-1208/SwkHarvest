import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;

/// Adds the login token to every request to our backend, and notices when
/// the server says the session has ended (401) so the app can log out.
class _AuthClient extends http.BaseClient {
  final http.Client _inner = http.Client();

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final token = ApiService.authToken;
    final ours = request.url.toString().startsWith(ApiService.baseUrl);
    if (ours && token != null && token.isNotEmpty) {
      request.headers['Authorization'] = 'Bearer $token';
    }
    final response = await _inner.send(request);
    if (ours && token != null && response.statusCode == 401) {
      ApiService.onSessionExpired?.call();
    }
    return response;
  }
}

class ApiService {
  /// Login token (JWT) sent as "Authorization: Bearer ..." on every request.
  static String? authToken;

  /// Called when a request with a token gets 401: the session has ended
  /// (expired, or the password was reset on another device).
  static void Function()? onSessionExpired;

  static final http.Client _client = _AuthClient();
  // Production backend hosted on Render. Used by web, Android and iOS builds.
  static const String _productionBaseUrl =
      'https://swk-harvest-api.onrender.com/api';

  // Optional override for local development only, e.g.
  //   flutter run --dart-define=API_BASE_URL=http://<pc-ip>:5000/api
  // Release builds without this flag always use the Render backend.
  static const String _apiBaseUrl = String.fromEnvironment('API_BASE_URL');

  static String get baseUrl =>
      _apiBaseUrl.isNotEmpty ? _apiBaseUrl : _productionBaseUrl;


  static Future<Map<String, dynamic>> testConnection() async {
    final response = await _client.get(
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
      response = await _client
          .post(
            Uri.parse('$baseUrl/auth/register'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode(payload),
          )
          // The server re-reads the MyKAD / SSM images (OCR), which can be
          // slow on the free server (and longer if it was asleep).
          .timeout(const Duration(seconds: 180));
    } on TimeoutException {
      // The server may still finish creating the account. Sending the form
      // again is safe: it carries the same registrationKey.
      throw ApiException('The server is taking longer than usual. Tap "Complete & Register" again - if your account was already created, it will simply finish.');
    } catch (e) {
      throw ApiException('Could not reach the server. Check your internet connection and try again.');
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

  /// Registration step 1: throws [ApiException] if the email or phone number
  /// already has an account.
  static Future<void> checkAccount({required String email, required String phoneNumber}) async {
    final http.Response response;
    try {
      response = await _client
          .post(
            Uri.parse('$baseUrl/auth/check-account'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'email': email, 'phoneNumber': phoneNumber}),
          )
          .timeout(const Duration(seconds: 60));
    } catch (_) {
      throw ApiException('Could not reach the server. Check your internet connection and try again.');
    }
    if (response.statusCode >= 200 && response.statusCode < 300) return;
    Map<String, dynamic> body;
    try {
      body = jsonDecode(response.body) as Map<String, dynamic>;
    } catch (_) {
      body = {};
    }
    throw ApiException((body['message'] as String?) ?? 'Could not check your details (${response.statusCode})');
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
      response = await _client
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

  /// Checks the saved login token and returns the user (for "keep me logged
  /// in"). Throws [ApiException] with [ApiException.isAuthError] when the
  /// token is no longer valid.
  static Future<Map<String, dynamic>> getMe() async {
    final body = await _chatRequest(
      () => _client.get(Uri.parse('$baseUrl/auth/me')),
      'Could not check your login',
    );
    return (body['user'] as Map?)?.cast<String, dynamic>() ?? {};
  }

  /// Emails a 6-digit reset code. [identifier] = email or phone number.
  /// Returns { message, sentTo? }.
  static Future<Map<String, dynamic>> forgotPassword(String identifier) async {
    return _chatRequest(
      () => _client.post(
        Uri.parse('$baseUrl/auth/forgot-password'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'identifier': identifier}),
      ),
      'Could not send the code',
    );
  }

  /// Sets a new password with the emailed code. Returns { user, token }.
  static Future<Map<String, dynamic>> resetPassword({
    required String identifier,
    required String code,
    required String newPassword,
  }) async {
    return _chatRequest(
      () => _client.post(
        Uri.parse('$baseUrl/auth/reset-password'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'identifier': identifier, 'code': code, 'newPassword': newPassword}),
      ),
      'Could not reset the password',
    );
  }

  /// Rescans MyKAD / SSM documents from Profile > Verification. Images are
  /// data URLs. Returns { message, account }.
  static Future<Map<String, dynamic>> resubmitVerification({
    required String idNumber,
    String? icFront,
    String? icBack,
    String? certificate,
    // Live face check photos (Personal accounts): faceSelfie, faceSideA, faceSideB.
    Map<String, String>? face,
  }) async {
    final http.Response response;
    try {
      response = await _client
          .put(
            Uri.parse('$baseUrl/users/me/verification'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'idNumber': idNumber,
              if (icFront != null) 'identityCardFront': icFront,
              if (icBack != null) 'identityCardBack': icBack,
              if (certificate != null) 'businessCertificate': certificate,
              ...?face,
            }),
          )
          // The server reads the images (OCR), which can be slow.
          .timeout(const Duration(seconds: 90));
    } catch (_) {
      throw ApiException('Could not reach the server. Is the backend running?');
    }
    Map<String, dynamic> body;
    try {
      body = jsonDecode(response.body) as Map<String, dynamic>;
    } catch (_) {
      body = {};
    }
    if (response.statusCode >= 200 && response.statusCode < 300) return body;
    throw ApiException(
      (body['message'] as String?) ?? 'Could not check your documents (${response.statusCode})',
      statusCode: response.statusCode,
    );
  }

  /// "Ask an admin for help" (camera can't pass the automatic check): sends
  /// the documents on file, a plain selfie (MyKAD accounts) and a note to
  /// the admin queue. Returns { message, account }.
  static Future<Map<String, dynamic>> requestVerificationHelp({String note = '', String? selfie}) {
    return _chatRequest(
      () => _client.post(
        Uri.parse('$baseUrl/users/me/verification/help'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'note': note, if (selfie != null) 'selfie': selfie}),
      ),
      'Could not send your request',
    );
  }

  /// Admin: accounts with a verification status ('pending', 'rejected',
  /// 'verified', 'unverified'). Returns { counts, users }.
  static Future<Map<String, dynamic>> adminVerifications(String status) {
    return _chatRequest(
      () => _client.get(Uri.parse('$baseUrl/admin/verifications?status=$status')),
      'Could not load the list',
    );
  }

  /// Admin: one account with its card images (data URLs) and history.
  static Future<Map<String, dynamic>> adminVerification(String id) async {
    final body = await _chatRequest(
      () => _client.get(Uri.parse('$baseUrl/admin/verifications/$id')),
      'Could not load the account',
    );
    return (body['user'] as Map?)?.cast<String, dynamic>() ?? {};
  }

  /// Admin: approve or reject one pending submission. A reason is needed to
  /// reject. [attempt] is the submission number the admin was looking at
  /// (the server refuses the decision if the user resubmitted since, if it
  /// was already rejected, or if it is already approved and locked).
  static Future<Map<String, dynamic>> adminDecide(String id, {required bool approve, String reason = '', int? attempt}) {
    return _chatRequest(
      () => _client.post(
        Uri.parse('$baseUrl/admin/verifications/$id/${approve ? 'approve' : 'reject'}'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'reason': reason, 'attempt': ?attempt}),
      ),
      'Could not save the decision',
    );
  }

  /// Admin: all accounts, newest first. Returns { users, total, page, pageSize }.
  static Future<Map<String, dynamic>> adminUsers({String q = '', String? status, bool? suspended, int page = 1}) {
    final query = <String, String>{
      if (q.trim().isNotEmpty) 'q': q.trim(),
      'status': ?status,
      if (suspended != null) 'suspended': '$suspended',
      'page': '$page',
    };
    return _chatRequest(
      () => _client.get(Uri.parse('$baseUrl/admin/users').replace(queryParameters: query)),
      'Could not load the accounts',
    );
  }

  /// Admin: one account with activity counts and its audit history.
  static Future<Map<String, dynamic>> adminUser(String id) async {
    final body = await _chatRequest(
      () => _client.get(Uri.parse('$baseUrl/admin/users/$id')),
      'Could not load the account',
    );
    return (body['user'] as Map?)?.cast<String, dynamic>() ?? {};
  }

  /// Admin: edits profile fields (name, phoneNumber, division, role,
  /// entityName). Verification fields can't be edited.
  static Future<Map<String, dynamic>> adminEditUser(String id, Map<String, String> fields, {String reason = ''}) {
    return _chatRequest(
      () => _client.patch(
        Uri.parse('$baseUrl/admin/users/$id'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({...fields, 'reason': reason}),
      ),
      'Could not update the account',
    );
  }

  /// Admin: suspends (blocks login, signs out everywhere) or reactivates.
  static Future<Map<String, dynamic>> adminSetSuspended(String id, {required bool suspend, String reason = ''}) {
    return _chatRequest(
      () => _client.post(
        Uri.parse('$baseUrl/admin/users/$id/${suspend ? 'suspend' : 'unsuspend'}'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'reason': reason}),
      ),
      suspend ? 'Could not suspend the account' : 'Could not reactivate the account',
    );
  }

  /// Admin: permanently deletes an account. [confirmEmail] must be its email.
  static Future<Map<String, dynamic>> adminDeleteUser(String id, {required String reason, required String confirmEmail}) {
    return _chatRequest(
      () => _client.delete(
        Uri.parse('$baseUrl/admin/users/$id'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'reason': reason, 'confirmEmail': confirmEmail}),
      ),
      'Could not delete the account',
    );
  }

  /// Admin: the audit history of admin actions, newest first.
  /// Returns { entries, total, page, pageSize }.
  static Future<Map<String, dynamic>> adminAudit({String? action, String? target, int page = 1}) {
    final query = <String, String>{'action': ?action, 'target': ?target, 'page': '$page'};
    return _chatRequest(
      () => _client.get(Uri.parse('$baseUrl/admin/audit').replace(queryParameters: query)),
      'Could not load the audit history',
    );
  }

  /// Checks an IC / SSM number is possible and not used by another account.
  /// Returns the number formatted by the server (e.g. 950212-13-5819).
  static Future<String> checkId({required String type, required String idNumber}) async {
    final body = await _chatRequest(
      () => _client.post(
        Uri.parse('$baseUrl/auth/check-id'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'type': type, 'idNumber': idNumber}),
      ),
      'Could not check the number',
    );
    return (body['idNumber'] ?? '').toString();
  }

  /// Checks the phone number belongs to an account before an SMS is sent.
  /// Returns the number in +60 form, ready for Firebase.
  static Future<String> checkResetPhone(String phone) async {
    final body = await _chatRequest(
      () => _client.post(
        Uri.parse('$baseUrl/auth/phone-reset/check'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'phone': phone}),
      ),
      'Could not check the phone number',
    );
    return (body['phone'] ?? '').toString();
  }

  /// Sets a new password using a Firebase phone-verified ID token.
  /// Returns { user, token }.
  static Future<Map<String, dynamic>> resetPasswordWithPhone({
    required String idToken,
    required String newPassword,
  }) async {
    return _chatRequest(
      () => _client.post(
        Uri.parse('$baseUrl/auth/phone-reset'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'idToken': idToken, 'newPassword': newPassword}),
      ),
      'Could not reset the password',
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
      response = await _client
          .post(
            Uri.parse('$baseUrl/auth/scan-ic'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'front': frontDataUrl,
              'back': ?backDataUrl,
            }),
          )
          .timeout(const Duration(seconds: 90)); // OCR tries several passes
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
      response = await _client
          .post(
            Uri.parse('$baseUrl/auth/verify-ssm'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'certificate': certificateDataUrl,
              'expected': expected,
            }),
          )
          .timeout(const Duration(seconds: 90)); // OCR tries several passes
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

  /// Posts a new harvest listing to the backend / MongoDB listings collection.
  ///
  /// Returns the decoded response body (`{ success, message, listing }`) on
  /// success. Throws [ApiException] with a readable message otherwise.
  static Future<Map<String, dynamic>> createListing(
    Map<String, dynamic> payload,
  ) async {
    final http.Response response;
    try {
      response = await _client
          .post(
            Uri.parse('$baseUrl/listings'),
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
          'Failed to post listing (${response.statusCode})',
    );
  }

  /// Fetches every published listing across all farmers, for the
  /// marketplace / Browse Crops view.
  ///
  /// Returns the list of listings. Throws [ApiException] with a readable
  /// message when the request fails.
  static Future<List<Map<String, dynamic>>> getAllListings() async {
    final http.Response response;
    try {
      response = await _client
          .get(Uri.parse('$baseUrl/listings'))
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
      final listings = body['listings'];
      if (listings is List) {
        return listings.whereType<Map<String, dynamic>>().toList();
      }
      return <Map<String, dynamic>>[];
    }

    throw ApiException(
      (body['message'] as String?) ??
          'Failed to load marketplace listings (${response.statusCode})',
    );
  }

  /// Fetches every harvest listing owned by [farmerEmail] from the backend.
  ///
  /// Returns the list of listings. Throws [ApiException] with a readable
  /// message when the request fails.
  static Future<List<Map<String, dynamic>>> getMyListings(
    String farmerEmail,
  ) async {
    final http.Response response;
    try {
      response = await _client
          .get(
            Uri.parse(
              '$baseUrl/listings/mine?email=${Uri.encodeQueryComponent(farmerEmail)}',
            ),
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
      final listings = body['listings'];
      if (listings is List) {
        return listings.whereType<Map<String, dynamic>>().toList();
      }
      return <Map<String, dynamic>>[];
    }

    throw ApiException(
      (body['message'] as String?) ??
          'Failed to load listings (${response.statusCode})',
    );
  }

  /// Updates an existing harvest listing (name, price, stock, tags, photo, â€¦).
  ///
  /// Returns the decoded response body (`{ success, message, listing }`) on
  /// success. Throws [ApiException] with a readable message otherwise.
  static Future<Map<String, dynamic>> updateListing(
    String id,
    Map<String, dynamic> payload,
  ) async {
    final http.Response response;
    try {
      response = await _client
          .put(
            Uri.parse('$baseUrl/listings/$id'),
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
          'Failed to update listing (${response.statusCode})',
    );
  }

  /// Deletes a harvest listing owned by [farmerEmail].
  ///
  /// Throws [ApiException] with a readable message when the request fails.
  static Future<void> deleteListing(
    String id, {
    required String farmerEmail,
  }) async {
    final http.Response response;
    try {
      response = await _client
          .delete(
            Uri.parse(
              '$baseUrl/listings/$id?email=${Uri.encodeQueryComponent(farmerEmail)}',
            ),
          )
          .timeout(const Duration(seconds: 20));
    } catch (e) {
      throw ApiException('Could not reach the server. Is the backend running?');
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return;
    }

    Map<String, dynamic> body;
    try {
      body = jsonDecode(response.body) as Map<String, dynamic>;
    } catch (_) {
      body = {};
    }

    throw ApiException(
      (body['message'] as String?) ??
          'Failed to delete listing (${response.statusCode})',
    );
  }

  // ---------------------------------------------------------------------------
  // Sourcing requests
  // ---------------------------------------------------------------------------

  /// Fetches every sourcing request that hasn't passed its time limit yet.
  static Future<List<Map<String, dynamic>>> getRequests() async {
    final body = await _chatRequest(
      () => _client.get(Uri.parse('$baseUrl/requests')),
      'Failed to load requests',
    );
    final list = body['requests'];
    return list is List ? list.whereType<Map<String, dynamic>>().toList() : [];
  }

  /// Posts a new sourcing request; `durationDays` sets how long it stays live.
  static Future<Map<String, dynamic>> createRequest(Map<String, dynamic> payload) async {
    final body = await _chatRequest(
      () => _client.post(
        Uri.parse('$baseUrl/requests'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(payload),
      ),
      'Failed to post request',
    );
    return (body['request'] as Map?)?.cast<String, dynamic>() ?? {};
  }

  /// Updates a sourcing request owned by `payload['buyerEmail']`.
  static Future<Map<String, dynamic>> updateRequest(String id, Map<String, dynamic> payload) async {
    final body = await _chatRequest(
      () => _client.put(
        Uri.parse('$baseUrl/requests/$id'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(payload),
      ),
      'Failed to update request',
    );
    return (body['request'] as Map?)?.cast<String, dynamic>() ?? {};
  }

  /// Deletes a sourcing request owned by [email].
  static Future<void> deleteRequest(String id, {required String email}) async {
    await _chatRequest(
      () => _client.delete(
        Uri.parse('$baseUrl/requests/$id?email=${Uri.encodeQueryComponent(email)}'),
      ),
      'Failed to delete request',
    );
  }

  // ---------------------------------------------------------------------------
  // In-app chat
  // ---------------------------------------------------------------------------

  /// Sends a chat request and returns the decoded body, or throws
  /// [ApiException] with the backend's message (or [fallbackError]).
  static Future<Map<String, dynamic>> _chatRequest(
    Future<http.Response> Function() send,
    String fallbackError,
  ) async {
    final http.Response response;
    try {
      response = await send().timeout(const Duration(seconds: 20));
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
      (body['message'] as String?) ?? '$fallbackError (${response.statusCode})',
      statusCode: response.statusCode,
    );
  }

  /// Public profile of another user (name, role, division, photo, â€¦).
  static Future<Map<String, dynamic>> getUserProfile(String email) async {
    final body = await _chatRequest(
      () => _client.get(Uri.parse('$baseUrl/users/profile?email=${Uri.encodeQueryComponent(email)}')),
      'Failed to load profile',
    );
    return (body['user'] as Map?)?.cast<String, dynamic>() ?? {};
  }

  /// The SwkHarvest support account (an admin) for "Chat with Support".
  static Future<({String email, String name})> getSupportContact() async {
    final body = await _chatRequest(
      () => _client.get(Uri.parse('$baseUrl/users/support')),
      'Support is not available right now',
    );
    final support = (body['support'] as Map?) ?? {};
    return (email: (support['email'] ?? '').toString(), name: (support['name'] ?? '').toString());
  }

  /// The logged-in user's own account: name, phone, division, masked ID,
  /// member since, rating and saved addresses.
  static Future<Map<String, dynamic>> getMyAccount(String email) async {
    final body = await _chatRequest(
      () => _client.get(Uri.parse('$baseUrl/users/me?email=${Uri.encodeQueryComponent(email)}')),
      'Failed to load your account',
    );
    return (body['user'] as Map?)?.cast<String, dynamic>() ?? {};
  }

  /// Registers this device's Firebase token so the user gets phone pushes.
  static Future<void> savePushToken(String email, String token) async {
    await _chatRequest(
      () => _client.post(
        Uri.parse('$baseUrl/users/push-token'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'email': email, 'token': token}),
      ),
      'Failed to turn on notifications',
    );
  }

  /// Stops pushes to this device (on sign-out).
  static Future<void> removePushToken(String email, String token) async {
    await _chatRequest(
      () => _client.delete(
        Uri.parse('$baseUrl/users/push-token'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'email': email, 'token': token}),
      ),
      'Failed to turn off notifications',
    );
  }

  /// Changes the user's name and/or home division. Returns the account.
  static Future<Map<String, dynamic>> updateMyAccount(
    String email, {
    String? name,
    String? phoneNumber,
    String? division,
  }) async {
    final body = await _chatRequest(
      () => _client.put(
        Uri.parse('$baseUrl/users/me'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'email': email,
          if (name != null) 'name': name,
          if (phoneNumber != null) 'phoneNumber': phoneNumber,
          if (division != null) 'division': division,
        }),
      ),
      'Failed to update your profile',
    );
    return (body['user'] as Map?)?.cast<String, dynamic>() ?? {};
  }

  /// Replaces the user's saved delivery addresses. Returns the saved list.
  static Future<List<Map<String, dynamic>>> saveAddresses(
    String email,
    List<Map<String, dynamic>> addresses,
  ) async {
    final body = await _chatRequest(
      () => _client.put(
        Uri.parse('$baseUrl/users/addresses'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'email': email, 'addresses': addresses}),
      ),
      'Failed to save your addresses',
    );
    final list = body['addresses'];
    return list is List ? list.whereType<Map<String, dynamic>>().toList() : [];
  }

  /// Reviews [email] received from trade partners and the ones they gave,
  /// newest first. Returns { summary: {average, count, stars}, received, given }.
  static Future<Map<String, dynamic>> getReviews(String email) async {
    final body = await _chatRequest(
      () => _client.get(Uri.parse('$baseUrl/users/reviews?email=${Uri.encodeQueryComponent(email)}')),
      'Failed to load reviews',
    );
    List<Map<String, dynamic>> list(dynamic v) =>
        v is List ? v.whereType<Map<String, dynamic>>().toList() : [];
    return {
      'summary': (body['summary'] as Map?)?.cast<String, dynamic>() ?? {},
      'received': list(body['received']),
      'given': list(body['given']),
    };
  }

  /// Sets the user's profile photo (a `data:image/...` URL, or '' to remove).
  static Future<void> updateProfilePhoto(String email, String photo) async {
    await _chatRequest(
      () => _client.put(
        Uri.parse('$baseUrl/users/photo'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'email': email, 'photo': photo}),
      ),
      'Failed to update photo',
    );
  }

  /// Lists every chat the user takes part in, most recent first.
  static Future<List<Map<String, dynamic>>> getConversations(String email) async {
    final body = await _chatRequest(
      () => _client.get(Uri.parse('$baseUrl/chats?email=${Uri.encodeQueryComponent(email)}')),
      'Failed to load chats',
    );
    final list = body['conversations'];
    return list is List ? list.whereType<Map<String, dynamic>>().toList() : [];
  }

  /// Moves a chat to / from the user's Archived list (only for this user).
  static Future<Map<String, dynamic>> archiveConversation(String conversationId, String email, {required bool archived}) {
    return _chatRequest(
      () => _client.post(
        Uri.parse('$baseUrl/chats/$conversationId/archive'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'email': email, 'archived': archived}),
      ),
      'Could not update the chat',
    );
  }

  /// Pins / unpins a chat at the top of the user's inbox (max 3, only for
  /// this user). Returns { conversation }.
  static Future<Map<String, dynamic>> pinConversation(String conversationId, String email, {required bool pinned}) {
    return _chatRequest(
      () => _client.post(
        Uri.parse('$baseUrl/chats/$conversationId/pin'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'email': email, 'pinned': pinned}),
      ),
      'Could not update the chat',
    );
  }

  /// Deletes a chat for this user only (the other person keeps it). It comes
  /// back, with only the new messages, if a new message arrives.
  static Future<Map<String, dynamic>> deleteConversation(String conversationId, String email) {
    return _chatRequest(
      () => _client.delete(Uri.parse('$baseUrl/chats/$conversationId?email=${Uri.encodeQueryComponent(email)}')),
      'Could not delete the chat',
    );
  }

  /// Opens (or creates) the chat between [email] and [otherEmail].
  static Future<Map<String, dynamic>> startConversation({
    required String email,
    required String name,
    required String otherEmail,
    String? otherName,
    String? requestId,
  }) async {
    final body = await _chatRequest(
      () => _client.post(
        Uri.parse('$baseUrl/chats/start'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'email': email,
          'name': name,
          'otherEmail': otherEmail,
          'otherName': ?otherName,
          'requestId': ?requestId,
        }),
      ),
      'Failed to open chat',
    );
    return (body['conversation'] as Map?)?.cast<String, dynamic>() ?? {};
  }

  /// Loads a chat's messages (oldest first) and marks incoming ones as read.
  /// Also returns the conversation (e.g. the sourcing request it is linked to).
  static Future<({Map<String, dynamic> conversation, List<Map<String, dynamic>> messages})> getMessages(
    String conversationId,
    String email,
  ) async {
    final body = await _chatRequest(
      () => _client.get(Uri.parse(
        '$baseUrl/chats/$conversationId/messages?email=${Uri.encodeQueryComponent(email)}',
      )),
      'Failed to load messages',
    );
    final list = body['messages'];
    return (
      conversation: (body['conversation'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{},
      messages: list is List ? list.whereType<Map<String, dynamic>>().toList() : <Map<String, dynamic>>[],
    );
  }

  /// Sends a text message and returns the saved message.
  static Future<Map<String, dynamic>> sendMessage(
    String conversationId,
    String email,
    String text,
  ) async {
    final body = await _chatRequest(
      () => _client.post(
        Uri.parse('$baseUrl/chats/$conversationId/messages'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'email': email, 'text': text}),
      ),
      'Failed to send message',
    );
    return (body['message'] as Map?)?.cast<String, dynamic>() ?? {};
  }

  /// Sends a map location (e.g. a pickup point) and returns the saved message.
  static Future<Map<String, dynamic>> sendLocation(
    String conversationId,
    String email, {
    required double lat,
    required double lng,
    String label = '',
  }) async {
    final body = await _chatRequest(
      () => _client.post(
        Uri.parse('$baseUrl/chats/$conversationId/messages'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'email': email,
          'type': 'location',
          'location': {'lat': lat, 'lng': lng, 'label': label},
        }),
      ),
      'Failed to send location',
    );
    return (body['message'] as Map?)?.cast<String, dynamic>() ?? {};
  }

  /// Sends a deal proposal ({quantity, unit, pricePerUnit, totalPrice,
  /// method, date}) and returns the saved message.
  static Future<Map<String, dynamic>> sendDeal(
    String conversationId,
    String email,
    Map<String, dynamic> deal,
  ) async {
    final body = await _chatRequest(
      () => _client.post(
        Uri.parse('$baseUrl/chats/$conversationId/messages'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'email': email, 'type': 'deal', 'deal': deal}),
      ),
      'Failed to send deal',
    );
    return (body['message'] as Map?)?.cast<String, dynamic>() ?? {};
  }

  /// Accepts or rejects a deal proposal. Returns the updated deal message,
  /// the order created when it was accepted, and the automatic checkout
  /// message (choose payment & delivery address) sent after accepting.
  static Future<({Map<String, dynamic> message, Map<String, dynamic>? order, Map<String, dynamic>? checkoutMessage})> respondToDeal(
    String conversationId,
    String messageId,
    String email, {
    required bool accept,
  }) async {
    final body = await _chatRequest(
      () => _client.post(
        Uri.parse('$baseUrl/chats/$conversationId/messages/$messageId/respond'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'email': email, 'action': accept ? 'accept' : 'reject'}),
      ),
      'Failed to answer deal',
    );
    return (
      message: (body['message'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{},
      order: (body['order'] as Map?)?.cast<String, dynamic>(),
      checkoutMessage: (body['checkoutMessage'] as Map?)?.cast<String, dynamic>(),
    );
  }

  /// The buyer answers the checkout message sent after accepting a deal:
  /// [paymentOption] is 'online' or 'cash'; delivery orders also need the
  /// [deliveryAddress] (and the map pin, when one was picked). Returns the
  /// updated checkout message and order.
  static Future<({Map<String, dynamic> message, Map<String, dynamic> order})> confirmDealCheckout(
    String conversationId,
    String messageId,
    String email, {
    required String paymentOption,
    String deliveryAddress = '',
    double? deliveryLat,
    double? deliveryLng,
  }) async {
    final body = await _chatRequest(
      () => _client.post(
        Uri.parse('$baseUrl/chats/$conversationId/messages/$messageId/checkout'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'email': email,
          'paymentOption': paymentOption,
          'deliveryAddress': deliveryAddress,
          'deliveryLat': deliveryLat,
          'deliveryLng': deliveryLng,
        }),
      ),
      'Failed to save your choice',
    );
    return (
      message: (body['message'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{},
      order: (body['order'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{},
    );
  }

  /// Every order the user is part of (as seller or buyer), newest first.
  static Future<List<Map<String, dynamic>>> getOrders(String email) async {
    final body = await _chatRequest(
      () => _client.get(Uri.parse('$baseUrl/orders?email=${Uri.encodeQueryComponent(email)}')),
      'Failed to load orders',
    );
    final list = body['orders'];
    return list is List ? list.whereType<Map<String, dynamic>>().toList() : [];
  }

  /// Moves an order to its next fulfilment step (seller only). The final step
  /// (Arrived / Picked Up) needs [proofImage], a base64 image data URL.
  /// Returns the updated order.
  static Future<Map<String, dynamic>> updateOrderStatus({
    required String orderId,
    required String email,
    required String status,
    String? proofImage,
  }) async {
    final body = await _chatRequest(
      () => _client.patch(
        Uri.parse('$baseUrl/orders/$orderId/status'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'email': email, 'status': status, 'proofImage': proofImage}),
      ),
      'Failed to update order',
    );
    return (body['order'] as Map?)?.cast<String, dynamic>() ?? {};
  }

  /// Cancels an order the user is buying (allowed while it is "Preparing").
  /// [reason] is one of the server's cancel reasons; "Other" needs [note].
  /// An online payment is refunded in full. Calling it again on a cancelled
  /// order whose refund failed retries the refund. Returns the updated order.
  static Future<Map<String, dynamic>> cancelOrder({
    required String orderId,
    required String email,
    String reason = '',
    String note = '',
  }) async {
    final body = await _chatRequest(
      () => _client.post(
        Uri.parse('$baseUrl/orders/$orderId/cancel'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'email': email, 'reason': reason, 'note': note}),
      ),
      'Failed to cancel order',
    );
    return (body['order'] as Map?)?.cast<String, dynamic>() ?? {};
  }

  /// Saves a review for a completed order: the buyer rates the seller, the
  /// seller rates the buyer (once each). Returns the updated order.
  static Future<Map<String, dynamic>> reviewOrder({
    required String orderId,
    required String email,
    required int rating,
    required String feedback,
  }) async {
    final body = await _chatRequest(
      () => _client.post(
        Uri.parse('$baseUrl/orders/$orderId/review'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'email': email, 'rating': rating, 'feedback': feedback}),
      ),
      'Failed to save review',
    );
    return (body['order'] as Map?)?.cast<String, dynamic>() ?? {};
  }

  /// Starts (or reuses) a Stripe Checkout payment for an order the user is
  /// buying. Returns the Stripe-hosted payment page URL to open.
  static Future<String> createCheckoutSession({
    required String orderId,
    required String email,
  }) async {
    final body = await _chatRequest(
      () => _client.post(
        Uri.parse('$baseUrl/payments/checkout-session'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'orderId': orderId, 'email': email}),
      ),
      'Failed to start payment',
    );
    final url = body['url'];
    if (url is! String || url.isEmpty) throw ApiException('Stripe did not return a payment page');
    return url;
  }

  /// Asks the server to check the order's Stripe payment and returns the
  /// (possibly now paid) order.
  static Future<Map<String, dynamic>> verifyPayment({
    required String orderId,
    required String email,
  }) async {
    final body = await _chatRequest(
      () => _client.post(
        Uri.parse('$baseUrl/payments/verify'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'orderId': orderId, 'email': email}),
      ),
      'Failed to check payment',
    );
    return (body['order'] as Map?)?.cast<String, dynamic>() ?? {};
  }

  /// Places an order on a marketplace listing. The order is saved in the
  /// database, so the seller sees it under "My Contract". Returns the order.
  static Future<Map<String, dynamic>> createOrder({
    required String buyerEmail,
    String? buyerName,
    required String listingId,
    required double quantity,
    required String method, // 'delivery' or 'collection'
    String? deliveryAddress,
    double? deliveryLat,
    double? deliveryLng,
    List<String> services = const [],
    String paymentOption = 'online', // 'online' (Stripe) or 'cash' (on delivery / pickup)
    String? contactPhone, // the number the seller calls on arrival / pickup
  }) async {
    final body = await _chatRequest(
      () => _client.post(
        Uri.parse('$baseUrl/orders'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'buyerEmail': buyerEmail,
          'buyerName': buyerName,
          'listingId': listingId,
          'quantity': quantity,
          'method': method,
          'deliveryAddress': deliveryAddress,
          'deliveryLat': deliveryLat,
          'deliveryLng': deliveryLng,
          'services': services,
          'paymentOption': paymentOption,
          if (contactPhone != null && contactPhone.isNotEmpty) 'contactPhone': contactPhone,
        }),
      ),
      'Failed to place order',
    );
    return (body['order'] as Map?)?.cast<String, dynamic>() ?? {};
  }

  /// The user's latest notifications (newest first): id, title, message,
  /// type ('order' | 'success' | 'alert' | 'info'), target ('orders' |
  /// 'chat' | ''), isRead, createdAt.
  static Future<List<Map<String, dynamic>>> getNotifications(String email) async {
    final body = await _chatRequest(
      () => _client.get(Uri.parse('$baseUrl/notifications?email=${Uri.encodeQueryComponent(email)}')),
      'Failed to load notifications',
    );
    return ((body['notifications'] as List?) ?? []).map((n) => (n as Map).cast<String, dynamic>()).toList();
  }

  static Future<void> markNotificationRead(String id, String email) async {
    await _chatRequest(
      () => _client.patch(
        Uri.parse('$baseUrl/notifications/$id/read'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'email': email}),
      ),
      'Failed to update notification',
    );
  }

  static Future<void> markAllNotificationsRead(String email) async {
    await _chatRequest(
      () => _client.patch(
        Uri.parse('$baseUrl/notifications/read-all'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'email': email}),
      ),
      'Failed to update notifications',
    );
  }

  /// Vehicle sizes, additional services and the mileage rule used to price
  /// delivery: { vehicles: [{id, label, baseFare}], services: [{id, label, price}],
  /// freeKm, perKm }.
  static Future<Map<String, dynamic>> getDeliveryOptions() async {
    final body = await _chatRequest(
      () => _client.get(Uri.parse('$baseUrl/orders/delivery-options')),
      'Failed to load delivery options',
    );
    return body.cast<String, dynamic>();
  }

  /// The Logistics & Escrow Fee for delivering a listing to a map pin with the
  /// seller's vehicle and the chosen services, worked out by the server
  /// (road distance).
  static Future<Map<String, dynamic>> getDeliveryQuote({
    required String listingId,
    required double deliveryLat,
    required double deliveryLng,
    List<String> services = const [],
  }) async {
    final body = await _chatRequest(
      () => _client.post(
        Uri.parse('$baseUrl/orders/delivery-quote'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'listingId': listingId,
          'deliveryLat': deliveryLat,
          'deliveryLng': deliveryLng,
          'services': services,
        }),
      ),
      'Failed to work out the delivery fee',
    );
    return (body['quote'] as Map?)?.cast<String, dynamic>() ?? {};
  }
}

class ApiException implements Exception {
  ApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  /// The login token is missing, expired or no longer valid.
  bool get isAuthError => statusCode == 401;

  @override
  String toString() => message;
}
