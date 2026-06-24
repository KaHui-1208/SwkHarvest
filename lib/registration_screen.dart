import 'package:flutter/material.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'login_screen.dart';

class RegistrationScreen extends StatefulWidget {
  const RegistrationScreen({super.key});

  @override
  State<RegistrationScreen> createState() => _RegistrationScreenState();
}

class _RegistrationScreenState extends State<RegistrationScreen> {
  int _step = 1;
  String _role = 'farmer'; // 'farmer' or 'partner'
  String _verificationType = 'ic'; // 'ic' or 'ssm'
  bool _icScanned = false;
  String? _icScanFileName;
  
  // Step 1 Controllers
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();

  // Step 2 Coordinates
  final _idController = TextEditingController();
  final _entityNameController = TextEditingController();
  String _selectedDivision = 'Kuching';
  bool _isVerifying = false;
  bool _isVerified = false;

  // Step 3 Controllers
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  String _errorMessage = '';

  final List<String> _divisions = [
    'Kuching',
    'Samarahan',
    'Serian',
    'Sri Aman',
    'Betong',
    'Sarikei',
    'Sibu',
    'Mukah',
    'Kapit',
    'Bintulu',
    'Miri',
    'Limbang'
  ];

  void _handleRoleChange(String selectedRole) {
    setState(() {
      _role = selectedRole;
      _verificationType = selectedRole == 'farmer' ? 'ic' : 'ssm';
      _idController.clear();
      _entityNameController.clear();
      _isVerified = false;
      _icScanned = false;
      _icScanFileName = null;
      _errorMessage = '';
    });
  }

  void _validateAndGoToStep2() {
    setState(() => _errorMessage = '');
    if (_nameController.text.trim().isEmpty) {
      setState(() => _errorMessage = 'Please enter your full name');
      return;
    }
    if (_emailController.text.trim().isEmpty || !_emailController.text.contains('@')) {
      setState(() => _errorMessage = 'Please enter a valid email address');
      return;
    }
    setState(() => _step = 2);
  }

  void _simulateICScan() {
    setState(() {
      _isVerifying = true;
      _errorMessage = '';
    });

    Future.delayed(const Duration(milliseconds: 1500), () {
      setState(() {
        _isVerifying = false;
        _icScanned = true;
        _icScanFileName = 'sarawak_ic_scan_950212.jpg';
        _idController.text = '950212-13-5819';
        _isVerified = true; // Auto-verify on scan!
      });
    });
  }

  void _simulateVerification() {
    if (_idController.text.trim().isEmpty) {
      setState(() {
        _errorMessage = _verificationType == 'ic'
            ? 'Please enter your 12-digit Malaysian IC'
            : 'Please enter your SSM Registration number';
      });
      return;
    }

    setState(() {
      _errorMessage = '';
      _isVerifying = true;
    });

    // Simulate elite SarawakGov secure optical OCR API hub check
    Future.delayed(const Duration(seconds: 2), () {
      setState(() {
        _isVerifying = false;
        _isVerified = true;
      });
    });
  }

  void _validateAndGoToStep3() {
    setState(() => _errorMessage = '');
    if (_verificationType == 'ic') {
      if (!_icScanned) {
        setState(() => _errorMessage = 'Please scan/upload your Malaysian IC document');
        return;
      }
      if (_idController.text.trim().isEmpty) {
        setState(() => _errorMessage = 'Please enter your Malaysian IC Number');
        return;
      }
      final cleaned = _idController.text.replaceAll(RegExp(r'[^0-9]'), '');
      if (cleaned.length != 12) {
        setState(() => _errorMessage = 'Malaysian IC format should be 12 digits');
        return;
      }
      if (!_isVerified) {
        setState(() => _errorMessage = 'Please click "Verify ID" to validate your Malaysian IC');
        return;
      }
    } else { // ssm
      if (_idController.text.trim().isEmpty) {
        setState(() => _errorMessage = 'Please enter your SSM Business Registration Number');
        return;
      }
      if (!_isVerified) {
        setState(() => _errorMessage = 'Please click "Verify ID" to validate your SSM Number');
        return;
      }
      if (_entityNameController.text.trim().isEmpty) {
        setState(() => _errorMessage = 'Please enter your Company name');
        return;
      }
    }
    setState(() => _step = 3);
  }

  void _completeRegistration() {
    setState(() => _errorMessage = '');
    if (_passwordController.text.isEmpty || _passwordController.text.length < 6) {
      setState(() => _errorMessage = 'Password must be at least 6 characters');
      return;
    }
    if (_passwordController.text != _confirmPasswordController.text) {
      setState(() => _errorMessage = 'Passwords do not match');
      return;
    }

    final name = _nameController.text.trim();
    final email = _emailController.text.trim().toLowerCase();

    // Persist registration into UserStore so user logins route back correctly
    UserStore.users.add({
      'email': email,
      'role': _role, // 'farmer' or 'partner'
      'name': name,
    });

    // Success dialog
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Row(
            children: const [
              Icon(LucideIcons.checkCircle2, color: Colors.green),
              SizedBox(width: 8),
              Text('Registration Successful!'),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Congratulations ${_nameController.text}!'),
              const SizedBox(height: 8),
              const Text('Your SwkHarvest account has been created successfully with state agricultural clearance.'),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(context).pop(); // Dismiss dialos
                Navigator.of(context).pop(); // Return to Login
              },
              child: const Text('Back to Sign In', style: TextStyle(color: Color(0xFF039669), fontWeight: FontWeight.bold)),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: const Text('Create Account', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
        centerTitle: true,
        backgroundColor: Colors.white,
        elevation: 0,
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24.0),
          child: Container(
            constraints: const BoxConstraints(maxWidth: 420),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // STEP MATRIX
                Padding(
                  padding: const EdgeInsets.only(top: 24.0, bottom: 8.0),
                  child: Column(
                    children: [
                      Text(
                        'Step $_step of 3: ${_step == 1 ? "Details" : _step == 2 ? "Verification" : "Credentials"}',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF1E293B)),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          _buildStepDot(1),
                          _buildStepLine(1),
                          _buildStepDot(2),
                          _buildStepLine(2),
                          _buildStepDot(3),
                        ],
                      ),
                    ],
                  ),
                ),

                if (_errorMessage.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 8.0),
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEF2F2),
                        border: const Border(left: BorderSide(color: Colors.red, width: 4)),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Row(
                        children: [
                          const Icon(LucideIcons.alertCircle, color: Colors.red, size: 16),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _errorMessage,
                              style: const TextStyle(color: Colors.red, fontSize: 12),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                Padding(
                  padding: const EdgeInsets.all(24.0),
                  child: Column(
                    children: [
                      if (_step == 1) _buildStep1() else if (_step == 2) _buildStep2() else _buildStep3(),
                    ],
                  ),
                ),

                // Back to login footer
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 20),
                  decoration: const BoxDecoration(
                    color: Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.only(
                      bottomLeft: Radius.circular(20),
                      bottomRight: Radius.circular(20),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Text("Already have an account?", style: TextStyle(color: Colors.grey, fontSize: 13)),
                      TextButton(
                        onPressed: () => Navigator.of(context).pop(),
                        child: const Text(
                          'Sign In here',
                          style: TextStyle(color: Color(0xFF059669), fontWeight: FontWeight.bold),
                        ),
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

  Widget _buildStepDot(int stepNum) {
    final active = _step >= stepNum;
    return Container(
      width: 12,
      height: 12,
      decoration: BoxDecoration(
        color: active ? const Color(0xFF059669) : const Color(0xFFCBD5E1),
        shape: BoxShape.circle,
      ),
    );
  }

  Widget _buildStepLine(int startStep) {
    final active = _step > startStep;
    return Container(
      width: 40,
      height: 2,
      color: active ? const Color(0xFF059669) : const Color(0xFFCBD5E1),
    );
  }

  Widget _buildStep1() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('FULL NAME', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.grey)),
        const SizedBox(height: 6),
        TextFormField(
          controller: _nameController,
          decoration: InputDecoration(
            hintText: 'e.g. Douglas Panyau',
            prefixIcon: const Icon(LucideIcons.user, size: 18),
            filled: true,
            fillColor: const Color(0xFFF8FAFC),
          ),
        ),
        const SizedBox(height: 16),
        const Text('EMAIL ADDRESS', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.grey)),
        const SizedBox(height: 6),
        TextFormField(
          controller: _emailController,
          keyboardType: TextInputType.emailAddress,
          decoration: InputDecoration(
            hintText: 'name@example.com',
            prefixIcon: const Icon(LucideIcons.mail, size: 18),
            filled: true,
            fillColor: const Color(0xFFF8FAFC),
          ),
        ),
        const SizedBox(height: 20),
        const Text('CHOOSE YOUR ROLE', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.grey)),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: GestureDetector(
                onTap: () => _handleRoleChange('farmer'),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: _role == 'farmer' ? const Color(0xFFECFDF5) : const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: _role == 'farmer' ? const Color(0xFF059669) : const Color(0xFFE2E8F0),
                      width: _role == 'farmer' ? 2 : 1,
                    ),
                  ),
                  child: Column(
                    children: [
                      Icon(LucideIcons.userCheck, color: _role == 'farmer' ? const Color(0xFF059669) : Colors.grey, size: 24),
                      const SizedBox(height: 8),
                      const Text('Local Farmer', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                      const Text('Sells crops', style: TextStyle(fontSize: 10, color: Colors.grey), textAlign: TextAlign.center),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: GestureDetector(
                onTap: () => _handleRoleChange('partner'),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: _role == 'partner' ? const Color(0xFFECFDF5) : const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: _role == 'partner' ? const Color(0xFF059669) : const Color(0xFFE2E8F0),
                      width: _role == 'partner' ? 2 : 1,
                    ),
                  ),
                  child: Column(
                    children: [
                      Icon(LucideIcons.building, color: _role == 'partner' ? const Color(0xFF059669) : Colors.grey, size: 24),
                      const SizedBox(height: 8),
                      const Text('Sourcing Partner', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12), textAlign: TextAlign.center),
                      const Text('Buys bulk', style: TextStyle(fontSize: 10, color: Colors.grey), textAlign: TextAlign.center),
                    ],
                  ),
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
            onPressed: _validateAndGoToStep2,
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF059669),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              elevation: 0,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: const [
                Text('Next Step: Verification', style: TextStyle(fontWeight: FontWeight.bold)),
                SizedBox(width: 8),
                Icon(LucideIcons.arrowRight, size: 16),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildStep2() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: const [
            Icon(LucideIcons.shieldCheck, color: Color(0xFF059669)),
            SizedBox(width: 8),
            Text('Identity & Credential Check', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
          ],
        ),
        const SizedBox(height: 8),
        const Text(
          "Choose your preferred method to verify identity on Sarawak's soil for secure trade.",
          style: TextStyle(color: Colors.grey, fontSize: 11),
        ),
        const SizedBox(height: 12),
        // Toggle selection tab
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: const Color(0xFFF1F5F9),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: [
              Expanded(
                child: GestureDetector(
                  onTap: () {
                    setState(() {
                      _verificationType = 'ic';
                      _idController.clear();
                      _isVerified = false;
                      _icScanned = false;
                      _icScanFileName = null;                      
                    });
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    decoration: BoxDecoration(
                      color: _verificationType == 'ic' ? Colors.white : Colors.transparent,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          LucideIcons.userCheck,
                          size: 14,
                          color: _verificationType == 'ic' ? const Color(0xFF059669) : Colors.grey,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'IC Verification',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: _verificationType == 'ic' ? Colors.black87 : Colors.grey,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Expanded(
                child: GestureDetector(
                  onTap: () {
                    setState(() {
                      _verificationType = 'ssm';
                      _idController.clear();
                      _isVerified = false;
                      _icScanned = false;
                      _icScanFileName = null;
                    });
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    decoration: BoxDecoration(
                      color: _verificationType == 'ssm' ? Colors.white : Colors.transparent,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          LucideIcons.building,
                          size: 14,
                          color: _verificationType == 'ssm' ? const Color(0xFF059669) : Colors.grey,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'Business (SSM)',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: _verificationType == 'ssm' ? Colors.black87 : Colors.grey,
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
        const SizedBox(height: 16),
        if (_verificationType == 'ic') ...[
          // Option A: Scan IC first
          const Text(
            'SCAN MALAYSIAN IC (MyKAD) *',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.grey),
          ),
          const SizedBox(height: 6),
          InkWell(
            onTap: _isVerifying ? null : _simulateICScan,
            borderRadius: BorderRadius.circular(10),
            child: Container(
              padding: const EdgeInsets.all(16),
              width: double.infinity,
              decoration: BoxDecoration(
                color: const Color(0xFFF1F5F9).withOpacity(0.4),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.grey.shade300, width: 1, style: BorderStyle.solid),
              ),
              child: Column(
                children: [
                  const Icon(LucideIcons.fileText, size: 28, color: Colors.grey),
                  const SizedBox(height: 8),
                  const Text(
                    'Tap to Scan Front & Back of MyKAD',
                    style: TextStyle(color: Color(0xFF059669), fontSize: 12, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Runs secure OCR checks and auto-fills fields',
                    style: TextStyle(color: Colors.grey, fontSize: 10),
                  ),
                  if (_icScanFileName != null) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(color: const Color(0xFFECFDF5), borderRadius: BorderRadius.circular(6)),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(LucideIcons.check, size: 12, color: Colors.green),
                          const SizedBox(width: 4),
                          Text(_icScanFileName!, style: const TextStyle(fontSize: 10, color: Color(0xFF047857), fontFamily: 'monospace')),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'MYKAD IC NUMBER *',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.grey),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  controller: _idController,
                  decoration: const InputDecoration(
                    hintText: 'e.g. 910213-13-5432',
                    prefixIcon: Icon(LucideIcons.user, size: 18),
                    filled: true,
                    fillColor: Color(0xFFF8FAFC),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                height: 46,
                child: OutlinedButton(
                  onPressed: _isVerifying || _isVerified ? null : _simulateVerification,
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(color: _isVerified ? Colors.green : const Color(0xFF059669)),
                    backgroundColor: _isVerified ? const Color(0xFFECFDF5) : Colors.transparent,
                  ),
                  child: Text(
                    _isVerified ? 'Verified ✓' : 'Verify ID',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: _isVerified ? Colors.green : const Color(0xFF059669),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ] else ...[
          // Option B: SSM Registration
          const Text(
            'SSM BUSINESS REGISTRATION NUMBER *',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.grey),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  controller: _idController,
                  decoration: const InputDecoration(
                    hintText: 'e.g. 202201048821',
                    prefixIcon: Icon(LucideIcons.fileText, size: 18),
                    filled: true,
                    fillColor: Color(0xFFF8FAFC),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                height: 46,
                child: OutlinedButton(
                  onPressed: _isVerifying || _isVerified ? null : _simulateVerification,
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(color: _isVerified ? Colors.green : const Color(0xFF059669)),
                    backgroundColor: _isVerified ? const Color(0xFFECFDF5) : Colors.transparent,
                  ),
                  child: Text(
                    _isVerified ? 'Verified ✓' : 'Verify ID',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: _isVerified ? Colors.green : const Color(0xFF059669),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Text(
            'COMPANY / ORGANIZATION NAME *',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.grey),
          ),
          const SizedBox(height: 6),
          TextFormField(
            controller: _entityNameController,
            decoration: const InputDecoration(
              hintText: 'e.g. Serian Highlands Pepper Farm / Kuching Grocers',
              prefixIcon: Icon(LucideIcons.building, size: 18),
              filled: true,
              fillColor: Color(0xFFF8FAFC),
            ),
          ),
        ],
        if (_isVerifying) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: const Color(0xFFF8FAFC), borderRadius: BorderRadius.circular(10)),
            child: Row(
              children: const [
                SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF059669))),
                SizedBox(width: 12),
                Text('Connecting government secure link hub...', style: TextStyle(fontSize: 11, color: Colors.grey)),
              ],
            ),
          ),
        ],
        if (_isVerified) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: const Color(0xFFECFDF5), borderRadius: BorderRadius.circular(10)),
            child: Row(
              children: const [
                Icon(LucideIcons.checkCircle2, color: Colors.green, size: 16),
                SizedBox(width: 12),
                Text('Verification passed successfully.', style: TextStyle(fontSize: 11, color: Color(0xFF047857), fontWeight: FontWeight.bold)),
              ],
            ),
          ),
        ],
        const SizedBox(height: 16),
        const Text('SARAWAK DISTRICT/DIVISION *', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.grey)),
        const SizedBox(height: 6),
        DropdownButtonFormField<String>(
          value: _selectedDivision,
          decoration: const InputDecoration(
            filled: true,
            fillColor: Color(0xFFF8FAFC),
          ),
          items: _divisions.map((String div) {
            return DropdownMenuItem<String>(
              value: div,
              child: Text('$div Division'),
            );
          }).toList(),
          onChanged: (val) {
            if (val != null) setState(() => _selectedDivision = val);
          },
        ),
        const SizedBox(height: 24),
        Row(
          children: [
            Expanded(
              child: SizedBox(
                height: 48,
                child: OutlinedButton(
                  onPressed: () => setState(() => _step = 1),
                  child: const Text('Back'),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: SizedBox(
                height: 48,
                child: ElevatedButton(
                  onPressed: _validateAndGoToStep3,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF059669),
                    foregroundColor: Colors.white,
                  ),
                  child: const Text('Continue'),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildStep3() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: const [
            Icon(LucideIcons.lock, color: Color(0xFF059669)),
            SizedBox(width: 8),
            Text('Secure Credentials', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
          ],
        ),
        const SizedBox(height: 8),
        const Text('Set a secure password for your Sarawak SwkHarvest digital agribusiness portal access.', style: TextStyle(color: Colors.grey, fontSize: 11)),
        const SizedBox(height: 16),
        const Text('NEW PASSWORD', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.grey)),
        const SizedBox(height: 6),
        TextFormField(
          controller: _passwordController,
          obscureText: true,
          decoration: const InputDecoration(
            hintText: '••••••••',
            prefixIcon: Icon(LucideIcons.lock, size: 18),
            filled: true,
            fillColor: Color(0xFFF8FAFC),
          ),
        ),
        const SizedBox(height: 16),
        const Text('RETYPE PASSWORD', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.grey)),
        const SizedBox(height: 6),
        TextFormField(
          controller: _confirmPasswordController,
          obscureText: true,
          decoration: const InputDecoration(
            hintText: '••••••••',
            prefixIcon: Icon(LucideIcons.lock, size: 18),
            filled: true,
            fillColor: Color(0xFFF8FAFC),
          ),
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: const Color(0xFFF8FAFC), borderRadius: BorderRadius.circular(10)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Review selected base details:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 10, color: Colors.grey)),
              const SizedBox(height: 4),
              Text('• Name: ${_nameController.text}', style: const TextStyle(fontSize: 11)),
              Text('• Base: $_selectedDivision Division', style: const TextStyle(fontSize: 11)),
              Text('• Role: ${_role == "farmer" ? "Local Sarawakian Farmer" : "B2B Sourcing Partner"}', style: const TextStyle(fontSize: 11)),
            ],
          ),
        ),
        const SizedBox(height: 24),
        Row(
          children: [
            Expanded(
              child: SizedBox(
                height: 48,
                child: OutlinedButton(
                  onPressed: () => setState(() => _step = 2),
                  child: const Text('Back'),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: SizedBox(
                height: 48,
                child: ElevatedButton(
                  onPressed: _completeRegistration,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF059669),
                    foregroundColor: Colors.white,
                  ),
                  child: const Text('Complete & Register'),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
