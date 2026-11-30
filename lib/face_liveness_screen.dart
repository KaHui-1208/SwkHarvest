import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'l10n/app_lang.dart';

const _green = Color(0xFF059669);

/// The three photos from a passed live check, as JPEG data URLs, for the
/// server (backend/src/utils/faceMatch.js), which makes the real decision.
class FaceCheckResult {
  final String selfie; // looking straight at the camera
  final String sideA; // head turned to one side
  final String sideB; // head turned to the other side
  final Uint8List selfieBytes; // for the thumbnail
  final DateTime consentAt; // when the user agreed on the consent screen

  const FaceCheckResult({
    required this.selfie,
    required this.sideA,
    required this.sideB,
    required this.selfieBytes,
    required this.consentAt,
  });

  /// Fields for the register / rescan request body. The server refuses the
  /// photos without the consent flag.
  Map<String, String> toJson() => {
        'faceSelfie': selfie,
        'faceSideA': sideA,
        'faceSideB': sideB,
        'faceConsent': 'true',
        'faceConsentAt': consentAt.toUtc().toIso8601String(),
      };
}

/// Live face check (Personal accounts): the front camera runs Google ML Kit
/// face detection on every frame and asks the user, in a random order, to
/// blink and to turn their head to each side; then it takes a straight-on
/// selfie. A printed photo or a picture on a screen can't blink or show the
/// face from two sides. Photos are taken at the head-turn moments and of the
/// final selfie, and each one is checked again before it is kept.
///
/// It starts with a consent screen: the camera only opens after the user
/// agrees to the live selfie being used to verify them.
///
/// Pops with a [FaceCheckResult], or null if the user backs out.
/// Android / iOS only (ML Kit doesn't run on the web).
class FaceLivenessScreen extends StatefulWidget {
  const FaceLivenessScreen({super.key});

  static bool get isSupported => !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  /// Opens the check (consent screen first) and returns its result, or null
  /// if the user backed out.
  static Future<FaceCheckResult?> open(BuildContext context) =>
      Navigator.push<FaceCheckResult>(context, MaterialPageRoute(builder: (_) => const FaceLivenessScreen()));

  @override
  State<FaceLivenessScreen> createState() => _FaceLivenessScreenState();
}

enum _Step { blink, turnA, turnB, straight, done }

class _FaceLivenessScreenState extends State<FaceLivenessScreen> {
  // How far the head must turn (degrees) and how straight the selfie must be.
  static const double _turnDeg = 20;
  static const double _turnCheckDeg = 15; // re-check on the photo taken
  static const double _straightDeg = 8;
  static const Duration _timeLimit = Duration(seconds: 45);

  CameraController? _camera;
  CameraDescription? _description;
  final FaceDetector _detector = FaceDetector(
    options: FaceDetectorOptions(
      enableClassification: true, // eye-open probabilities
      performanceMode: FaceDetectorMode.fast,
      minFaceSize: 0.25,
    ),
  );

  late final List<_Step> _steps;
  int _stepIndex = 0;
  bool _processing = false;
  bool _capturing = false;
  String? _error;
  String _hint = '';
  Timer? _timer;
  DateTime? _straightSince;

  // Blink: eyes seen open, then closed, then open again.
  bool _sawOpen = false;
  bool _sawClosed = false;
  // Sign of the first head turn, so the second one must go the other way.
  double _firstTurnSign = 0;

  String? _sideA, _sideB, _selfie;
  Uint8List? _selfieBytes;

  // Consent screen: the camera only opens after "I agree".
  bool _consented = false;
  bool _agreeTicked = false;
  DateTime? _consentAt;

  // Camera frames come rotated differently on phones and tablets (tablets
  // are landscape-first). Until a face is found, each frame tries the next
  // rotation; the one that finds a face is then kept.
  InputImageRotation? _lockedRotation;
  int _rotationTry = 0;

  _Step get _step => _stepIndex < _steps.length ? _steps[_stepIndex] : _Step.done;

  @override
  void initState() {
    super.initState();
    // Random order, so a pre-recorded video can't follow it: blink first or
    // after the two head turns. The straight-on selfie is always last.
    _steps = Random().nextBool()
        ? [_Step.blink, _Step.turnA, _Step.turnB, _Step.straight]
        : [_Step.turnA, _Step.turnB, _Step.blink, _Step.straight];
  }

  void _agree() {
    setState(() {
      _consented = true;
      _consentAt = DateTime.now();
    });
    _start();
  }

  Future<void> _start() async {
    _timer?.cancel();
    setState(() {
      _error = null;
      _stepIndex = 0;
      _sawOpen = _sawClosed = false;
      _firstTurnSign = 0;
      _sideA = _sideB = _selfie = null;
      _straightSince = null;
      _hint = '';
      _lockedRotation = null;
      _rotationTry = 0;
    });
    try {
      if (_camera == null) {
        final cameras = await availableCameras();
        _description = cameras.firstWhere(
          (c) => c.lensDirection == CameraLensDirection.front,
          orElse: () => throw CameraException('no_front', 'No front camera'),
        );
        final controller = CameraController(
          _description!,
          ResolutionPreset.medium,
          enableAudio: false,
          imageFormatGroup: Platform.isAndroid ? ImageFormatGroup.nv21 : ImageFormatGroup.bgra8888,
        );
        await controller.initialize();
        if (!mounted) return controller.dispose();
        _camera = controller;
      }
      await _camera!.startImageStream(_onFrame);
      _timer = Timer(_timeLimit, () => _fail('Time is up. Please try again and follow the instructions on the screen.'));
      if (mounted) setState(() {});
    } on CameraException catch (e) {
      _fail(e.code == 'CameraAccessDenied' || e.code == 'CameraAccessDeniedWithoutPrompt'
          ? 'Camera access is turned off. Allow the camera for SwkHarvest in your phone Settings.'
          : e.code == 'no_front'
              ? 'This device has no front camera.'
              : 'Could not open the camera. Please try again.');
    }
  }

  Future<void> _fail(String message) async {
    _timer?.cancel();
    final camera = _camera;
    if (camera != null && camera.value.isStreamingImages) {
      try {
        await camera.stopImageStream();
      } catch (_) {}
    }
    if (mounted) setState(() => _error = message);
  }

  /// Rotations to try, best guess first: the sensor angle corrected for how
  /// the device is held (as in ML Kit's example), then the others.
  List<InputImageRotation> _rotationCandidates() {
    const byDegrees = {
      0: InputImageRotation.rotation0deg,
      90: InputImageRotation.rotation90deg,
      180: InputImageRotation.rotation180deg,
      270: InputImageRotation.rotation270deg,
    };
    final sensor = _description?.sensorOrientation ?? 270;
    const device = {
      DeviceOrientation.portraitUp: 0,
      DeviceOrientation.landscapeLeft: 90,
      DeviceOrientation.portraitDown: 180,
      DeviceOrientation.landscapeRight: 270,
    };
    final held = device[_camera?.value.deviceOrientation] ?? 0;
    final front = _description?.lensDirection != CameraLensDirection.back;
    final best = Platform.isIOS ? 0 : (front ? (sensor + held) % 360 : (sensor - held + 360) % 360);
    return [
      byDegrees[best]!,
      for (final d in [270, 90, 0, 180])
        if (d != best) byDegrees[d]!,
    ];
  }

  InputImageRotation _currentRotation() {
    if (_lockedRotation != null) return _lockedRotation!;
    final options = _rotationCandidates();
    return options[_rotationTry % options.length];
  }

  /// One camera frame -> ML Kit input image (as in the plugin's example).
  InputImage? _toInputImage(CameraImage image, InputImageRotation rotation) {
    final description = _description;
    if (description == null) return null;
    final format = InputImageFormatValue.fromRawValue(image.format.raw);
    if (format == null) return null;
    if (Platform.isAndroid && format != InputImageFormat.nv21) return null;
    if (Platform.isIOS && format != InputImageFormat.bgra8888) return null;
    if (image.planes.length != 1) return null;
    final plane = image.planes.first;
    return InputImage.fromBytes(
      bytes: plane.bytes,
      metadata: InputImageMetadata(
        size: Size(image.width.toDouble(), image.height.toDouble()),
        rotation: rotation,
        format: format,
        bytesPerRow: plane.bytesPerRow,
      ),
    );
  }

  Future<void> _onFrame(CameraImage image) async {
    if (_processing || _capturing || _error != null || _step == _Step.done) return;
    _processing = true;
    try {
      final rotation = _currentRotation();
      final input = _toInputImage(image, rotation);
      if (input == null) return _setHint('This camera is not supported for the face check');
      final faces = await _detector.processImage(input);
      if (!mounted) return;
      if (faces.isEmpty) {
        if (_lockedRotation == null) _rotationTry++; // try the next rotation
        return _setHint('Put your face inside the oval');
      }
      _lockedRotation ??= rotation;
      if (faces.length > 1) return _setHint('Only one face should be in the camera');
      await _handleFace(faces.first);
    } catch (_) {
      // A bad frame: just wait for the next one.
    } finally {
      _processing = false;
    }
  }

  void _setHint(String hint) {
    if (_hint != hint && mounted) setState(() => _hint = hint);
  }

  Future<void> _handleFace(Face face) async {
    final yaw = face.headEulerAngleY ?? 0;
    final pitch = face.headEulerAngleX ?? 0;
    final left = face.leftEyeOpenProbability;
    final right = face.rightEyeOpenProbability;

    switch (_step) {
      case _Step.blink:
        if (left == null || right == null) return _setHint('Look at the camera');
        if (left > 0.7 && right > 0.7) {
          if (_sawClosed) return _next();
          _sawOpen = true;
        } else if (_sawOpen && left < 0.25 && right < 0.25) {
          _sawClosed = true;
        }
        return _setHint('');
      case _Step.turnA:
        if (yaw.abs() >= _turnDeg) {
          final sign = yaw.sign;
          final photo = await _capture((f) => (f.headEulerAngleY ?? 0).abs() >= _turnCheckDeg && (f.headEulerAngleY ?? 0).sign == sign);
          if (photo == null) return _setHint('Hold your head turned while the photo is taken');
          _firstTurnSign = sign;
          _sideA = photo.$1;
          return _next();
        }
        return _setHint(yaw.abs() >= 8 ? 'Turn a bit more' : '');
      case _Step.turnB:
        if (yaw.abs() >= _turnDeg && yaw.sign == -_firstTurnSign) {
          final photo = await _capture((f) => (f.headEulerAngleY ?? 0).abs() >= _turnCheckDeg && (f.headEulerAngleY ?? 0).sign == -_firstTurnSign);
          if (photo == null) return _setHint('Hold your head turned while the photo is taken');
          _sideB = photo.$1;
          return _next();
        }
        return _setHint(yaw.abs() >= _turnDeg
            ? 'Now the OTHER side'
            : (yaw.abs() >= 8 && yaw.sign == -_firstTurnSign ? 'Turn a bit more' : ''));
      case _Step.straight:
        final eyesOpen = (left ?? 1) > 0.6 && (right ?? 1) > 0.6;
        if (yaw.abs() <= _straightDeg && pitch.abs() <= 12 && eyesOpen) {
          _straightSince ??= DateTime.now();
          if (DateTime.now().difference(_straightSince!) < const Duration(milliseconds: 600)) {
            return _setHint('Hold still...');
          }
          final photo = await _capture((f) => (f.headEulerAngleY ?? 0).abs() <= 12);
          if (photo == null) {
            _straightSince = null;
            return _setHint('Look straight at the camera and hold still');
          }
          _selfie = photo.$1;
          _selfieBytes = photo.$2;
          return _next();
        }
        _straightSince = null;
        return _setHint(eyesOpen ? 'Look straight at the camera' : 'Keep your eyes open');
      case _Step.done:
        return;
    }
  }

  /// Takes a photo and checks it again with ML Kit ([ok] on its one face).
  /// Returns (data URL, bytes) or null if the photo doesn't pass.
  Future<(String, Uint8List)?> _capture(bool Function(Face) ok) async {
    final camera = _camera;
    if (camera == null) return null;
    _capturing = true;
    try {
      await camera.stopImageStream();
      final file = await camera.takePicture();
      final faces = await _detector.processImage(InputImage.fromFilePath(file.path));
      final bytes = await file.readAsBytes();
      try {
        await File(file.path).delete();
      } catch (_) {}
      // The saved photo can be stored rotated, so ML Kit may not find the
      // face in it; the server checks every photo anyway. Only reject a
      // photo that clearly shows the wrong pose or more than one face.
      if (faces.length > 1 || (faces.length == 1 && !ok(faces.first))) return null;
      return ('data:image/jpeg;base64,${base64Encode(bytes)}', bytes);
    } catch (_) {
      return null;
    } finally {
      if (mounted && _error == null && _step != _Step.done) {
        try {
          await camera.startImageStream(_onFrame);
        } catch (_) {}
      }
      _capturing = false;
    }
  }

  Future<void> _next() async {
    if (!mounted) return;
    setState(() {
      _stepIndex++;
      _hint = '';
      _straightSince = null;
    });
    if (_step == _Step.done) {
      _timer?.cancel();
      final camera = _camera;
      if (camera != null && camera.value.isStreamingImages) {
        try {
          await camera.stopImageStream();
        } catch (_) {}
      }
      if (!mounted) return;
      Navigator.pop(
        context,
        FaceCheckResult(
          selfie: _selfie!,
          sideA: _sideA!,
          sideB: _sideB!,
          selfieBytes: _selfieBytes!,
          consentAt: _consentAt ?? DateTime.now(),
        ),
      );
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _camera?.dispose();
    _detector.close();
    super.dispose();
  }

  String get _instruction => switch (_step) {
        _Step.blink => 'Blink slowly',
        _Step.turnA => 'Turn your head slowly to one side',
        _Step.turnB => 'Now turn your head to the other side',
        _Step.straight => 'Look straight at the camera',
        _Step.done => 'Done',
      };

  Widget _consentPoint(IconData icon, String text) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 20, color: _green),
            const SizedBox(width: 12),
            Expanded(child: Text(tr(text), style: const TextStyle(fontSize: 13, height: 1.4, color: Color(0xFF334155)))),
          ],
        ),
      );

  /// Asked before the camera opens.
  Widget _buildConsent() {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF0F172A),
        elevation: 0,
        title: Text(tr('Live Face Check'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const Center(child: Icon(LucideIcons.scanFace, size: 56, color: _green)),
            const SizedBox(height: 12),
            Text(
              tr('Allow a live selfie to verify it is really you'),
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: Color(0xFF0F172A)),
            ),
            const SizedBox(height: 8),
            Text(
              tr('To stop fake accounts, SwkHarvest checks that a real person is registering and that they are the person on the MyKAD.'),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, color: Color(0xFF64748B), height: 1.4),
            ),
            const SizedBox(height: 20),
            _consentPoint(LucideIcons.camera, 'We will use your front camera. You will be asked to blink and turn your head - this shows you are a live person, not a photo or a video.'),
            _consentPoint(LucideIcons.userCheck, 'Three photos of your face are taken and compared with the photo on your MyKAD.'),
            _consentPoint(LucideIcons.server, 'The check runs on SwkHarvest\'s own server. Your photos are not shared with anyone else.'),
            _consentPoint(LucideIcons.trash2, 'The check is automatic and the photos are deleted as soon as it is finished.'),
            _consentPoint(LucideIcons.shieldCheck, 'Used only to verify your account (PDPA 2010). You can stop at any time; you can still browse and chat, but you can\'t buy or sell until you are verified.'),
            const SizedBox(height: 8),
            InkWell(
              onTap: () => setState(() => _agreeTicked = !_agreeTicked),
              borderRadius: BorderRadius.circular(10),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _agreeTicked ? const Color(0xFFECFDF5) : const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: _agreeTicked ? _green : Colors.grey.shade300),
                ),
                child: Row(
                  children: [
                    Icon(_agreeTicked ? Icons.check_box : Icons.check_box_outline_blank, color: _agreeTicked ? _green : Colors.grey),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        tr('I agree that SwkHarvest takes a live selfie and compares it with my MyKAD to verify my account.'),
                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Color(0xFF0F172A)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 48,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: _green,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: _agreeTicked ? _agree : null,
                icon: const Icon(LucideIcons.camera, size: 18),
                label: Text(tr('Agree & Open Camera'), style: const TextStyle(fontWeight: FontWeight.bold)),
              ),
            ),
            const SizedBox(height: 8),
            TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('Not now'))),
            const SizedBox(height: 4),
            Text(
              tr('Your phone will then ask to allow the camera. Choose "Allow".'),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 11, color: Colors.grey),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_consented) return _buildConsent();
    final camera = _camera;
    final ready = camera != null && camera.value.isInitialized;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(tr('Live Face Check'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
      ),
      body: SafeArea(
        child: Column(
          children: [
            const SizedBox(height: 12),
            // Progress: one dot per step.
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < _steps.length; i++)
                  Container(
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    width: i == _stepIndex ? 22 : 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: i < _stepIndex ? _green : (i == _stepIndex ? Colors.white : Colors.white24),
                      borderRadius: BorderRadius.circular(5),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              tr(_error == null ? _instruction : 'Face check stopped'),
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            SizedBox(
              height: 20,
              child: Text(tr(_error ?? _hint), textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFFFCD34D), fontSize: 13)),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: Center(
                child: AspectRatio(
                  aspectRatio: 3 / 4,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (ready)
                        ClipOval(
                          child: FittedBox(
                            fit: BoxFit.cover,
                            child: SizedBox(
                              width: camera.value.previewSize?.height ?? 300,
                              height: camera.value.previewSize?.width ?? 400,
                              child: CameraPreview(camera),
                            ),
                          ),
                        )
                      else if (_error == null)
                        const Center(child: CircularProgressIndicator(color: Colors.white)),
                      IgnorePointer(
                        child: Container(
                          decoration: ShapeDecoration(
                            shape: OvalBorder(side: BorderSide(color: _error == null ? _green : Colors.red, width: 4)),
                          ),
                        ),
                      ),
                      if (_capturing)
                        const Center(child: Icon(LucideIcons.camera, color: Colors.white70, size: 48)),
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: _error != null
                  ? SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(backgroundColor: _green, foregroundColor: Colors.white),
                        onPressed: _start,
                        icon: const Icon(LucideIcons.refreshCw, size: 16),
                        label: Text(tr('Try Again'), style: const TextStyle(fontWeight: FontWeight.bold)),
                      ),
                    )
                  : Text(
                      tr('Good light, no hat or sunglasses, only your face in the camera. Your photos are only used to verify your account.'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white70, fontSize: 12, height: 1.4),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
