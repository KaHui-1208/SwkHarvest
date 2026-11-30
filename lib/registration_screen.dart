import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'services/api_service.dart';
import 'l10n/app_lang.dart';
import 'widgets/password_strength.dart';
import 'widgets/face_check_card.dart';
import 'face_liveness_screen.dart';

class RegistrationScreen extends StatefulWidget {
  const RegistrationScreen({super.key});

  @override
  State<RegistrationScreen> createState() => _RegistrationScreenState();
}

class _RegistrationScreenState extends State<RegistrationScreen> {
  int _step = 1;
  // Random id for this registration form. Sent with "Complete & Register",
  // so pressing it again after a timeout returns the account the server
  // already created instead of "already exists".
  final String _registrationKey = List.generate(16, (_) => Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0')).join();
  bool _checkingAccount = false;
  String _role = 'personal'; // 'personal' or 'business'
  String _verificationType = 'ic'; // 'ic' for personal, 'ssm' for business
  // MyKAD front upload
  Uint8List? _icFrontBytes;
  String? _icFrontDataUrl;
  String? _icFrontName;
  // MyKAD back upload
  Uint8List? _icBackBytes;
  String? _icBackDataUrl;
  String? _icBackName;
  // Business: SSM registration certificate upload
  Uint8List? _bizCertBytes;
  String? _bizCertDataUrl;
  String? _bizCertName;
  bool _isScanning = false; // OCR request in flight
  bool _isSubmitting = false;
  bool _obscurePassword = true;

  bool get _bothIcSidesUploaded => _icFrontBytes != null && _icBackBytes != null;
  // Personal accounts: live selfie check (blink + head turns), compared with
  // the MyKAD photo by the server.
  FaceCheckResult? _faceCheck;
  
  // Step 1 Controllers
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  // Digits after the fixed +60 prefix, e.g. 123456789.
  final _phoneController = TextEditingController();

  /// Phone number with the +60 prefix, dropping a leading 0 if the user typed
  /// the local format (e.g. 0123456789 -> +60123456789).
  String get _fullPhone => '+60${_phoneController.text.replaceFirst(RegExp(r'^0+'), '')}';

  // Step 2 Coordinates
  final _idController = TextEditingController();
  final _entityNameController = TextEditingController();
  String _selectedDivision = 'Kuching';
  bool _isVerifying = false;
  bool _isVerified = false;
  // OCR was tried but could not read the card / certificate. The user may
  // still continue with a typed number: the server then saves the account
  // as "pending" for an admin to check (it never trusts the app's opinion).
  bool _scanTried = false;
  bool _isCheckingId = false;
  // Number the OCR read, so editing it afterwards cancels "Verified".
  String? _scannedId;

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
      // Enforce verification rule: personal uses IC, business uses SSM
      if (selectedRole == 'personal' || selectedRole == 'farmer') {
        _role = 'personal';
        _verificationType = 'ic';
      } else {
        _role = 'business';
        _verificationType = 'ssm';
      }
      _idController.clear();
      _entityNameController.clear();
      _isVerified = false;
      _scanTried = false;
      _scannedId = null;
      _icFrontBytes = null;
      _icFrontDataUrl = null;
      _icFrontName = null;
      _icBackBytes = null;
      _icBackDataUrl = null;
      _icBackName = null;
      _bizCertBytes = null;
      _bizCertDataUrl = null;
      _bizCertName = null;
      _errorMessage = '';
    });
  }

  Future<void> _validateAndGoToStep2() async {
    if (_checkingAccount) return;
    setState(() => _errorMessage = '');
    if (_nameController.text.trim().isEmpty) {
      setState(() => _errorMessage = 'Please enter your full name');
      return;
    }
    if (_emailController.text.trim().isEmpty || !_emailController.text.contains('@')) {
      setState(() => _errorMessage = 'Please enter a valid email address');
      return;
    }
    // Malaysian numbers have 8-10 digits after +60 (mobile: 1x-xxxxxxx(x)).
    final phoneDigits = _phoneController.text.replaceFirst(RegExp(r'^0+'), '');
    if (!RegExp(r'^[1-9]\d{7,9}$').hasMatch(phoneDigits)) {
      setState(() => _errorMessage = 'Please enter a valid phone number, e.g. +60 12-345 6789');
      return;
    }
    // Tell the user now if the email / phone is taken, not after the last step.
    setState(() => _checkingAccount = true);
    try {
      await ApiService.checkAccount(email: _emailController.text.trim().toLowerCase(), phoneNumber: _fullPhone);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _checkingAccount = false;
          _errorMessage = e.message;
        });
      }
      return;
    }
    if (!mounted) return;
    setState(() {
      _checkingAccount = false;
      _step = 2;
    });
  }

  final ImagePicker _picker = ImagePicker();

  /// Asks whether to scan the card with the camera or pick a photo from the
  /// gallery. The camera option only shows where the device has one.
  Future<ImageSource?> _chooseImageSource(String title) async {
    if (!_picker.supportsImageSource(ImageSource.camera)) return ImageSource.gallery;
    return showModalBottomSheet<ImageSource>(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
              child: Text(tr(title), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
            ),
            ListTile(
              leading: const Icon(LucideIcons.camera, color: Color(0xFF059669)),
              title: Text(tr('Scan with Camera')),
              subtitle: Text(tr('Lay the card flat in good light, fill the frame, avoid glare'),
                  style: TextStyle(fontSize: 11)),
              onTap: () => Navigator.pop(c, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(LucideIcons.image, color: Color(0xFF059669)),
              title: Text(tr('Choose from Gallery')),
              subtitle: Text(tr('Pick a photo already on your device'), style: TextStyle(fontSize: 11)),
              onTap: () => Navigator.pop(c, ImageSource.gallery),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  /// Lets the user scan with the camera or pick from the gallery, reads the
  /// image, and returns its bytes, a `data:` URL and the file name. Returns
  /// null if the user cancelled or the image failed a check (an error
  /// message is set in that case).
  Future<({Uint8List bytes, String dataUrl, String name})?> _readImage(String title) async {
    final source = await _chooseImageSource(title);
    if (source == null) return null;

    final XFile? picked;
    try {
      picked = await _picker.pickImage(
        source: source,
        preferredCameraDevice: CameraDevice.rear,
        maxWidth: 1600,
        imageQuality: 85,
      );
    } on PlatformException catch (e) {
      if (e.code == 'camera_access_denied') {
        setState(() => _errorMessage =
            'Camera access is turned off. Allow the camera for SwkHarvest in your phone Settings, or choose from the gallery.');
        return null;
      }
      rethrow;
    }
    if (picked == null) return null;

    final bytes = await picked.readAsBytes();

    // ~7MB raw cap keeps the base64 payload under the backend's 10MB limit
    if (bytes.lengthInBytes > 7 * 1024 * 1024) {
      setState(() => _errorMessage =
          'Image is too large. Please choose one under 7 MB.');
      return null;
    }

    final mime = picked.mimeType ??
        (picked.name.toLowerCase().endsWith('.png')
            ? 'image/png'
            : 'image/jpeg');

    return (
      bytes: bytes,
      dataUrl: 'data:$mime;base64,${base64Encode(bytes)}',
      name: picked.name,
    );
  }

  /// Picks one side (front/back) of the MyKAD and stores its bytes + data URL.
  Future<void> _pickIcSide({required bool isFront}) async {
    setState(() {
      _isVerifying = true;
      _errorMessage = '';
    });

    try {
      final img = await _readImage(isFront ? 'Front of MyKAD' : 'Back of MyKAD');
      setState(() {
        _isVerifying = false;
        if (img == null) return;
        // Re-uploading a side invalidates any previous verification
        _isVerified = false;
        _scanTried = false;
        _scannedId = null;
        if (isFront) {
          _icFrontBytes = img.bytes;
          _icFrontDataUrl = img.dataUrl;
          _icFrontName = img.name;
        } else {
          _icBackBytes = img.bytes;
          _icBackDataUrl = img.dataUrl;
          _icBackName = img.name;
        }
      });
    } catch (e) {
      setState(() {
        _isVerifying = false;
        _errorMessage = 'Could not get the image. Please try again.';
      });
    }
  }

  /// Picks the SSM business registration certificate.
  Future<void> _pickBusinessCertificate() async {
    setState(() {
      _isVerifying = true;
      _errorMessage = '';
    });

    try {
      final img = await _readImage('SSM Registration Certificate');
      setState(() {
        _isVerifying = false;
        if (img == null) return;
        _isVerified = false; // re-uploading invalidates a prior check
        _scanTried = false;
        _bizCertBytes = img.bytes;
        _bizCertDataUrl = img.dataUrl;
        _bizCertName = img.name;
      });
    } catch (e) {
      setState(() {
        _isVerifying = false;
        _errorMessage = 'Could not get the image. Please try again.';
      });
    }
  }

  /// Personal accounts: runs OCR on the uploaded MyKAD to detect the IC number
  /// and auto-fills it. Both the front and back must be uploaded first.
  Future<void> _scanAndVerifyIc() async {
    if (!_bothIcSidesUploaded) {
      setState(() => _errorMessage =
          'Please upload both the front and back of your MyKAD first');
      return;
    }

    setState(() {
      _isScanning = true;
      _errorMessage = '';
    });

    try {
      final icNumber = await ApiService.scanIc(
        _icFrontDataUrl!,
        backDataUrl: _icBackDataUrl,
      );
      setState(() {
        _isScanning = false;
        _idController.text = icNumber;
        _scannedId = icNumber;
        _isVerified = true;
      });
      // MyKAD read: go straight on to the live selfie (no extra tap).
      if (mounted && FaceLivenessScreen.isSupported && _faceCheck == null) await _startFaceCheck();
    } on ApiException catch (e) {
      // OCR could not read it. Typing the number does NOT verify the account;
      // the user can continue and the account is saved as "pending".
      setState(() {
        _isScanning = false;
        _scanTried = true;
        _errorMessage = e.message;
      });
    } catch (_) {
      setState(() {
        _isScanning = false;
        _errorMessage = 'IC scan failed. Please try again.';
      });
    }
  }

  /// Opens the live face check (consent screen, then camera). Returns true
  /// when it was completed.
  Future<bool> _startFaceCheck() async {
    final result = await FaceLivenessScreen.open(context);
    if (!mounted || result == null) return false;
    setState(() {
      _faceCheck = result;
      _errorMessage = '';
    });
    return true;
  }

  /// Business accounts: OCR the uploaded SSM certificate and confirm the
  /// registration number printed on it matches the number the user entered.
  Future<void> _verifyBusinessCertificate() async {
    final entered = _idController.text.trim();
    if (entered.isEmpty) {
      setState(() =>
          _errorMessage = 'Please enter your SSM Business Registration number');
      return;
    }
    if (_bizCertBytes == null) {
      setState(() =>
          _errorMessage = 'Please upload your SSM registration certificate');
      return;
    }

    setState(() {
      _isScanning = true;
      _errorMessage = '';
    });

    try {
      final result = await ApiService.verifySsmCertificate(
        _bizCertDataUrl!,
        expected: entered,
      );
      final match = result['match'] == true;
      final detected = result['detected'] as String?;

      if (match) {
        setState(() {
          _isScanning = false;
          _isVerified = true;
        });
      } else {
        setState(() {
          _isScanning = false;
          _errorMessage = detected != null
              ? trf('The certificate shows "{0}", which does not match the number you entered. Please check and try again.', [detected])
              : 'The number you entered was not found on the certificate.';
        });
      }
    } on ApiException catch (e) {
      // Certificate unreadable: the user may continue as "pending".
      setState(() {
        _isScanning = false;
        _scanTried = true;
        _errorMessage = e.message;
      });
    } catch (_) {
      setState(() {
        _isScanning = false;
        _errorMessage = 'Certificate check failed. Please try again.';
      });
    }
  }

  Future<void> _validateAndGoToStep3() async {
    if (_isCheckingId) return;
    setState(() => _errorMessage = '');
    if (_role == 'personal' || _verificationType == 'ic') {
      if (!_bothIcSidesUploaded) {
        setState(() => _errorMessage =
            'Please upload both the front and back of your MyKAD');
        return;
      }
      if (_idController.text.trim().isEmpty) {
        setState(() => _errorMessage = 'Please enter your Personal Malaysian IC Number');
        return;
      }
      final cleaned = _idController.text.replaceAll(RegExp(r'[^0-9]'), '');
      if (cleaned.length != 12) {
        setState(() => _errorMessage = 'Personal Malaysian IC format should be 12 digits');
        return;
      }
      if (!_isVerified && !_scanTried) {
        setState(() => _errorMessage = 'Please tap "Scan & Verify" to read your IC');
        return;
      }
      if (FaceLivenessScreen.isSupported && _faceCheck == null) {
        // Not done yet (skipped or backed out): open it now, and carry on
        // to the next step once it is finished.
        if (!await _startFaceCheck()) {
          if (mounted) setState(() => _errorMessage = 'Please complete the live face check');
          return;
        }
      }
    } else { // Business SSM
      if (_idController.text.trim().isEmpty) {
        setState(() => _errorMessage = 'Please enter your SSM Business Registration Number');
        return;
      }
      if (_bizCertBytes == null) {
        setState(() => _errorMessage = 'Please upload your SSM registration certificate');
        return;
      }
      if (_entityNameController.text.trim().isEmpty) {
        setState(() => _errorMessage = 'Please enter your Company / Business name');
        return;
      }
      if (!_isVerified && !_scanTried) {
        setState(() => _errorMessage = 'Please tap "Verify Against Certificate" to check your SSM number');
        return;
      }
    }
    // Server check: the number is possible (date of birth, age 18+, place
    // code / SSM format) and not used by another account.
    setState(() => _isCheckingId = true);
    try {
      final formatted = await ApiService.checkId(
        type: _role == 'business' ? 'ssm' : 'ic',
        idNumber: _idController.text.trim(),
      );
      if (!mounted) return;
      setState(() {
        _isCheckingId = false;
        if (formatted.isNotEmpty && _role != 'business' && _isVerified) {
          _idController.text = formatted;
          _scannedId = formatted;
        }
        _step = 3;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _isCheckingId = false;
        _errorMessage = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isCheckingId = false;
        _errorMessage = 'Could not check the number. Please try again.';
      });
    }
  }

  Future<void> _completeRegistration() async {
    setState(() => _errorMessage = '');
    final weak = PasswordPolicy.problem(
      _passwordController.text,
      email: _emailController.text.trim(),
      phone: _fullPhone,
      name: _nameController.text.trim(),
    );
    if (weak != null) {
      setState(() => _errorMessage = weak);
      return;
    }
    if (_passwordController.text != _confirmPasswordController.text) {
      setState(() => _errorMessage = 'Passwords do not match');
      return;
    }

    final name = _nameController.text.trim();
    final email = _emailController.text.trim().toLowerCase();
    final role = _role == 'personal' ? 'farmer' : 'partner';

    final payload = <String, dynamic>{
      'name': name,
      'email': email,
      'phoneNumber': _fullPhone,
      'password': _passwordController.text,
      'accountType': _role,
      'role': role,
      'verificationType': _verificationType,
      'idNumber': _idController.text.trim(),
      'entityName': _entityNameController.text.trim(),
      'division': _selectedDivision,
      'registrationKey': _registrationKey,
      if (_icFrontDataUrl != null)
        'identityCardFront': {
          'data': _icFrontDataUrl,
          'fileName': _icFrontName ?? 'mykad_front',
        },
      if (_icBackDataUrl != null)
        'identityCardBack': {
          'data': _icBackDataUrl,
          'fileName': _icBackName ?? 'mykad_back',
        },
      if (_bizCertDataUrl != null)
        'businessCertificate': {
          'data': _bizCertDataUrl,
          'fileName': _bizCertName ?? 'ssm_certificate',
        },
      // Live face check photos (Personal only; never sent for business).
      if (_role == 'personal' && _faceCheck != null) ..._faceCheck!.toJson(),
    };

    setState(() => _isSubmitting = true);
    Map<String, dynamic> result;
    try {
      result = await ApiService.register(payload);
    } on ApiException catch (e) {
      setState(() {
        _isSubmitting = false;
        _errorMessage = e.message;
      });
      return;
    } catch (e) {
      setState(() {
        _isSubmitting = false;
        _errorMessage = 'Something went wrong. Please try again.';
      });
      return;
    }

    if (!mounted) return;
    setState(() => _isSubmitting = false);

    // Success dialog
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Row(
            children: [
              Icon(LucideIcons.checkCircle2, color: Colors.green),
              SizedBox(width: 8),
              Text(tr('Registration Successful!')),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(trf('Congratulations {0}!', [_nameController.text])),
              const SizedBox(height: 8),
              if (result['alreadyCreated'] == true) ...[
                Text(tr((result['message'] ?? '').toString()), style: const TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
              ],
              Text(tr(switch ((result['user'] as Map?)?['verificationStatus']) {
                'verified' => trf('Your {0} SwkHarvest account has been created.', [_role == "personal" ? tr("Personal (MyKad verified)") : tr("Business (SSM verified)")]),
                'pending' when (result['user'] as Map?)?['faceVerificationStatus'] == 'checking' =>
                  'Your SwkHarvest account has been created. We are checking your face against your MyKAD - you will get a notification in a minute or two.',
                'pending' => 'Your SwkHarvest account has been created. We are checking your documents - you will get a notification soon.',
                _ => trf('Your SwkHarvest account has been created, but it is not verified yet. ' '{0}', [(result['user'] as Map?)?['verificationNote'] ?? '']),
              })),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(context).pop(); // Dismiss dialog
                Navigator.of(context).pop(); // Return to Login
              },
              child: Text(tr('Back to Sign In'), style: TextStyle(color: Color(0xFF059669), fontWeight: FontWeight.bold)),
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
        title: Text(tr('Create Account'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
        centerTitle: true,
        backgroundColor: Colors.white,
        elevation: 0,
        actions: const [Padding(padding: EdgeInsets.only(right: 12), child: Center(child: LanguageToggle()))],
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
                        trf('Step {0} of 3: {1}', [_step, _step == 1 ? "Details" : _step == 2 ? "Verification" : "Credentials"]),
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
                              tr(_errorMessage),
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
                      Text(tr("Already have an account?"), style: TextStyle(color: Colors.grey, fontSize: 13)),
                      TextButton(
                        onPressed: () => Navigator.of(context).pop(),
                        child: Text(
                          tr('Sign In here'),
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
        Text(tr('FULL NAME'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.grey)),
        const SizedBox(height: 6),
        TextFormField(
          controller: _nameController,
          decoration: InputDecoration(
            hintText: tr('e.g. Douglas Panyau'),
            prefixIcon: Icon(LucideIcons.user, size: 18),
            filled: true,
            fillColor: Color(0xFFF8FAFC),
          ),
        ),
        const SizedBox(height: 16),
        Text(tr('EMAIL ADDRESS'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.grey)),
        const SizedBox(height: 6),
        TextFormField(
          controller: _emailController,
          keyboardType: TextInputType.emailAddress,
          decoration: InputDecoration(
            hintText: tr('name@example.com'),
            prefixIcon: Icon(LucideIcons.mail, size: 18),
            filled: true,
            fillColor: Color(0xFFF8FAFC),
          ),
        ),
        const SizedBox(height: 16),
        Text(tr('PHONE NUMBER'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.grey)),
        const SizedBox(height: 6),
        TextFormField(
          controller: _phoneController,
          keyboardType: TextInputType.phone,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(11),
          ],
          decoration: InputDecoration(
            hintText: tr('123456789'),
            prefixIcon: Padding(
              padding: EdgeInsets.only(left: 12, right: 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(LucideIcons.phone, size: 18),
                  SizedBox(width: 8),
                  Text(tr('+60'), style: TextStyle(fontWeight: FontWeight.w600, color: Color(0xFF0F172A))),
                ],
              ),
            ),
            prefixIconConstraints: BoxConstraints(minWidth: 0, minHeight: 0),
            filled: true,
            fillColor: Color(0xFFF8FAFC),
          ),
        ),
        const SizedBox(height: 20),
        Text(tr('CHOOSE YOUR ROLE / ACCOUNT TYPE'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.grey)),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: GestureDetector(
                onTap: () => _handleRoleChange('personal'),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: _role == 'personal' ? const Color(0xFFECFDF5) : const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: _role == 'personal' ? const Color(0xFF059669) : const Color(0xFFE2E8F0),
                      width: _role == 'personal' ? 2 : 1,
                    ),
                  ),
                  child: Column(
                    children: [
                      Icon(LucideIcons.userCheck, color: _role == 'personal' ? const Color(0xFF059669) : Colors.grey, size: 24),
                      const SizedBox(height: 8),
                      Text(tr('Personal'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                      const SizedBox(height: 2),
                      Text(tr('Individual Farmer / Buyer'), style: TextStyle(fontSize: 10, color: Colors.grey), textAlign: TextAlign.center),
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: const Color(0xFFD1FAE5),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          tr('Verify using IC'),
                          style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Color(0xFF047857)),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: GestureDetector(
                onTap: () => _handleRoleChange('business'),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: _role == 'business' ? const Color(0xFFECFDF5) : const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: _role == 'business' ? const Color(0xFF059669) : const Color(0xFFE2E8F0),
                      width: _role == 'business' ? 2 : 1,
                    ),
                  ),
                  child: Column(
                    children: [
                      Icon(LucideIcons.building, color: _role == 'business' ? const Color(0xFF059669) : Colors.grey, size: 24),
                      const SizedBox(height: 8),
                      Text(tr('Business'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13), textAlign: TextAlign.center),
                      const SizedBox(height: 2),
                      Text(tr('Company / Enterprise'), style: TextStyle(fontSize: 10, color: Colors.grey), textAlign: TextAlign.center),
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: const Color(0xFFD1FAE5),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          tr('Verify using SSM'),
                          style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Color(0xFF047857)),
                        ),
                      ),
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
            onPressed: _checkingAccount ? null : _validateAndGoToStep2,
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF059669),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              elevation: 0,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(tr('Next Step: Verification'), style: TextStyle(fontWeight: FontWeight.bold)),
                SizedBox(width: 8),
                Icon(LucideIcons.arrowRight, size: 16),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// One tappable upload tile for a single side of the MyKAD.
  Widget _icUploadBox({
    required String label,
    required Uint8List? bytes,
    required String? fileName,
    required VoidCallback? onTap,
  }) {
    final hasImage = bytes != null;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(14),
        width: double.infinity,
        decoration: BoxDecoration(
          color: const Color(0xFFF1F5F9).withValues(alpha: 0.4),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: hasImage ? const Color(0xFF059669) : Colors.grey.shade300,
            width: hasImage ? 1.5 : 1,
          ),
        ),
        child: Column(
          children: [
            Row(
              children: [
                Icon(
                  hasImage ? LucideIcons.checkCircle2 : LucideIcons.camera,
                  size: 18,
                  color: hasImage ? const Color(0xFF059669) : Colors.grey,
                ),
                const SizedBox(width: 8),
                Text(
                  tr(label),
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                    color: Color(0xFF1E293B),
                  ),
                ),
                const Spacer(),
                Text(
                  tr(hasImage ? 'Replace' : 'Tap to scan or upload'),
                  style: const TextStyle(
                    color: Color(0xFF059669),
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            if (hasImage) ...[
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.memory(
                  bytes,
                  height: 110,
                  width: double.infinity,
                  fit: BoxFit.cover,
                ),
              ),
              if (fileName != null) ...[
                const SizedBox(height: 6),
                Text(
                  tr(fileName),
                  style: const TextStyle(
                    fontSize: 10,
                    color: Color(0xFF047857),
                    fontFamily: 'monospace',
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildStep2() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(LucideIcons.shieldCheck, color: Color(0xFF059669)),
            const SizedBox(width: 8),
            Text(
              tr(_role == 'personal' ? 'Personal Verification (IC)' : 'Business Verification (SSM)'),
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          tr(_role == 'personal'
              ? 'Personal account verification requires a valid 12-digit Malaysian IC (MyKAD).'
              : 'Business account verification requires an official SSM Registration Number.'),
          style: const TextStyle(color: Colors.grey, fontSize: 11),
        ),
        const SizedBox(height: 16),
        if (_role == 'personal') ...[
          // Upload BOTH sides of the MyKAD, then OCR-detect the IC number
          Text(
            tr('SCAN OR UPLOAD MALAYSIAN IC (MyKAD) — FRONT & BACK *'),
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.grey),
          ),
          const SizedBox(height: 4),
          Text(
            tr('Both sides are required. We scan the front to detect your IC number automatically.'),
            style: TextStyle(color: Colors.grey, fontSize: 10),
          ),
          const SizedBox(height: 10),
          _icUploadBox(
            label: tr('Front of MyKAD'),
            bytes: _icFrontBytes,
            fileName: _icFrontName,
            onTap: _isVerifying || _isScanning
                ? null
                : () => _pickIcSide(isFront: true),
          ),
          const SizedBox(height: 12),
          _icUploadBox(
            label: tr('Back of MyKAD'),
            bytes: _icBackBytes,
            fileName: _icBackName,
            onTap: _isVerifying || _isScanning
                ? null
                : () => _pickIcSide(isFront: false),
          ),
          const SizedBox(height: 16),
          Text(
            tr('DETECTED IC NUMBER *'),
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.grey),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  controller: _idController,
                  readOnly: _isScanning,
                  onChanged: (value) {
                    // Fixing a digit the scan misread is fine: the server
                    // looks for the corrected number on the card itself.
                    // (Making the user scan again would read the same digit.)
                    if (_isVerified && value.trim() != _scannedId) {
                      setState(() {
                        _isVerified = false;
                        _scanTried = true;
                      });
                    }
                  },
                  decoration: InputDecoration(
                    helperText: _scannedId != null
                        ? tr('Check this matches your MyKAD. If a digit is wrong, just correct it.')
                        : null,
                    helperMaxLines: 2,
                    hintText: tr('Auto-filled after scan, e.g. 910213-13-5432'),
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
                  onPressed: (_bothIcSidesUploaded && !_isScanning && !_isVerified)
                      ? _scanAndVerifyIc
                      : null,
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(color: _isVerified ? Colors.green : const Color(0xFF059669)),
                    backgroundColor: _isVerified ? const Color(0xFFECFDF5) : Colors.transparent,
                  ),
                  child: _isScanning
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Color(0xFF059669),
                          ),
                        )
                      : Text(
                          tr(_isVerified ? 'Verified ✓' : 'Scan & Verify'),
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
          Text(
            tr('LIVE FACE CHECK *'),
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.grey),
          ),
          const SizedBox(height: 6),
          FaceCheckCard(
            result: _faceCheck,
            enabled: !_isScanning && !_isSubmitting,
            onDone: (r) => setState(() {
              _faceCheck = r;
              _errorMessage = '';
            }),
          ),
        ],
        if (_role == 'business') ...[
          // Business: enter the SSM number, upload the certificate, then the
          // backend OCRs the certificate and checks the number matches.
          Text(
            tr('SSM BUSINESS REGISTRATION NUMBER *'),
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.grey),
          ),
          const SizedBox(height: 6),
          TextFormField(
            controller: _idController,
            // Keep the verify button in sync; a changed number must be
            // checked against the certificate again.
            onChanged: (_) => setState(() {
              _isVerified = false;
              _scanTried = false;
            }),
            decoration: InputDecoration(
              hintText: tr('e.g. 202201048821 or 002567631-M'),
              prefixIcon: Icon(LucideIcons.hash, size: 18),
              filled: true,
              fillColor: Color(0xFFF8FAFC),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            tr('UPLOAD SSM REGISTRATION CERTIFICATE *'),
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.grey),
          ),
          const SizedBox(height: 4),
          Text(
            tr('We read the number off the certificate and check it against what you typed above.'),
            style: TextStyle(color: Colors.grey, fontSize: 10),
          ),
          const SizedBox(height: 10),
          _icUploadBox(
            label: tr('SSM Certificate'),
            bytes: _bizCertBytes,
            fileName: _bizCertName,
            onTap: _isVerifying || _isScanning
                ? null
                : _pickBusinessCertificate,
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            height: 46,
            child: OutlinedButton(
              onPressed: (_bizCertBytes != null &&
                      _idController.text.trim().isNotEmpty &&
                      !_isScanning &&
                      !_isVerified)
                  ? _verifyBusinessCertificate
                  : null,
              style: OutlinedButton.styleFrom(
                side: BorderSide(
                    color: _isVerified ? Colors.green : const Color(0xFF059669)),
                backgroundColor:
                    _isVerified ? const Color(0xFFECFDF5) : Colors.transparent,
              ),
              child: _isScanning
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Color(0xFF059669),
                      ),
                    )
                  : Text(
                      tr(_isVerified
                          ? 'Certificate Verified ✓'
                          : 'Verify Against Certificate'),
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color:
                            _isVerified ? Colors.green : const Color(0xFF059669),
                      ),
                    ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            tr('COMPANY / ORGANIZATION NAME *'),
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.grey),
          ),
          const SizedBox(height: 6),
          TextFormField(
            controller: _entityNameController,
            decoration: InputDecoration(
              hintText: tr('e.g. Serian Highlands Pepper Farm / Kuching Grocers'),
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
              children: [
                SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF059669))),
                SizedBox(width: 12),
                Text(tr('Connecting government secure link hub...'), style: TextStyle(fontSize: 11, color: Colors.grey)),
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
              children: [
                const Icon(LucideIcons.checkCircle2, color: Colors.green, size: 16),
                const SizedBox(width: 12),
                Text(
                  tr(_role == 'personal' ? 'Personal IC verification passed.' : 'Business SSM verification passed.'),
                  style: const TextStyle(fontSize: 11, color: Color(0xFF047857), fontWeight: FontWeight.bold),
                ),
              ],
            ),
          ),
        ],
        if (!_isVerified && _scanTried) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: const Color(0xFFFFFBEB), borderRadius: BorderRadius.circular(10)),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(LucideIcons.clock, color: Color(0xFFB45309), size: 16),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    tr(_role == 'personal'
                        ? 'We could not read your MyKAD. Rescan it: lay it flat in good light, fill the frame and avoid glare. '
                            'Or type the 12-digit number above and continue: your account will be "Not verified" (you can browse and chat, but not buy or sell) '
                            'until you rescan it in Profile > Identity.'
                        : 'We could not read your certificate. Rescan it: lay it flat in good light, fill the frame and avoid glare. '
                            'Or continue: your account will be "Not verified" (you can browse and chat, but not buy or sell) '
                            'until you rescan it in Profile > Business Registration.'),
                    style: const TextStyle(fontSize: 11, color: Color(0xFF92400E), height: 1.4),
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 16),
        Text(tr('SARAWAK DISTRICT/DIVISION *'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.grey)),
        const SizedBox(height: 6),
        DropdownButtonFormField<String>(
          initialValue: _selectedDivision,
          decoration: const InputDecoration(
            filled: true,
            fillColor: Color(0xFFF8FAFC),
          ),
          items: _divisions.map((String div) {
            return DropdownMenuItem<String>(
              value: div,
              child: Text(trf('{0} Division', [div])),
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
                  child: Text(tr('Back')),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: SizedBox(
                height: 48,
                child: ElevatedButton(
                  onPressed: _isCheckingId ? null : _validateAndGoToStep3,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF059669),
                    foregroundColor: Colors.white,
                  ),
                  child: _isCheckingId
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : Text(tr('Continue')),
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
          children: [
            Icon(LucideIcons.lock, color: Color(0xFF059669)),
            SizedBox(width: 8),
            Text(tr('Secure Credentials'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
          ],
        ),
        const SizedBox(height: 8),
        Text(tr('Set a secure password for your Sarawak SwkHarvest digital agribusiness portal access.'), style: TextStyle(color: Colors.grey, fontSize: 11)),
        const SizedBox(height: 16),
        Text(tr('NEW PASSWORD'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.grey)),
        const SizedBox(height: 6),
        TextFormField(
          controller: _passwordController,
          obscureText: _obscurePassword,
          autocorrect: false,
          enableSuggestions: false,
          decoration: InputDecoration(
            hintText: tr('••••••••'),
            prefixIcon: Icon(LucideIcons.lock, size: 18),
            suffixIcon: IconButton(
              tooltip: tr(_obscurePassword ? 'Show password' : 'Hide password'),
              icon: Icon(_obscurePassword ? LucideIcons.eyeOff : LucideIcons.eye, size: 18),
              onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
            ),
            filled: true,
            fillColor: Color(0xFFF8FAFC),
          ),
        ),
        PasswordChecklist(
          controller: _passwordController,
          email: _emailController.text.trim(),
          phone: _fullPhone,
          name: _nameController.text.trim(),
        ),
        const SizedBox(height: 16),
        Text(tr('RETYPE PASSWORD'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.grey)),
        const SizedBox(height: 6),
        TextFormField(
          controller: _confirmPasswordController,
          obscureText: _obscurePassword,
          autocorrect: false,
          enableSuggestions: false,
          decoration: InputDecoration(
            hintText: tr('••••••••'),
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
              Text(tr('Review selected base details:'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 10, color: Colors.grey)),
              const SizedBox(height: 4),
              Text(trf('• Name: {0}', [_nameController.text]), style: const TextStyle(fontSize: 11)),
              Text(trf('• Phone: {0}', [_fullPhone]), style: const TextStyle(fontSize: 11)),
              Text(trf('• Base: {0} Division', [_selectedDivision]), style: const TextStyle(fontSize: 11)),
              Text(trf('• Role: {0}', [_role == "personal" ? "Personal Account (Verified via IC)" : "Business Account (Verified via SSM)"]), style: const TextStyle(fontSize: 11)),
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
                  onPressed: _isSubmitting ? null : () => setState(() => _step = 2),
                  child: Text(tr('Back')),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: SizedBox(
                height: 48,
                child: ElevatedButton(
                  onPressed: _isSubmitting ? null : _completeRegistration,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF059669),
                    foregroundColor: Colors.white,
                  ),
                  child: _isSubmitting
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        )
                      : Text(tr('Complete & Register')),
                ),
              ),
            ),
          ],
        ),
        if (_isSubmitting) ...[
          const SizedBox(height: 12),
          Text(
            tr('Creating your account - this can take up to a minute while we check your MyKAD. Please keep the app open.'),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 11, color: Colors.grey),
          ),
        ],
      ],
    );
  }
}
