import 'dart:async';
import 'dart:io' show Platform;

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import 'api_service.dart';

/// Phone push notifications through Firebase Cloud Messaging.
///
/// The server sends a push for every bell notification (new order, payment,
/// order step, review, chat message, deal answer), so it shows up even when
/// the app is closed. Tapping it opens the app on the right tab.
///
/// Push only turns on when Firebase is set up (android/app/google-services.json).
/// Without it [start] quietly does nothing and the in-app bell still works.
class PushService {
  static String? _email;
  static String? _token;
  static final List<StreamSubscription> _subs = [];

  static bool get _supported => !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  /// Turns push on for [email] on this device.
  /// [onOpen] runs when the user taps a push (target = 'orders' / 'chat').
  /// [onForegroundMessage] runs when a push arrives while the app is open
  /// (Android doesn't show it then, so refresh the bell instead).
  static Future<void> start({
    required String email,
    required void Function(String target, String? notificationId) onOpen,
    required VoidCallback onForegroundMessage,
  }) async {
    if (!_supported || email.isEmpty) return;
    await _cancelListeners();
    try {
      if (Firebase.apps.isEmpty) await Firebase.initializeApp();
    } catch (e) {
      debugPrint('Push notifications off (Firebase not set up): $e');
      return;
    }

    try {
      final messaging = FirebaseMessaging.instance;
      // Android 13+ and iOS show a "Allow notifications?" prompt the first time.
      await messaging.requestPermission();
      _email = email;

      // Classic FCM registration tokens: the backend sends to these with
      // firebase-admin's sendEachForMulticast. (firebase_messaging 17 adds a
      // newer register()/onRegistered flow based on installation IDs; kept on
      // the token API so the backend's sending code stays the standard one.)
      // ignore: deprecated_member_use
      final token = await messaging.getToken();
      if (token != null) await _register(token);
      // ignore: deprecated_member_use
      _subs.add(messaging.onTokenRefresh.listen(_register));

      _subs.add(FirebaseMessaging.onMessage.listen((_) => onForegroundMessage()));
      void open(RemoteMessage m) =>
          onOpen((m.data['target'] ?? '').toString(), m.data['notificationId']?.toString());
      _subs.add(FirebaseMessaging.onMessageOpenedApp.listen(open));
      // The app was closed and opened by tapping a push.
      final initial = await messaging.getInitialMessage();
      if (initial != null) open(initial);
    } catch (e) {
      debugPrint('Push notifications could not start: $e');
    }
  }

  static Future<void> _register(String token) async {
    _token = token;
    final email = _email;
    if (email == null) return;
    try {
      await ApiService.savePushToken(email, token);
    } catch (e) {
      debugPrint('Could not register for push: $e');
    }
  }

  /// Sign-out: this device stops getting the user's pushes.
  static Future<void> stop() async {
    await _cancelListeners();
    final email = _email;
    final token = _token;
    _email = null;
    _token = null;
    if (email == null || token == null) return;
    try {
      await ApiService.removePushToken(email, token);
    } catch (_) {}
    try {
      // ignore: deprecated_member_use
      await FirebaseMessaging.instance.deleteToken();
    } catch (_) {}
  }

  static Future<void> _cancelListeners() async {
    for (final s in _subs) {
      await s.cancel();
    }
    _subs.clear();
  }
}
