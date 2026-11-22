import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'api_service.dart';

/// The logged-in user's session: the login token plus the user details from
/// the login response.
///
/// With "Keep me logged in" the session is saved in the phone's secure
/// storage (Android Keystore / iOS Keychain), so opening the app goes
/// straight in. Otherwise it only lives in memory until the app closes.
class Session {
  static const _storage = FlutterSecureStorage();
  static const _tokenKey = 'swk_token';
  static const _userKey = 'swk_user';

  /// Starts a session after login / password reset.
  static Future<void> start({
    required String token,
    required Map<String, dynamic> user,
    required bool remember,
  }) async {
    ApiService.authToken = token;
    try {
      if (remember) {
        await _storage.write(key: _tokenKey, value: token);
        await _storage.write(key: _userKey, value: jsonEncode(user));
      } else {
        await _clearStorage();
      }
    } catch (e) {
      debugPrint('Could not save the login: $e');
    }
  }

  /// The saved session, or null. Also puts the token back into [ApiService].
  static Future<({String token, Map<String, dynamic> user})?> restore() async {
    try {
      final token = await _storage.read(key: _tokenKey);
      final userJson = await _storage.read(key: _userKey);
      if (token == null || token.isEmpty || userJson == null) return null;
      final user = (jsonDecode(userJson) as Map).cast<String, dynamic>();
      ApiService.authToken = token;
      return (token: token, user: user);
    } catch (e) {
      debugPrint('Could not read the saved login: $e');
      return null;
    }
  }

  /// Keeps the saved user details up to date (e.g. after /auth/me).
  static Future<void> updateUser(Map<String, dynamic> user) async {
    try {
      if (await _storage.containsKey(key: _tokenKey)) {
        await _storage.write(key: _userKey, value: jsonEncode(user));
      }
    } catch (_) {}
  }

  /// Sign-out or expired session.
  static Future<void> end() async {
    ApiService.authToken = null;
    await _clearStorage();
  }

  static Future<void> _clearStorage() async {
    try {
      await _storage.delete(key: _tokenKey);
      await _storage.delete(key: _userKey);
    } catch (_) {}
  }
}
