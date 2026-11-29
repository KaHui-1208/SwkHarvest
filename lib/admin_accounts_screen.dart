import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'services/api_service.dart';
import 'widgets/center_notice.dart';
import 'l10n/app_lang.dart';

const _green = Color(0xFF059669);
const _ink = Color(0xFF0F172A);
const _muted = Color(0xFF64748B);
const _red = Color(0xFFDC2626);

const _statusLabels = {
  'pending': 'Pending review',
  'rejected': 'Rejected',
  'verified': 'Verified',
  'unverified': 'Unverified',
};

const _actionLabels = {
  'verification.approve': 'Approved verification',
  'verification.reject': 'Rejected verification',
  'user.edit': 'Edited account',
  'user.suspend': 'Suspended account',
  'user.unsuspend': 'Reactivated account',
  'user.delete': 'Deleted account',
};

String _when(Object? at) => (DateTime.tryParse('$at')?.toLocal().toString() ?? '').split('.').first;

void _toast(BuildContext context, String text, {bool error = false}) {
  showCenterNotice(context, SnackBar(content: Text(tr(text)), backgroundColor: error ? Colors.red : _green));
}

/// Admin only (Profile > Manage Accounts). Search every account, then view,
/// edit, suspend / reactivate or delete it. Every action is checked again by
/// the server and written to the audit history.
class AdminAccountsScreen extends StatefulWidget {
  const AdminAccountsScreen({super.key});

  @override
  State<AdminAccountsScreen> createState() => _AdminAccountsScreenState();
}

class _AdminAccountsScreenState extends State<AdminAccountsScreen> {
  final _search = TextEditingController();
  Timer? _debounce;
  bool? _suspended; // null = all
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _users = [];
  int _total = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await ApiService.adminUsers(q: _search.text, suspended: _suspended);
      if (!mounted) return;
      setState(() {
        _users = ((res['users'] as List?) ?? []).map((u) => (u as Map).cast<String, dynamic>()).toList();
        _total = (res['total'] as num?)?.toInt() ?? _users.length;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e is ApiException ? e.message : 'Could not load the accounts.';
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
        title: Text(tr('Manage Accounts'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        actions: [
          IconButton(
            tooltip: tr('Audit history'),
            icon: const Icon(LucideIcons.history),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminAuditScreen())),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
            child: TextField(
              controller: _search,
              decoration: InputDecoration(
                hintText: tr('Search name, email, phone or business'),
                prefixIcon: const Icon(LucideIcons.search, size: 18),
                isDense: true,
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
              ),
              onChanged: (_) {
                _debounce?.cancel();
                _debounce = Timer(const Duration(milliseconds: 400), _load);
              },
            ),
          ),
          SizedBox(
            height: 52,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              children: [
                for (final (label, value) in [('All', null), ('Active', false), ('Suspended', true)])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(tr(label)),
                      selected: _suspended == value,
                      selectedColor: const Color(0xFFD1FAE5),
                      onSelected: (_) {
                        setState(() => _suspended = value);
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
                                child: Text(tr('No accounts found.'), textAlign: TextAlign.center, style: const TextStyle(color: _muted)),
                              ),
                            ])
                          : ListView.separated(
                              padding: const EdgeInsets.all(12),
                              itemCount: _users.length + (_total > _users.length ? 1 : 0),
                              separatorBuilder: (_, _) => const SizedBox(height: 8),
                              itemBuilder: (_, i) => i == _users.length
                                  ? Text(trf('Showing {0} of {1}. Search to narrow the list.', [_users.length, _total]),
                                      textAlign: TextAlign.center, style: const TextStyle(fontSize: 11, color: _muted))
                                  : _userCard(_users[i]),
                            ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _userCard(Map<String, dynamic> u) {
    final business = u['accountType'] == 'business';
    final suspended = u['suspended'] == true;
    final status = (u['verificationStatus'] ?? 'unverified').toString();
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () async {
          final changed = await Navigator.push<bool>(
            context,
            MaterialPageRoute(builder: (_) => _AccountDetailScreen(userId: u['id'].toString())),
          );
          if (changed == true) _load();
        },
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Icon(business ? LucideIcons.building : LucideIcons.user, color: suspended ? _red : _green),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      business && (u['entityName'] ?? '').toString().isNotEmpty ? '${u['entityName']} (${u['name']})' : '${u['name']}',
                      style: const TextStyle(fontWeight: FontWeight.bold, color: _ink),
                    ),
                    const SizedBox(height: 2),
                    Text('${u['email']}', style: const TextStyle(fontSize: 11, color: _muted)),
                    const SizedBox(height: 6),
                    Wrap(spacing: 6, runSpacing: 4, children: [
                      _chip(tr(_statusLabels[status] ?? status), status == 'verified' ? _green : _muted),
                      _chip(tr(u['role'] == 'partner' ? 'Sourcing partner' : 'Farmer'), _muted),
                      if (u['isAdmin'] == true) _chip(tr('Admin'), const Color(0xFF7C3AED)),
                      if (suspended) _chip(tr('Suspended'), _red),
                    ]),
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

Widget _chip(String text, Color color) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(20)),
      child: Text(text, style: TextStyle(fontSize: 10, color: color, fontWeight: FontWeight.w600)),
    );

class _AccountDetailScreen extends StatefulWidget {
  final String userId;

  const _AccountDetailScreen({required this.userId});

  @override
  State<_AccountDetailScreen> createState() => _AccountDetailScreenState();
}

class _AccountDetailScreenState extends State<_AccountDetailScreen> {
  Map<String, dynamic>? _user;
  String? _error;
  bool _busy = false;
  bool _changed = false;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    try {
      final u = await ApiService.adminUser(widget.userId);
      if (mounted) setState(() => _user = u);
    } catch (e) {
      if (mounted) setState(() => _error = e is ApiException ? e.message : 'Could not load the account.');
    }
  }

  /// Runs an admin action, shows the result and reloads the account.
  Future<void> _run(Future<Map<String, dynamic>> Function() action, String done) async {
    setState(() => _busy = true);
    try {
      await action();
      _changed = true;
      if (!mounted) return;
      _toast(context, done);
      await _reload();
    } catch (e) {
      if (mounted) _toast(context, e is ApiException ? e.message : 'Something went wrong.', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<String?> _askReason({required String title, required String hint, required String confirm, bool required = true, Color color = _red}) async {
    final controller = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(tr(title)),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLines: 3,
          decoration: InputDecoration(hintText: tr(hint), border: const OutlineInputBorder()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('Cancel'))),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(tr(confirm), style: TextStyle(color: color, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
    final reason = controller.text.trim();
    controller.dispose();
    if (ok != true) return null;
    if (required && reason.isEmpty) {
      if (mounted) _toast(context, 'A reason is required.', error: true);
      return null;
    }
    return reason;
  }

  Future<void> _edit(Map<String, dynamic> u) async {
    final business = u['accountType'] == 'business';
    final name = TextEditingController(text: '${u['name'] ?? ''}');
    final phone = TextEditingController(text: '${u['phoneNumber'] ?? ''}');
    final division = TextEditingController(text: '${u['division'] ?? ''}');
    final entity = TextEditingController(text: '${u['entityName'] ?? ''}');
    final reason = TextEditingController();
    String role = u['role'] == 'partner' ? 'partner' : 'farmer';
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setDialog) => AlertDialog(
          title: Text(tr('Edit account')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(controller: name, decoration: InputDecoration(labelText: tr('Name'))),
                if (business) TextField(controller: entity, decoration: InputDecoration(labelText: tr('Business name'))),
                TextField(controller: phone, keyboardType: TextInputType.phone, decoration: InputDecoration(labelText: tr('Phone'))),
                TextField(controller: division, decoration: InputDecoration(labelText: tr('Division'))),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: role,
                  decoration: InputDecoration(labelText: tr('Role')),
                  items: [
                    DropdownMenuItem(value: 'farmer', child: Text(tr('Farmer'))),
                    DropdownMenuItem(value: 'partner', child: Text(tr('Sourcing partner'))),
                  ],
                  onChanged: (v) => setDialog(() => role = v ?? role),
                ),
                TextField(controller: reason, decoration: InputDecoration(labelText: tr('Reason (for the audit history)'))),
                const SizedBox(height: 8),
                Text(tr('Verification details (IC / SSM number, documents, status) cannot be edited.'),
                    style: const TextStyle(fontSize: 11, color: _muted)),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('Cancel'))),
            TextButton(onPressed: () => Navigator.pop(c, true), child: Text(tr('Save'), style: const TextStyle(fontWeight: FontWeight.bold))),
          ],
        ),
      ),
    );
    // Only fields that changed are sent.
    final fields = <String, String>{
      if (name.text.trim() != '${u['name'] ?? ''}') 'name': name.text.trim(),
      if (phone.text.trim() != '${u['phoneNumber'] ?? ''}') 'phoneNumber': phone.text.trim(),
      if (division.text.trim() != '${u['division'] ?? ''}') 'division': division.text.trim(),
      if (business && entity.text.trim() != '${u['entityName'] ?? ''}') 'entityName': entity.text.trim(),
      if (role != (u['role'] ?? 'farmer')) 'role': role,
    };
    final why = reason.text.trim();
    for (final c in [name, phone, division, entity, reason]) {
      c.dispose();
    }
    if (ok != true) return;
    if (fields.isEmpty) {
      if (mounted) _toast(context, 'Nothing was changed.', error: true);
      return;
    }
    await _run(() => ApiService.adminEditUser(widget.userId, fields, reason: why), 'Account updated.');
  }

  Future<void> _toggleSuspend(bool suspended) async {
    final reason = await _askReason(
      title: suspended ? 'Reactivate account' : 'Suspend account',
      hint: suspended ? 'Reason (optional)' : 'Reason, e.g. "Reported for fake listings"',
      confirm: suspended ? 'Reactivate' : 'Suspend',
      required: !suspended,
      color: suspended ? _green : _red,
    );
    if (reason == null) return;
    await _run(
      () => ApiService.adminSetSuspended(widget.userId, suspend: !suspended, reason: reason),
      suspended ? 'Account reactivated.' : 'Account suspended. The user has been signed out.',
    );
  }

  Future<void> _delete(Map<String, dynamic> u) async {
    final email = '${u['email']}';
    final reasonCtl = TextEditingController();
    final confirmCtl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(tr('Delete account permanently?')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tr('This removes the account, its documents, listings and requests. Past orders are kept. This cannot be undone. Consider suspending instead.'),
              style: const TextStyle(fontSize: 12, color: _muted),
            ),
            const SizedBox(height: 12),
            TextField(controller: reasonCtl, decoration: InputDecoration(labelText: tr('Reason'))),
            TextField(controller: confirmCtl, decoration: InputDecoration(labelText: trf('Type {0} to confirm', [email]))),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('Cancel'))),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(tr('Delete'), style: const TextStyle(color: _red, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
    final reason = reasonCtl.text.trim();
    final confirm = confirmCtl.text.trim();
    reasonCtl.dispose();
    confirmCtl.dispose();
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      await ApiService.adminDeleteUser(widget.userId, reason: reason, confirmEmail: confirm);
      if (!mounted) return;
      _toast(context, 'Account deleted.');
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      _toast(context, e is ApiException ? e.message : 'Could not delete the account.', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final u = _user;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.pop(context, _changed);
      },
      child: Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBar(
          backgroundColor: Colors.white,
          foregroundColor: _ink,
          elevation: 0,
          title: Text(u == null ? tr('Account') : '${u['name']}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        ),
        body: _error != null
            ? Center(child: Text(tr(_error!)))
            : u == null
                ? const Center(child: CircularProgressIndicator(color: _green))
                : RefreshIndicator(onRefresh: _reload, child: _detail(u)),
      ),
    );
  }

  Widget _detail(Map<String, dynamic> u) {
    final business = u['accountType'] == 'business';
    final suspended = u['suspended'] == true;
    final protected = u['isAdmin'] == true; // the server refuses actions on admins
    final status = (u['verificationStatus'] ?? 'unverified').toString();
    final activity = ((u['activity'] as Map?) ?? const {}).cast<String, dynamic>();
    final audit = ((u['audit'] as List?) ?? []).map((a) => (a as Map).cast<String, dynamic>()).toList();
    final suspension = (u['suspension'] as Map?)?.cast<String, dynamic>();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (suspended)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: _red.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(10)),
            child: Text(
              trf('Suspended {0}: {1}', [_when(suspension?['at']), suspension?['reason'] ?? '']),
              style: const TextStyle(fontSize: 12, color: _red, fontWeight: FontWeight.w600),
            ),
          ),
        _row('Name', u['name']),
        if (business) _row('Business name', u['entityName']),
        _row('Email', u['email']),
        _row('Phone', u['phoneNumber']),
        _row('Division', u['division']),
        _row('Role', u['role'] == 'partner' ? 'Sourcing partner' : 'Farmer'),
        _row('Account type', business ? 'Business' : 'Personal'),
        _row(business ? 'SSM number' : 'MyKad number', u['idNumber']),
        _row('Verification', '${_statusLabels[status] ?? status}${u['verificationLocked'] == true ? '  🔒' : ''}'),
        _row('Verified by', u['verifiedBy']),
        _row('Member since', _when(u['createdAt'])),
        _row('Activity', trf('{0} listings · {1} requests · {2} orders ({3} in progress)',
            [activity['listings'] ?? 0, activity['requests'] ?? 0, activity['orders'] ?? 0, activity['openOrders'] ?? 0])),
        const SizedBox(height: 12),
        if (protected)
          Text(tr('Admin accounts cannot be edited, suspended or deleted here.'), style: const TextStyle(fontSize: 12, color: _muted))
        else
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: _busy ? null : () => _edit(u),
                icon: const Icon(LucideIcons.pencil, size: 16),
                label: Text(tr('Edit')),
              ),
              OutlinedButton.icon(
                onPressed: _busy ? null : () => _toggleSuspend(suspended),
                icon: Icon(suspended ? LucideIcons.circleCheck : LucideIcons.ban, size: 16, color: suspended ? _green : const Color(0xFFD97706)),
                label: Text(tr(suspended ? 'Reactivate' : 'Suspend')),
              ),
              OutlinedButton.icon(
                onPressed: _busy ? null : () => _delete(u),
                icon: const Icon(LucideIcons.trash2, size: 16, color: _red),
                label: Text(tr('Delete'), style: const TextStyle(color: _red)),
                style: OutlinedButton.styleFrom(side: const BorderSide(color: _red)),
              ),
            ],
          ),
        const SizedBox(height: 20),
        Text(tr('Admin audit history'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
        const SizedBox(height: 6),
        if (audit.isEmpty) Text(tr('No admin actions yet.'), style: const TextStyle(fontSize: 11, color: _muted)),
        for (final a in audit) _AuditTile(entry: a, showTarget: false),
      ],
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

/// One audit history entry.
class _AuditTile extends StatelessWidget {
  final Map<String, dynamic> entry;
  final bool showTarget;

  const _AuditTile({required this.entry, required this.showTarget});

  @override
  Widget build(BuildContext context) {
    final changes = ((entry['changes'] as List?) ?? []).map((c) => (c as Map).cast<String, dynamic>());
    final details = ((entry['details'] as Map?) ?? const {}).cast<String, dynamic>();
    final lines = <String>[
      if (showTarget) '${entry['targetName']} (${entry['targetEmail']})',
      for (final c in changes) '${c['field']}: "${c['from']}" → "${c['to']}"',
      if (details['attempt'] != null) trf('Submission #{0}', [details['attempt']]),
      if ((entry['reason'] ?? '').toString().isNotEmpty) trf('Reason: {0}', [entry['reason']]),
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            trf('{0} · {1} by {2}', [_when(entry['at']), tr(_actionLabels[entry['action']] ?? '${entry['action']}'), entry['adminEmail']]),
            style: const TextStyle(fontSize: 11, color: _ink, fontWeight: FontWeight.w600),
          ),
          for (final l in lines) Text(l, style: const TextStyle(fontSize: 11, color: _muted, height: 1.4)),
        ],
      ),
    );
  }
}

/// Every admin action, newest first (read-only).
class AdminAuditScreen extends StatefulWidget {
  const AdminAuditScreen({super.key});

  @override
  State<AdminAuditScreen> createState() => _AdminAuditScreenState();
}

class _AdminAuditScreenState extends State<AdminAuditScreen> {
  String? _action;
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _entries = [];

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
      final res = await ApiService.adminAudit(action: _action);
      if (!mounted) return;
      setState(() {
        _entries = ((res['entries'] as List?) ?? []).map((e) => (e as Map).cast<String, dynamic>()).toList();
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e is ApiException ? e.message : 'Could not load the audit history.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: _ink,
        elevation: 0,
        title: Text(tr('Audit history'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
      ),
      body: Column(
        children: [
          SizedBox(
            height: 52,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              children: [
                for (final a in [null, ..._actionLabels.keys])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(tr(a == null ? 'All' : _actionLabels[a]!)),
                      selected: _action == a,
                      selectedColor: const Color(0xFFD1FAE5),
                      onSelected: (_) {
                        setState(() => _action = a);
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
                      : _entries.isEmpty
                          ? ListView(children: [
                              Padding(
                                padding: const EdgeInsets.all(32),
                                child: Text(tr('No admin actions yet.'), textAlign: TextAlign.center, style: const TextStyle(color: _muted)),
                              ),
                            ])
                          : ListView(
                              padding: const EdgeInsets.all(16),
                              children: [for (final e in _entries) _AuditTile(entry: e, showTarget: true)],
                            ),
            ),
          ),
        ],
      ),
    );
  }
}
