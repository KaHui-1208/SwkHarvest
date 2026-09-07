import 'package:flutter/material.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'registration_screen.dart';
// import 'buyer_screen.dart';
import 'services/api_service.dart';
import 'farmer_screen.dart';

// Shared User Store to persist registered options between registration and login screens in Flutter
class UserStore {
  static final List<Map<String, String>> users = [
    {
      'email': 'farmer@swkharvest.com',
      'role': 'farmer',
      'accountType': 'personal',
      'name': 'Ethan',
      'location': 'Bario / Limbang Division',
      'verificationCode': 'MY-IC: 750412-13-5891',
    },
    {
      'email': 'personal@swkharvest.com',
      'role': 'farmer',
      'accountType': 'personal',
      'name': 'Ethan',
      'location': 'Bario / Limbang Division',
      'verificationCode': 'MY-IC: 750412-13-5891',
    },
    {
      'email': 'business@swkharvest.com',
      'role': 'farmer',
      'accountType': 'business',
      'name': 'ProRestaurantXXX',
      'location': 'Kuching Commercial Hub',
      'verificationCode': 'SSM Reg: 202401009876 (1543210-X)',
    },
    {
      'email': 'partner@swkharvest.com',
      'role': 'partner',
      'accountType': 'business',
      'name': 'Evelyn Wong',
      'location': 'Kuching Division',
      'verificationCode': 'SSM Reg: 202301001234',
    },
  ];
}

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;
  bool _isLoading = false;
  String _selectedRole = 'personal'; // 'personal' or 'business'

  void _handleLogin() {
    if (_formKey.currentState!.validate()) {
      setState(() => _isLoading = true);
      
      // Simulate login delay
      Future.delayed(const Duration(milliseconds: 1200), () {
        setState(() => _isLoading = false);

        final email = _emailController.text.trim();
        
        // Match user with UserStore database if previously registered
        final matchedUser = UserStore.users.firstWhere(
          (u) => u['email']!.toLowerCase() == email.toLowerCase(),
          orElse: () => <String, String>{},
        );

        String accountType;
        String profileName;
        String userLocation;
        String verificationCode;
        String userEmail = email.isNotEmpty ? email : (_selectedRole == 'business' ? 'business@swkharvest.com' : 'personal@swkharvest.com');

        if (matchedUser.isNotEmpty) {
          accountType = matchedUser['accountType'] ?? _selectedRole;
          profileName = matchedUser['name'] ?? (_selectedRole == 'business' ? 'ProRestaurantXXX' : 'Ethan');
          userLocation = matchedUser['location'] ?? (accountType == 'business' ? 'Kuching Commercial Hub' : 'Bario / Limbang Division');
          verificationCode = matchedUser['verificationCode'] ?? (accountType == 'business' ? 'SSM Reg: 202401009876 (1543210-X)' : 'MY-IC: 750412-13-5891');
          if (matchedUser['email'] != null && matchedUser['email']!.isNotEmpty) {
            userEmail = matchedUser['email']!;
          }
        } else {
          // New/manual email entered by user -> use currently selected role
          accountType = _selectedRole;
          if (_selectedRole == 'business') {
            profileName = 'ProRestaurantXXX';
            userLocation = 'Kuching Commercial Hub';
            verificationCode = 'SSM Reg: 202401009876 (1543210-X)';
          } else {
            profileName = 'Ethan';
            userLocation = 'Bario / Limbang Division';
            verificationCode = 'MY-IC: 750412-13-5891';
          }
        }

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(LucideIcons.checkCircle2, color: Colors.green, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text('Welcome back, $profileName!'),
                ),
              ],
            ),
            backgroundColor: const Color(0xFF0F172A), // Slate-900
            behavior: SnackBarBehavior.floating,
          ),
        );

        // Direct user to FarmerScreen passing personal or business profile parameters
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (context) => FarmerScreen(
              accountType: accountType,
              userName: profileName,
              userEmail: userEmail,
              userLoc: userLocation,
              verificationCode: verificationCode,
            ),
          ),
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      backgroundColor: theme.colorScheme.background,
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
                          children: const [
                            Icon(LucideIcons.sprout, color: Color(0xFF047857), size: 14),
                            SizedBox(width: 6),
                            Text(
                              'Sarawak AgroNet Sourcing',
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
                      const Text(
                        'Sign In',
                        style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF1E293B), // Slate-800
                        ),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Access your SwkHarvest portal account',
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
                        // Account Role Selector Segment (Personal vs Business)
                        const Text(
                          'LOGIN ROLE',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: Colors.grey,
                            letterSpacing: 1.1,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Container(
                          margin: const EdgeInsets.only(bottom: 16),
                          padding: const EdgeInsets.all(3),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF1F5F9),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(8),
                                  onTap: () {
                                    setState(() {
                                      _selectedRole = 'personal';
                                    });
                                  },
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 150),
                                    padding: const EdgeInsets.symmetric(vertical: 8),
                                    decoration: BoxDecoration(
                                      color: _selectedRole == 'personal' ? Colors.white : Colors.transparent,
                                      borderRadius: BorderRadius.circular(8),
                                      boxShadow: _selectedRole == 'personal'
                                          ? [
                                              BoxShadow(
                                                color: Colors.black.withOpacity(0.05),
                                                blurRadius: 3,
                                                offset: const Offset(0, 1),
                                              )
                                            ]
                                          : [],
                                    ),
                                    child: Row(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        Icon(
                                          LucideIcons.user,
                                          size: 14,
                                          color: _selectedRole == 'personal' ? const Color(0xFF059669) : const Color(0xFF64748B),
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          'Personal Role',
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: _selectedRole == 'personal' ? FontWeight.bold : FontWeight.w600,
                                            color: _selectedRole == 'personal' ? const Color(0xFF059669) : const Color(0xFF64748B),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              Expanded(
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(8),
                                  onTap: () {
                                    setState(() {
                                      _selectedRole = 'business';
                                    });
                                  },
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 150),
                                    padding: const EdgeInsets.symmetric(vertical: 8),
                                    decoration: BoxDecoration(
                                      color: _selectedRole == 'business' ? Colors.white : Colors.transparent,
                                      borderRadius: BorderRadius.circular(8),
                                      boxShadow: _selectedRole == 'business'
                                          ? [
                                              BoxShadow(
                                                color: Colors.black.withOpacity(0.05),
                                                blurRadius: 3,
                                                offset: const Offset(0, 1),
                                              )
                                            ]
                                          : [],
                                    ),
                                    child: Row(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        Icon(
                                          LucideIcons.building2,
                                          size: 14,
                                          color: _selectedRole == 'business' ? const Color(0xFF059669) : const Color(0xFF64748B),
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          'Business Role',
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: _selectedRole == 'business' ? FontWeight.bold : FontWeight.w600,
                                            color: _selectedRole == 'business' ? const Color(0xFF059669) : const Color(0xFF64748B),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),

                        const Text(
                          'EMAIL ADDRESS',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: Colors.grey,
                            letterSpacing: 1.1,
                          ),
                        ),
                        const SizedBox(height: 6),
                        TextFormField(
                          controller: _emailController,
                          keyboardType: TextInputType.emailAddress,
                          decoration: InputDecoration(
                            hintText: 'name@example.com',
                            prefixIcon: const Icon(LucideIcons.mail, size: 18),
                            filled: true,
                            fillColor: const Color(0xFFF8FAFC),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                            ),
                          ),
                          validator: (value) {
                            if (value == null || !value.contains('@')) {
                              return 'Enter a valid email address';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 20),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'PASSWORD',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: Colors.grey,
                                letterSpacing: 1.1,
                              ),
                            ),
                            TextButton(
                              onPressed: () {},
                              style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: Size.zero),
                              child: const Text(
                                'Forgot?',
                                style: TextStyle(
                                  color: Color(0xFF059669),
                                  fontWeight: FontWeight.bold,
                                  fontSize: 11,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        TextFormField(
                          controller: _passwordController,
                          obscureText: _obscurePassword,
                          decoration: InputDecoration(
                            hintText: '••••••••',
                            prefixIcon: const Icon(LucideIcons.lock, size: 18),
                            suffixIcon: IconButton(
                              icon: Icon(
                                _obscurePassword ? LucideIcons.eye : LucideIcons.eyeOff,
                                size: 18,
                              ),
                              onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                            ),
                            filled: true,
                            fillColor: const Color(0xFFF8FAFC),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                            ),
                          ),
                          validator: (value) {
                            if (value == null || value.length < 6) {
                              return 'Password must be at least 6 characters';
                            }
                            return null;
                          },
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
                                : const Text(
                                    'Secure Sign In',
                                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                                  ),
                          ),
                        ),
                      ],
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
                      const Text("Don't have an account?", style: TextStyle(color: Colors.grey, fontSize: 13)),
                      TextButton(
                        onPressed: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(builder: (context) => const RegistrationScreen()),
                          );
                        },
                        child: const Text(
                          'Register here',
                          style: TextStyle(color: Color(0xFF059669), fontWeight: FontWeight.bold),
                        ),
                      ),
                  ElevatedButton(
                    onPressed: () async {
                      try {
                        final result = await ApiService.testConnection();

                        print(result);
                      } catch (e) {
                        print('API Error: $e');
                      }
                    },
                    child: const Text('Test API Connection'),
                  ),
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
