import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'services/api_service.dart';
import 'widgets/center_notice.dart';
import 'l10n/app_lang.dart';
import 'widgets/password_strength.dart';

const _green = Color(0xFF059669);
const _ink = Color(0xFF0F172A);
const _muted = Color(0xFF64748B);

/// Forgot password in two steps, verified by SMS (Firebase Phone Auth):
///   1. enter the account's phone number -> Firebase texts a 6-digit code;
///   2. enter the code + a new password. The app proves the phone number to
///      the backend with the Firebase ID token, and the backend sets the
///      new password.
/// Pops with the reset response ({ user, token }) so the user is logged in.
class ForgotPasswordScreen extends StatefulWidget {
  final String initialIdentifier;

  const ForgotPasswordScreen({super.key, this.initialIdentifier = ''});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  late final TextEditingController _identifier;
  final _code = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();

  bool _codeSent = false;
  bool _busy = false;
  bool _obscure = true;
  String? _sentTo;
  int _resendIn = 0;
  Timer? _timer;

  String? _verificationId;
  int? _resendToken;
  PhoneAuthCredential? _autoCredential; // Android can read the SMS itself

  @override
  void initState() {
    super.initState();
    final initial = widget.initialIdentifier;
    _identifier = TextEditingController(text: initial.contains('@') ? '' : initial);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _identifier.dispose();
    _code.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  void _error(String message) =>
      showCenterNotice(context, SnackBar(content: Text(tr(message)), backgroundColor: Colors.red));

  void _startResendTimer() {
    _timer?.cancel();
    setState(() => _resendIn = 60);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => _resendIn--);
      if (_resendIn <= 0) t.cancel();
    });
  }

  String _firebaseMessage(FirebaseAuthException e) {
    switch (e.code) {
      case 'invalid-verification-code':
        return 'The code is wrong. Check the SMS and try again.';
      case 'session-expired':
      case 'code-expired':
        return 'The code has expired. Ask for a new code.';
      case 'invalid-phone-number':
        return 'That phone number is not valid.';
      case 'too-many-requests':
        return 'Too many attempts from this device. Please try again later.';
      case 'quota-exceeded':
        return 'SMS limit reached for today. Please try again later.';
      case 'operation-not-allowed':
        return 'SMS sign-in is turned off in Firebase (Authentication → Sign-in method → Phone).';
      case 'app-not-authorized':
      case 'missing-client-identifier':
        return 'This app build is not registered in Firebase. Add its SHA fingerprints in the Firebase console.';
      case 'network-request-failed':
        return 'No internet connection.';
      default:
        return e.message ?? trf('Phone verification failed ({0}).', [e.code]);
    }
  }

  Future<void> _sendCode() async {
    final id = _identifier.text.trim();
    if (id.isEmpty) return _error('Enter the phone number of your account.');
    if (id.contains('@')) return _error('Enter your phone number, not your email.');
    setState(() => _busy = true);
    try {
      final phone = await ApiService.checkResetPhone(id);
      if (Firebase.apps.isEmpty) await Firebase.initializeApp();
      await FirebaseAuth.instance.verifyPhoneNumber(
        phoneNumber: phone,
        forceResendingToken: _resendToken,
        timeout: const Duration(seconds: 60),
        verificationCompleted: (credential) {
          if (!mounted) return;
          setState(() {
            _autoCredential = credential;
            if (credential.smsCode != null) _code.text = credential.smsCode!;
          });
        },
        verificationFailed: (e) {
          if (!mounted) return;
          setState(() => _busy = false);
          _error(_firebaseMessage(e));
        },
        codeSent: (verificationId, resendToken) {
          if (!mounted) return;
          setState(() {
            _verificationId = verificationId;
            _resendToken = resendToken;
            _autoCredential = null;
            _codeSent = true;
            _sentTo = phone;
            _busy = false;
          });
          _startResendTimer();
          showCenterNotice(
            context,
            SnackBar(content: Text(trf('A 6-digit code has been sent by SMS to {0}.', [phone])), backgroundColor: _green),
          );
        },
        codeAutoRetrievalTimeout: (verificationId) => _verificationId = verificationId,
      );
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      _error(_firebaseMessage(e));
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      _error(e is ApiException ? e.message : 'Could not send the code. Please try again.');
    }
  }

  Future<void> _reset() async {
    final code = _code.text.trim();
    if (_autoCredential == null && !RegExp(r'^\d{6}$').hasMatch(code)) {
      return _error('Enter the 6-digit code from the SMS.');
    }
    final weak = PasswordPolicy.problem(_password.text, phone: _identifier.text.trim());
    if (weak != null) return _error(weak);
    if (_password.text != _confirm.text) return _error('The two passwords do not match.');
    if (_verificationId == null && _autoCredential == null) return _error('Ask for a code first.');
    setState(() => _busy = true);
    final auth = FirebaseAuth.instance;
    try {
      final credential = _autoCredential ??
          PhoneAuthProvider.credential(verificationId: _verificationId!, smsCode: code);
      final signedIn = await auth.signInWithCredential(credential);
      final idToken = await signedIn.user?.getIdToken();
      if (idToken == null) throw FirebaseAuthException(code: 'no-token', message: tr('Phone verification failed.'));

      final res = await ApiService.resetPasswordWithPhone(idToken: idToken, newPassword: _password.text);
      await auth.signOut(); // Firebase is only used to prove the phone number
      if (!mounted) return;
      showCenterNotice(
        context,
        SnackBar(content: Text(tr((res['message'] ?? 'Password changed.').toString())), backgroundColor: _green),
      );
      Navigator.pop(context, res);
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      _error(_firebaseMessage(e));
    } catch (e) {
      await auth.signOut();
      if (!mounted) return;
      setState(() => _busy = false);
      _error(e is ApiException ? e.message : 'Could not reset the password. Please try again.');
    }
  }

  InputDecoration _dec(String label, IconData icon, {String? hint, Widget? suffix}) => InputDecoration(
        labelText: label,
        hintText: hint,
        prefixIcon: Icon(icon, size: 18),
        suffixIcon: suffix,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: _ink,
        elevation: 0,
        title: Text(tr('Reset Password'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        actions: const [Padding(padding: EdgeInsets.only(right: 12), child: Center(child: LanguageToggle()))],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            const Icon(LucideIcons.keyRound, size: 44, color: _green),
            const SizedBox(height: 12),
            Text(
              tr(_codeSent ? 'Check your SMS' : 'Forgot your password?'),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: _ink),
            ),
            const SizedBox(height: 6),
            Text(
              tr(_codeSent
                  ? trf('We sent a 6-digit code by SMS to {0}. ' 'Enter it below with your new password.', [_sentTo ?? tr('your phone')])
                  : 'Enter the phone number of your account. We will send you a 6-digit code by SMS.'),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, color: _muted, height: 1.4),
            ),
            const SizedBox(height: 24),
            TextField(
              controller: _identifier,
              enabled: !_codeSent && !_busy,
              keyboardType: TextInputType.phone,
              decoration: _dec('Phone number', LucideIcons.phone, hint: 'e.g. 0123456789'),
            ),
            if (!_codeSent) ...[
              const SizedBox(height: 20),
              _primaryButton('Send Code', _sendCode),
            ] else ...[
              const SizedBox(height: 16),
              TextField(
                controller: _code,
                enabled: !_busy,
                keyboardType: TextInputType.number,
                maxLength: 6,
                style: const TextStyle(fontSize: 20, letterSpacing: 8, fontWeight: FontWeight.bold),
                decoration: _dec('6-digit code', LucideIcons.messageSquare),
              ),
              const SizedBox(height: 4),
              TextField(
                controller: _password,
                enabled: !_busy,
                obscureText: _obscure,
                autocorrect: false,
                enableSuggestions: false,
                decoration: _dec(
                  'New password',
                  LucideIcons.lock,
                  hint: 'At least 8 characters, A-z, 0-9 and a symbol',
                  suffix: IconButton(
                    icon: Icon(_obscure ? LucideIcons.eyeOff : LucideIcons.eye, size: 18),
                    onPressed: () => setState(() => _obscure = !_obscure),
                  ),
                ),
              ),
              PasswordChecklist(controller: _password, phone: _identifier.text.trim()),
              const SizedBox(height: 12),
              TextField(
                controller: _confirm,
                enabled: !_busy,
                obscureText: _obscure,
                decoration: _dec('Confirm new password', LucideIcons.lock),
              ),
              const SizedBox(height: 20),
              _primaryButton('Reset Password', _reset),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  TextButton(
                    onPressed: _busy || _resendIn > 0 ? null : _sendCode,
                    child: Text(tr(_resendIn > 0 ? trf('Resend code in {0}s', [_resendIn]) : 'Resend code'),
                        style: const TextStyle(fontWeight: FontWeight.bold)),
                  ),
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => setState(() {
                              _codeSent = false;
                              _code.clear();
                              _verificationId = null;
                              _resendToken = null;
                              _autoCredential = null;
                            }),
                    child: Text(tr('Use another number'), style: TextStyle(color: _muted)),
                  ),
                ],
              ),
              Text(
                tr('Changing your password signs you out on your other devices.'),
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11, color: Colors.grey),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _primaryButton(String label, VoidCallback onPressed) => SizedBox(
        height: 48,
        child: ElevatedButton(
          onPressed: _busy ? null : onPressed,
          style: ElevatedButton.styleFrom(
            backgroundColor: _green,
            foregroundColor: Colors.white,
            elevation: 0,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
          child: _busy
              ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
              : Text(tr(label), style: const TextStyle(fontWeight: FontWeight.bold)),
        ),
      );
}
