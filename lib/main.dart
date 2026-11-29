import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'l10n/app_lang.dart';
import 'login_screen.dart';
import 'services/api_service.dart';
import 'services/chat_translator.dart';
import 'services/session.dart';
import 'widgets/center_notice.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // ENG | 中文: use the language the user picked last time.
  await AppLang.load();
  await ChatTranslator.load();

  // A request said the login is no longer valid (expired after 30 days, or
  // the password was reset on another device): back to the login screen.
  var handlingExpiry = false;
  ApiService.onSessionExpired = () async {
    if (handlingExpiry) return;
    handlingExpiry = true;
    await Session.end();
    appNavigatorKey.currentState?.pushAndRemoveUntil(
      MaterialPageRoute(
        builder: (_) => LoginScreen(notice: tr('Your session has ended. Please log in again.')),
      ),
      (route) => false,
    );
    handlingExpiry = false;
  };
  runApp(const SwkHarvestApp());
}

class SwkHarvestApp extends StatelessWidget {
  const SwkHarvestApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SwkHarvest',
      debugShowCheckedModeBanner: false,
      // Lets pop-up notices (showCenterNotice) appear in the centre of the screen.
      navigatorKey: appNavigatorKey,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF059669), // Emerald-600
          primary: const Color(0xFF059669),
          secondary: const Color(0xFF0D9488), // Teal-600
          surface: Colors.white,
        ),
        scaffoldBackgroundColor: const Color(0xFFF8FAFC), // Slate-50
        textTheme: GoogleFonts.interTextTheme(
          Theme.of(context).textTheme,
        ),
      ),
      // A copyright line under every page (all screens, sheets and dialogs).
      builder: (context, child) => CopyrightFooter(child: child ?? const SizedBox.shrink()),
      // Goes straight in when "Keep me logged in" was ticked.
      home: const StartupScreen(),
    );
  }
}

/// Puts a thin "© year SwkHarvest. All rights reserved." bar below [child].
/// It hides while the keyboard is open so it never covers a text field.
class CopyrightFooter extends StatelessWidget {
  const CopyrightFooter({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    if (media.viewInsets.bottom > 0) return child;
    return Column(
      children: [
        // The footer takes care of the bottom safe area (gesture bar), so the
        // page above doesn't add its own padding there.
        Expanded(child: MediaQuery.removePadding(context: context, removeBottom: true, child: child)),
        Material(
          color: const Color(0xFFF1F5F9),
          child: Padding(
            padding: EdgeInsets.only(top: 4, bottom: 4 + media.padding.bottom),
            child: SizedBox(
              width: double.infinity,
              child: Text(
                trf('© {0} SwkHarvest. All rights reserved.', [DateTime.now().year]),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 9.5, color: Color(0xFF94A3B8)),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
