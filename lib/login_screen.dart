import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'registration_screen.dart';
import 'services/api_service.dart';
import 'farmer_screen.dart';
import 'forgot_password_screen.dart';
import 'services/session.dart';
import 'widgets/center_notice.dart';
import 'l10n/app_lang.dart';

/// Opens the main screen for a logged-in [user] (login response shape) and
/// clears everything behind it.
void openHomeFor(BuildContext context, Map<String, dynamic> user) {
  final name = (user['name'] as String?)?.trim();
  final email = (user['email'] as String?)?.trim() ?? '';
  final division = (user['division'] as String?)?.trim() ?? '';
  final idNumber = (user['idNumber'] as String?)?.trim() ?? '';
  final verificationCode = idNumber.isEmpty
      ? ''
      : (user['verificationType'] == 'ssm' ? trf('SSM Reg: {0}', [idNumber]) : 'MY-IC: $idNumber');
  Navigator.of(context).pushAndRemoveUntil(
    MaterialPageRoute(
      builder: (context) => FarmerScreen(
        accountType: user['accountType'] as String?,
        userName: name,
        userEmail: email,
        userLoc: division.isEmpty ? null : '$division Division',
        verificationCode: verificationCode.isEmpty ? null : verificationCode,
      ),
    ),
    (route) => false,
  );
}

/// Opens the Marketplace (Browse Crops) for a guest who hasn't logged in,
/// clearing everything behind it. Ordering, chat, orders and the profile ask
/// the guest to log in or register first.
void openGuestHome(BuildContext context) {
  Navigator.of(context).pushAndRemoveUntil(
    MaterialPageRoute(builder: (_) => const FarmerScreen()),
    (route) => false,
  );
}

/// First screen: goes straight into the app when a saved login ("Keep me
/// logged in") is still valid, otherwise opens the Marketplace as a guest.
class StartupScreen extends StatefulWidget {
  const StartupScreen({super.key});

  @override
  State<StartupScreen> createState() => _StartupScreenState();
}

class _StartupScreenState extends State<StartupScreen> {
  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    final saved = await Session.restore();
    if (!mounted) return;
    // Not logged in: let them browse crops first; they log in when needed.
    if (saved == null) return openGuestHome(context);
    try {
      final user = await ApiService.getMe();
      await Session.updateUser(user);
      if (!mounted) return;
      openHomeFor(context, user);
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.isAuthError) {
        await Session.end(); // expired or signed out elsewhere
        if (!mounted) return;
        _toLogin(message: tr('Your session has ended. Please log in again.'));
      } else {
        // Server not reachable right now: open with the saved details; the
        // screens retry and a 401 later still logs out.
        openHomeFor(context, saved.user);
      }
    }
  }

  void _toLogin({String? message}) {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => LoginScreen(notice: message)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(LucideIcons.sprout, size: 48, color: Color(0xFF059669)),
            SizedBox(height: 12),
            Text(tr('SwkHarvest'), style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
            SizedBox(height: 20),
            SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF059669))),
          ],
        ),
      ),
    );
  }
}

class LoginScreen extends StatefulWidget {
  /// Shown once when the screen opens, e.g. "Your session has ended".
  final String? notice;

  const LoginScreen({super.key, this.notice});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;
  bool _isLoading = false;
  bool _rememberMe = true;

  @override
  void initState() {
    super.initState();
    final notice = widget.notice;
    if (notice != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) showCenterNotice(context, SnackBar(content: Text(tr(notice)), backgroundColor: const Color(0xFFB45309)));
      });
    }
  }

  static const _fieldTextStyle = TextStyle(fontSize: 16, color: Color(0xFF0F172A));

  /// Borderless, rounded grey field whose label sits where a hint would and
  /// floats to the top of the field (turning green) once it is focused or filled.
  InputDecoration _fieldDecoration(String label, {Widget? suffixIcon}) {
    const noBorder = UnderlineInputBorder(
      borderRadius: BorderRadius.all(Radius.circular(14)),
      borderSide: BorderSide.none,
    );
    return InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(fontSize: 16, color: Color(0xFF8E8E93)),
      floatingLabelStyle: WidgetStateTextStyle.resolveWith((states) => TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: states.contains(WidgetState.error)
                ? Colors.red
                : states.contains(WidgetState.focused)
                    ? const Color(0xFF059669)
                    : const Color(0xFF8E8E93),
          )),
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: const Color(0xFFEBEBEF),
      contentPadding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
      border: noBorder,
      enabledBorder: noBorder,
      focusedBorder: noBorder,
      errorBorder: noBorder,
      focusedErrorBorder: noBorder,
    );
  }

  Future<void> _handleLogin() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    Map<String, dynamic> result;
    try {
      result = await ApiService.login(
        _emailController.text.trim(),
        _passwordController.text,
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      _showErrorDialog(e.message);
      return;
    } catch (_) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      _showErrorDialog('Something went wrong. Please try again.');
      return;
    }

    if (!mounted) return;
    setState(() => _isLoading = false);

    final user = (result['user'] as Map?)?.cast<String, dynamic>() ?? {};
    final token = (result['token'] ?? '').toString();
    final name = (user['name'] as String?)?.trim();
    final email = (user['email'] as String?)?.trim() ?? '';
    if (token.isEmpty) {
      _showErrorDialog('The server did not return a login token. Please update the backend and try again.');
      return;
    }
    await Session.start(token: token, user: user, remember: _rememberMe);
    if (!mounted) return;

    showCenterNotice(context,
      SnackBar(
        content: Row(
          children: [
            const Icon(LucideIcons.checkCircle2, color: Colors.green, size: 20),
            const SizedBox(width: 8),
            Expanded(child: Text(trf('Welcome back, {0}!', [name ?? email]))),
          ],
        ),
        backgroundColor: const Color(0xFF0F172A), // Slate-900
        behavior: SnackBarBehavior.floating,
      ),
    );

    openHomeFor(context, user);
  }

  Future<void> _openForgotPassword() async {
    final result = await Navigator.push<Map<String, dynamic>>(
      context,
      MaterialPageRoute(
        builder: (_) => ForgotPasswordScreen(initialIdentifier: _emailController.text.trim()),
      ),
    );
    // After a reset the user is logged in straight away.
    if (result == null || !mounted) return;
    final token = (result['token'] ?? '').toString();
    final user = (result['user'] as Map?)?.cast<String, dynamic>() ?? {};
    if (token.isEmpty || user.isEmpty) return;
    await Session.start(token: token, user: user, remember: _rememberMe);
    if (!mounted) return;
    openHomeFor(context, user);
  }

  void _showErrorDialog(String message) {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Row(
            children: [
              Icon(LucideIcons.alertCircle, color: Colors.red),
              SizedBox(width: 8),
              Text(tr('Login Failed')),
            ],
          ),
          content: Text(tr(message)),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(
                tr('Try Again'),
                style: TextStyle(
                  color: Color(0xFF059669),
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      backgroundColor: theme.colorScheme.surface,
      // ENG | 中文 switch, top right (requirements Part D #7).
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        // A back arrow when opened from the guest Marketplace.
        automaticallyImplyLeading: true,
        actions: const [Padding(padding: EdgeInsets.only(right: 12), child: Center(child: LanguageToggle()))],
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24.0),
          child: Container(
            constraints: const BoxConstraints(maxWidth: 400),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFFE2E8F0)), // Slate-200
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Header section
                Padding(
                  padding: const EdgeInsets.only(top: 32.0, bottom: 16.0),
                  child: Column(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFFECFDF5), // Emerald-50
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(LucideIcons.sprout, color: Color(0xFF047857), size: 14),
                            SizedBox(width: 6),
                            Text(
                              tr('Sarawak AgroNet Sourcing'),
                              style: TextStyle(
                                color: Color(0xFF047857),
                                fontWeight: FontWeight.bold,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        tr('Sign In'),
                        style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF1E293B), // Slate-800
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        tr('Access your SwkHarvest portal account'),
                        style: TextStyle(color: Colors.grey, fontSize: 12),
                      ),
                    ],
                  ),
                ),

                // Form section
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 16.0),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        TextFormField(
                          controller: _emailController,
                          keyboardType: TextInputType.emailAddress,
                          style: _fieldTextStyle,
                          decoration: _fieldDecoration('Mobile Number or Email'),
                          validator: (value) {
                            final input = value?.trim() ?? '';
                            if (input.contains('@')) return null;
                            // Phone: 8-10 digits after +60, leading 0 optional.
                            final digits = input
                                .replaceAll(RegExp(r'\D'), '')
                                .replaceFirst(RegExp(r'^60'), '')
                                .replaceFirst(RegExp(r'^0+'), '');
                            if (RegExp(r'^[1-9]\d{7,9}$').hasMatch(digits)) return null;
                            return 'Enter a valid email or phone number';
                          },
                        ),
                        const SizedBox(height: 16),
                        TextFormField(
                          controller: _passwordController,
                          obscureText: _obscurePassword,
                          style: _fieldTextStyle,
                          decoration: _fieldDecoration(
                            'Password',
                            suffixIcon: IconButton(
                              icon: Icon(
                                _obscurePassword ? LucideIcons.eyeOff : LucideIcons.eye,
                                size: 22,
                                color: const Color(0xFF9CA3AF),
                              ),
                              onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                            ),
                          ),
                          validator: (value) {
                            if (value == null || value.length < 6) {
                              return 'Password must be at least 6 characters';
                            }
                            return null;
                          },
                        ),
                        Row(
                          children: [
                            SizedBox(
                              width: 32,
                              height: 32,
                              child: Checkbox(
                                value: _rememberMe,
                                activeColor: const Color(0xFF059669),
                                onChanged: (v) => setState(() => _rememberMe = v ?? true),
                              ),
                            ),
                            GestureDetector(
                              onTap: () => setState(() => _rememberMe = !_rememberMe),
                              child: Text(
                                tr('Keep me logged in'),
                                style: TextStyle(fontSize: 12, color: Color(0xFF334155), fontWeight: FontWeight.w600),
                              ),
                            ),
                            const Spacer(),
                            TextButton(
                              onPressed: _isLoading ? null : _openForgotPassword,
                              child: Text(
                                tr('Forgot password?'),
                                style: TextStyle(
                                  color: Color(0xFF059669),
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 24),
                        SizedBox(
                          width: double.infinity,
                          height: 48,
                          child: ElevatedButton(
                            onPressed: _isLoading ? null : _handleLogin,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF059669),
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                              elevation: 0,
                            ),
                            child: _isLoading
                                ? const SizedBox(
                                    height: 20,
                                    width: 20,
                                    child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                                  )
                                : Text(
                                    tr('Sign In'),
                                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                                  ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                // Back to (or straight into) the Marketplace without logging in.
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: TextButton.icon(
                    onPressed: () {
                      final nav = Navigator.of(context);
                      if (nav.canPop()) {
                        nav.popUntil((route) => route.isFirst);
                      } else {
                        openGuestHome(context);
                      }
                    },
                    icon: const Icon(LucideIcons.sprout, size: 16, color: Color(0xFF059669)),
                    label: Text(
                      tr('Browse crops without logging in'),
                      style: const TextStyle(color: Color(0xFF059669), fontWeight: FontWeight.w600, fontSize: 13),
                    ),
                  ),
                ),

                // Register Navigation footer
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 20),
                  decoration: const BoxDecoration(
                    color: Color(0xFFF1F5F9), // Slate-100
                    borderRadius: BorderRadius.only(
                      bottomLeft: Radius.circular(20),
                      bottomRight: Radius.circular(20),
                    ),
                  ),
                  child: Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(tr("Don't have an account?"), style: TextStyle(color: Colors.grey, fontSize: 13)),
                      TextButton(
                        onPressed: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(builder: (context) => const RegistrationScreen()),
                          );
                        },
                        child: Text(
                          tr('Register here'),
                          style: TextStyle(color: Color(0xFF059669), fontWeight: FontWeight.bold),
                        ),
                      ),
                  // ElevatedButton(
                  //   onPressed: () async {
                  //     try {
                  //       final result = await ApiService.testConnection();

                  //       print(result);
                  //     } catch (e) {
                  //       print('API Error: $e');
                  //     }
                  //   },
                  //   child: const Text('Test API Connection'),
                  // ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
