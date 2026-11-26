import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../face_liveness_screen.dart';
import '../l10n/app_lang.dart';

const _green = Color(0xFF059669);

/// "Live face check" box for Personal (MyKad) verification, used at
/// registration and in Profile > Verification. Tapping it opens
/// [FaceLivenessScreen]; [onDone] gets the result.
class FaceCheckCard extends StatelessWidget {
  final FaceCheckResult? result;
  final bool enabled;
  final ValueChanged<FaceCheckResult> onDone;

  const FaceCheckCard({super.key, required this.result, required this.onDone, this.enabled = true});

  Future<void> _open(BuildContext context) async {
    final res = await Navigator.push<FaceCheckResult>(
      context,
      MaterialPageRoute(builder: (_) => const FaceLivenessScreen()),
    );
    if (res != null) onDone(res);
  }

  @override
  Widget build(BuildContext context) {
    if (!FaceLivenessScreen.isSupported) {
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: const Color(0xFFFFFBEB), borderRadius: BorderRadius.circular(12)),
        child: Row(
          children: [
            const Icon(LucideIcons.info, size: 18, color: Color(0xFFB45309)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                tr('The live face check needs the SwkHarvest phone app. You can still register here and finish verifying later on your phone (Profile > Verification).'),
                style: const TextStyle(fontSize: 11, color: Color(0xFF92400E)),
              ),
            ),
          ],
        ),
      );
    }
    final done = result != null;
    return InkWell(
      onTap: enabled ? () => _open(context) : null,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: done ? const Color(0xFFECFDF5) : const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: done ? _green : Colors.grey.shade300, width: done ? 1.5 : 1),
        ),
        child: Row(
          children: [
            ClipOval(
              child: SizedBox(
                width: 52,
                height: 52,
                child: done
                    ? Image.memory(result!.selfieBytes, fit: BoxFit.cover)
                    : Container(color: const Color(0xFFE2E8F0), child: const Icon(LucideIcons.scanFace, color: _green, size: 26)),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(tr(done ? 'Live face check done ✓' : 'Live face check *'),
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: done ? _green : const Color(0xFF0F172A))),
                  const SizedBox(height: 2),
                  Text(
                    tr(done
                        ? 'We will compare your face with your MyKAD photo after you submit. Tap to redo.'
                        : 'Blink and turn your head when asked. We compare your face with your MyKAD photo.'),
                    style: const TextStyle(fontSize: 10.5, color: Colors.grey),
                  ),
                ],
              ),
            ),
            Icon(done ? LucideIcons.refreshCw : LucideIcons.chevronRight, size: 18, color: _green),
          ],
        ),
      ),
    );
  }
}
