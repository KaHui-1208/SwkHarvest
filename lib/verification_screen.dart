import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'services/api_service.dart';
import 'widgets/center_notice.dart';
import 'widgets/face_check_card.dart';
import 'face_liveness_screen.dart';
import 'l10n/app_lang.dart';

const _green = Color(0xFF059669);
const _ink = Color(0xFF0F172A);
const _muted = Color(0xFF64748B);

/// Profile > Verification. Shows the account's verification status and lets
/// an unverified / pending / rejected user scan their MyKAD (personal) or SSM
/// certificate (business) again. The server runs the same checks as at
/// registration (requirements Part D 5.1-5.5).
///
/// Pops with the updated account map when the documents were sent.
class VerificationScreen extends StatefulWidget {
  final Map<String, dynamic> account;

  const VerificationScreen({super.key, required this.account});

  @override
  State<VerificationScreen> createState() => _VerificationScreenState();
}

class _VerificationScreenState extends State<VerificationScreen> {
  final _picker = ImagePicker();
  final _idController = TextEditingController();

  Uint8List? _frontBytes, _backBytes, _certBytes;
  String? _frontUrl, _backUrl, _certUrl;
  FaceCheckResult? _face; // Personal accounts: live selfie check
  bool _busy = false;

  bool get _isBusiness => widget.account['accountType'] == 'business';
  String get _status => (widget.account['verificationStatus'] ?? 'unverified').toString();
  String get _faceStatus => (widget.account['faceVerificationStatus'] ?? 'none').toString();

  @override
  void dispose() {
    _idController.dispose();
    super.dispose();
  }

  void _error(String message) =>
      showCenterNotice(context, SnackBar(content: Text(tr(message)), backgroundColor: Colors.red));

  Future<ImageSource?> _chooseSource(String title) async {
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
              leading: const Icon(LucideIcons.camera, color: _green),
              title: Text(tr('Scan with Camera')),
              subtitle: Text(tr('Lay the card flat in good light, fill the frame, avoid glare'),
                  style: TextStyle(fontSize: 11)),
              onTap: () => Navigator.pop(c, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(LucideIcons.image, color: _green),
              title: Text(tr('Choose from Gallery')),
              onTap: () => Navigator.pop(c, ImageSource.gallery),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  /// 0 = MyKAD front, 1 = MyKAD back, 2 = SSM certificate.
  Future<void> _pick(int which) async {
    final title = ['Front of MyKAD', 'Back of MyKAD', 'SSM Registration Certificate'][which];
    final source = await _chooseSource(title);
    if (source == null) return;
    try {
      final picked = await _picker.pickImage(
        source: source,
        preferredCameraDevice: CameraDevice.rear,
        maxWidth: 1600,
        imageQuality: 85,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      if (bytes.lengthInBytes > 7 * 1024 * 1024) return _error('Image is too large. Please choose one under 7 MB.');
      final mime = picked.mimeType ?? (picked.name.toLowerCase().endsWith('.png') ? 'image/png' : 'image/jpeg');
      final url = 'data:$mime;base64,${base64Encode(bytes)}';
      setState(() {
        if (which == 0) {
          _frontBytes = bytes;
          _frontUrl = url;
        } else if (which == 1) {
          _backBytes = bytes;
          _backUrl = url;
        } else {
          _certBytes = bytes;
          _certUrl = url;
        }
      });
    } on PlatformException catch (e) {
      _error(e.code == 'camera_access_denied'
          ? 'Camera access is turned off. Allow the camera for SwkHarvest in your phone Settings, or choose from the gallery.'
          : 'Could not get the image. Please try again.');
    } catch (_) {
      _error('Could not get the image. Please try again.');
    }
  }

  Future<void> _submit() async {
    final id = _idController.text.trim();
    if (id.isEmpty) return _error(_isBusiness ? 'Enter your SSM registration number.' : 'Enter your 12-digit MyKad number.');
    if (_isBusiness ? _certUrl == null : (_frontUrl == null || _backUrl == null)) {
      return _error(_isBusiness ? 'Scan your SSM certificate.' : 'Scan both the front and the back of your MyKAD.');
    }
    if (!_isBusiness && FaceLivenessScreen.isSupported && _face == null) {
      // Open the live selfie straight away, then send everything.
      final result = await FaceLivenessScreen.open(context);
      if (!mounted) return;
      if (result == null) return _error('Please complete the live face check.');
      setState(() => _face = result);
    }
    setState(() => _busy = true);
    try {
      final res = await ApiService.resubmitVerification(
        idNumber: id,
        icFront: _frontUrl,
        icBack: _backUrl,
        certificate: _certUrl,
        face: _isBusiness ? null : _face?.toJson(),
      );
      if (!mounted) return;
      final account = (res['account'] as Map?)?.cast<String, dynamic>() ?? {};
      final verified = account['verificationStatus'] == 'verified';
      showCenterNotice(
        context,
        SnackBar(
          content: Text(tr((res['message'] ?? 'Documents sent.').toString())),
          backgroundColor: verified ? _green : const Color(0xFFB45309),
        ),
      );
      Navigator.pop(context, account);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      _error(e is ApiException ? e.message : 'Could not send your documents. Please try again.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final note = (widget.account['verificationNote'] ?? '').toString();
    final (Color bg, Color fg, IconData icon, String label) = switch (_status) {
      'verified' => (const Color(0xFFECFDF5), const Color(0xFF047857), LucideIcons.badgeCheck, 'Verified'),
      // The background face check is still running (see backend faceJobs.js).
      'pending' when _faceStatus == 'checking' =>
        (const Color(0xFFEFF6FF), const Color(0xFF1D4ED8), LucideIcons.scanFace, 'Checking your face...'),
      'pending' => (const Color(0xFFFFFBEB), const Color(0xFFB45309), LucideIcons.clock, 'Pending admin review'),
      'rejected' => (const Color(0xFFFEF2F2), const Color(0xFFB91C1C), LucideIcons.xCircle, 'Verification failed'),
      _ => (const Color(0xFFF1F5F9), _muted, LucideIcons.shieldAlert, 'Not verified'),
    };
    // Not while the face check is still running (its result is on the way).
    final canRescan = _status != 'verified' && _faceStatus != 'checking';

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: _ink,
        elevation: 0,
        title: Text(tr('Verification'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(icon, color: fg, size: 22),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(tr(label), style: TextStyle(fontWeight: FontWeight.bold, color: fg, fontSize: 15)),
                        if (note.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(tr(note), style: TextStyle(color: fg, fontSize: 12, height: 1.4)),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Text(
              tr('Only verified accounts can post listings and requests, send deal proposals and accept deals. ' 'You can still browse, chat and buy.'),
              style: TextStyle(fontSize: 12, color: _muted, height: 1.4),
            ),
            if (canRescan) ...[
              const SizedBox(height: 24),
              Text(
                tr(_isBusiness ? 'SCAN YOUR SSM CERTIFICATE AGAIN' : 'SCAN YOUR MyKAD AGAIN'),
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.grey),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _idController,
                enabled: !_busy,
                keyboardType: _isBusiness ? TextInputType.text : TextInputType.number,
                decoration: InputDecoration(
                  labelText: _isBusiness ? 'SSM registration number' : 'MyKad number',
                  hintText: _isBusiness ? 'e.g. 202201048821' : 'e.g. 950212-13-5819',
                  prefixIcon: const Icon(LucideIcons.hash, size: 18),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
              const SizedBox(height: 12),
              if (_isBusiness)
                _imageBox('SSM Certificate', _certBytes, () => _pick(2))
              else ...[
                _imageBox('Front of MyKAD', _frontBytes, () => _pick(0)),
                const SizedBox(height: 10),
                _imageBox('Back of MyKAD', _backBytes, () => _pick(1)),
                const SizedBox(height: 10),
                FaceCheckCard(result: _face, enabled: !_busy, onDone: (r) => setState(() => _face = r)),
              ],
              const SizedBox(height: 20),
              SizedBox(
                height: 48,
                child: ElevatedButton(
                  onPressed: _busy ? null : _submit,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _green,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  child: _busy
                      ? Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            SizedBox(width: 18, height: 18, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2)),
                            SizedBox(width: 10),
                            Text(tr('Reading your documents...')),
                          ],
                        )
                      : Text(tr('Send for Verification'), style: TextStyle(fontWeight: FontWeight.bold)),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _imageBox(String label, Uint8List? bytes, VoidCallback onTap) {
    final has = bytes != null;
    return InkWell(
      onTap: _busy ? null : onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: has ? _green : Colors.grey.shade300, width: has ? 1.5 : 1),
        ),
        child: Column(
          children: [
            Row(
              children: [
                Icon(has ? LucideIcons.checkCircle2 : LucideIcons.camera, size: 18, color: has ? _green : Colors.grey),
                const SizedBox(width: 8),
                Text(tr(label), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                const Spacer(),
                Text(tr(has ? 'Replace' : 'Tap to scan or upload'),
                    style: const TextStyle(color: _green, fontSize: 11, fontWeight: FontWeight.bold)),
              ],
            ),
            if (has) ...[
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.memory(bytes, height: 110, width: double.infinity, fit: BoxFit.cover),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
