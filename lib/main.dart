import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'login_screen.dart';
import 'widgets/center_notice.dart';

void main() {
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
      home: const LoginScreen(),
    );
  }
}
