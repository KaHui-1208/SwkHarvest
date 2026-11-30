import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'services/api_service.dart';
import 'widgets/center_notice.dart';
import 'l10n/app_lang.dart';

const _green = Color(0xFF059669);
const _ink = Color(0xFF0F172A);
const _muted = Color(0xFF64748B);

const _statuses = ['pending', 'rejected', 'verified', 'unverified'];
const _statusLabels = {
  'pending': 'Pending',
  'rejected': 'Failed',
  'verified': 'Verified',
  'unverified': 'Unverified',
};

/// Admin only (Profile > Review Verifications). Lists accounts by
/// verification status; tap one to see the MyKAD / SSM images and approve or
/// reject it (requirements Part D 5.5). The user gets a bell + push
/// notification with the result.
class AdminReviewScreen extends StatefulWidget {
  const AdminReviewScreen({super.key});

  @override
  State<AdminReviewScreen> createState() => _AdminReviewScreenState();
}

class _AdminReviewScreenState extends State<AdminReviewScreen> {
  String _status = 'pending';
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _users = [];
  Map<String, dynamic> _counts = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await ApiService.adminVerifications(_status);
      if (!mounted) return;
      setState(() {
        _users = ((res['users'] as List?) ?? []).map((u) => (u as Map).cast<String, dynamic>()).toList();
        _counts = (res['counts'] as Map?)?.cast<String, dynamic>() ?? {};
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e is ApiException ? e.message : 'Could not load the list.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: _ink,
        elevation: 0,
        title: Text(tr('Review Verifications'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
      ),
      body: Column(
        children: [
          SizedBox(
            height: 52,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              children: [
                for (final s in _statuses)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(trf('{0} ({1})', [_statusLabels[s], _counts[s] ?? 0])),
                      selected: _status == s,
                      selectedColor: const Color(0xFFD1FAE5),
                      onSelected: (_) {
                        setState(() => _status = s);
                        _load();
                      },
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _load,
              child: _loading
                  ? const Center(child: CircularProgressIndicator(color: _green))
                  : _error != null
                      ? ListView(children: [Padding(padding: const EdgeInsets.all(24), child: Text(tr(_error!), textAlign: TextAlign.center))])
                      : _users.isEmpty
                          ? ListView(children: [
                              Padding(
                                padding: const EdgeInsets.all(32),
                                child: Text(trf('No {0} accounts.', [_statusLabels[_status]!.toLowerCase()]),
                                    textAlign: TextAlign.center, style: const TextStyle(color: _muted)),
                              ),
                            ])
                          : ListView.separated(
                              padding: const EdgeInsets.all(12),
                              itemCount: _users.length,
                              separatorBuilder: (_, _) => const SizedBox(height: 8),
                              itemBuilder: (_, i) => _userCard(_users[i]),
                            ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _userCard(Map<String, dynamic> u) {
    final business = u['accountType'] == 'business';
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () async {
          final changed = await Navigator.push<bool>(
            context,
            MaterialPageRoute(builder: (_) => _ReviewDetailScreen(userId: u['id'].toString())),
          );
          if (changed == true) _load();
        },
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Icon(business ? LucideIcons.building : LucideIcons.user, color: _green),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr(business && (u['entityName'] ?? '').toString().isNotEmpty ? '${u['entityName']} (${u['name']})' : '${u['name']}'),
                      style: const TextStyle(fontWeight: FontWeight.bold, color: _ink),
                    ),
                    const SizedBox(height: 2),
                    Text(trf('{0} {1} · {2}', [business ? 'SSM' : 'MyKad', u['idNumber'], u['email']]),
                        style: const TextStyle(fontSize: 11, color: _muted)),
                    if ((u['verificationNote'] ?? '').toString().isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(tr(u['verificationNote'].toString()), style: const TextStyle(fontSize: 11, color: Color(0xFF92400E))),
                    ],
                  ],
                ),
              ),
              const Icon(LucideIcons.chevronRight, color: _muted, size: 18),
            ],
          ),
        ),
      ),
    );
  }
}

class _ReviewDetailScreen extends StatefulWidget {
  final String userId;

  const _ReviewDetailScreen({required this.userId});

  @override
  State<_ReviewDetailScreen> createState() => _ReviewDetailScreenState();
}

class _ReviewDetailScreenState extends State<_ReviewDetailScreen> {
  Map<String, dynamic>? _user;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    ApiService.adminVerification(widget.userId).then((u) {
      if (mounted) setState(() => _user = u);
    }).catchError((Object e) {
      if (mounted) setState(() => _error = e is ApiException ? e.message : 'Could not load the account.');
    });
  }

  Uint8List? _bytes(String? dataUrl) {
    if (dataUrl == null || dataUrl.isEmpty) return null;
    final comma = dataUrl.indexOf(',');
    try {
      return base64Decode(comma == -1 ? dataUrl : dataUrl.substring(comma + 1));
    } catch (_) {
      return null;
    }
  }

  Future<void> _decide(bool approve) async {
    String reason = '';
    if (!approve) {
      final controller = TextEditingController();
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(tr('Reject verification')),
          content: TextField(
            controller: controller,
            autofocus: true,
            maxLines: 3,
            decoration: InputDecoration(
              hintText: tr('Reason, e.g. "The photo is blurry" or "The name does not match the card"'),
              border: OutlineInputBorder(),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('Cancel'))),
            TextButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text(tr('Reject'), style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      );
      reason = controller.text.trim();
      controller.dispose();
      if (ok != true) return;
      if (reason.isEmpty) {
        if (!mounted) return;
        showCenterNotice(context, SnackBar(content: Text(tr('Give a reason so the user knows what to fix.')), backgroundColor: Colors.red));
        return;
      }
    }
    setState(() => _busy = true);
    try {
      await ApiService.adminDecide(
        widget.userId,
        approve: approve,
        reason: reason,
        attempt: (_user?['verificationAttempt'] as num?)?.toInt(),
      );
      if (!mounted) return;
      showCenterNotice(
        context,
        SnackBar(content: Text(tr(approve ? 'Account approved.' : 'Account rejected.')), backgroundColor: approve ? _green : Colors.red),
      );
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      showCenterNotice(
        context,
        SnackBar(content: Text(tr(e is ApiException ? e.message : 'Could not save the decision.')), backgroundColor: Colors.red),
      );
      // Already decided / resubmitted meanwhile: show the current state.
      if (e is ApiException && e.statusCode == 409) _reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    final u = _user;
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: _ink,
        elevation: 0,
        title: Text(tr(u == null ? 'Account' : u['name'].toString()), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
      ),
      body: _error != null
          ? Center(child: Text(tr(_error!)))
          : u == null
              ? const Center(child: CircularProgressIndicator(color: _green))
              : _detail(u),
    );
  }

  Widget _detail(Map<String, dynamic> u) {
    final business = u['accountType'] == 'business';
    final images = business
        ? [('SSM certificate', _bytes(u['businessCertificate']))]
        : [('MyKAD front', _bytes(u['identityCardFront'])), ('MyKAD back', _bytes(u['identityCardBack']))];
    final history = ((u['history'] as List?) ?? []).map((h) => (h as Map).cast<String, dynamic>()).toList();
    final status = (u['verificationStatus'] ?? '').toString();
    final face = ((u['faceVerification'] as Map?) ?? const {}).cast<String, dynamic>();
    final faceStatus = (face['status'] ?? 'none').toString();
    final distance = face['distance'] as num?;
    // The live photos are only kept until a decision is made.
    final livePhotos = business
        ? const <(String, Uint8List?)>[]
        : [(u['helpRequest'] is Map ? 'Selfie (for help request)' : 'Live selfie', _bytes(u['faceSelfie'])), ('Head turn 1', _bytes(u['faceSideA'])), ('Head turn 2', _bytes(u['faceSideB']))]
            .where((p) => p.$2 != null)
            .toList();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _row('Name', u['name']),
        if (business) _row('Business name', u['entityName']),
        _row(business ? 'SSM number' : 'MyKad number', u['idNumber']),
        _row('Email', u['email']),
        _row('Phone', u['phoneNumber']),
        _row('Division', u['division']),
        _row('Status', _statusLabels[status] ?? status),
        _row('Note', u['verificationNote']),
        // The user asked for help because their camera can't pass the check.
        if (u['helpRequest'] is Map) ...[
          const SizedBox(height: 4),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: const Color(0xFFEFF6FF), borderRadius: BorderRadius.circular(8)),
            child: Text(
              trf('Asked for help: {0}', [
                ((u['helpRequest'] as Map)['note'] ?? '').toString().isEmpty
                    ? tr('the camera could not pass the automatic check')
                    : (u['helpRequest'] as Map)['note'],
              ]),
              style: const TextStyle(fontSize: 12, color: Color(0xFF1E40AF), height: 1.4),
            ),
          ),
          const SizedBox(height: 4),
        ],
        if (!business && faceStatus != 'none') ...[
          _row('Face check', const {
                'checking': 'Checking...',
                'verified': 'Matched',
                'pending': 'Needs review',
                'failed': 'Failed',
              }[faceStatus] ??
              faceStatus),
          _row('Liveness', face['livenessPassed'] == true ? 'Passed (blink + head turns)' : 'Not passed'),
          // Below 0.50 is a clear match, 0.50-0.65 borderline, above 0.65 a different person.
          if (distance != null) _row('Face distance', '${distance.toStringAsFixed(2)}  (match ≤ 0.50 · review ≤ 0.65)'),
          _row('Face note', face['note']),
        ],
        const SizedBox(height: 8),
        Text(
          tr(business
              ? 'Check the SSM number and business name on the certificate. You can also look the number up on SSM e-Info (ssm-einfo.my).'
              : 'Check the photo is a real MyKAD, the name matches and the last 4 digits match the number above.'),
          style: const TextStyle(fontSize: 12, color: _muted, height: 1.4),
        ),
        const SizedBox(height: 12),
        for (final (label, bytes) in images) ...[
          Text(tr(label), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
          const SizedBox(height: 6),
          bytes == null
              ? Text(tr('No image uploaded'), style: TextStyle(color: Colors.red, fontSize: 12))
              : InteractiveViewer(
                  maxScale: 5,
                  child: ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.memory(bytes, fit: BoxFit.contain)),
                ),
          const SizedBox(height: 14),
        ],
        if (livePhotos.isNotEmpty) ...[
          Text(tr('LIVE FACE CHECK - compare with the MyKAD photo'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
          const SizedBox(height: 6),
          Row(
            children: [
              for (final (label, bytes) in livePhotos)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Column(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: AspectRatio(aspectRatio: 3 / 4, child: Image.memory(bytes!, fit: BoxFit.cover)),
                        ),
                        const SizedBox(height: 4),
                        Text(tr(label), style: const TextStyle(fontSize: 10, color: _muted)),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
        ],
        if (history.isNotEmpty) ...[
          Text(tr('History'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
          const SizedBox(height: 6),
          for (final h in history.reversed)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                trf('{0}  ·  ' '{1} by {2}\n{3}', [(DateTime.tryParse('${h['at']}')?.toLocal().toString() ?? '').split('.').first, _statusLabels[h['status']] ?? h['status'], tr((h['by'] ?? '').toString()), h['note'] ?? '']),
                style: const TextStyle(fontSize: 11, color: _muted, height: 1.4),
              ),
            ),
          const SizedBox(height: 12),
        ],
        // One decision per submission: only a pending submission can be
        // approved or rejected (the server enforces this too).
        if (u['canDecide'] == true)
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: OutlinedButton.icon(
                    onPressed: _busy ? null : () => _decide(false),
                    icon: const Icon(LucideIcons.x, size: 16, color: Colors.red),
                    label: Text(tr('Reject'), style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
                    style: OutlinedButton.styleFrom(side: const BorderSide(color: Colors.red)),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: ElevatedButton.icon(
                    onPressed: _busy ? null : () => _decide(true),
                    icon: const Icon(LucideIcons.check, size: 16),
                    label: Text(tr('Approve'), style: TextStyle(fontWeight: FontWeight.bold)),
                    style: ElevatedButton.styleFrom(backgroundColor: _green, foregroundColor: Colors.white, elevation: 0),
                  ),
                ),
              ),
            ],
          )
        else
          _decisionLockedNotice(status),
      ],
    );
  }

  Widget _decisionLockedNotice(String status) {
    final (icon, color, text) = switch (status) {
      'verified' => (LucideIcons.lock, _green, 'Verified. An approved verification is locked and cannot be changed.'),
      'rejected' => (LucideIcons.clock, const Color(0xFF92400E), 'Rejected. Waiting for the user to resubmit corrected documents.'),
      _ => (LucideIcons.info, _muted, 'No documents waiting for review.'),
    };
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(10)),
      child: Row(
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 10),
          Expanded(child: Text(tr(text), style: TextStyle(fontSize: 12, color: color, fontWeight: FontWeight.w600))),
        ],
      ),
    );
  }

  Widget _row(String label, Object? value) {
    final text = (value ?? '').toString();
    if (text.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 110, child: Text(tr(label), style: const TextStyle(fontSize: 12, color: _muted))),
          Expanded(child: Text(tr(text), style: const TextStyle(fontSize: 13, color: _ink, fontWeight: FontWeight.w600))),
        ],
      ),
    );
  }
}
