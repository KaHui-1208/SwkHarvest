import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'location_picker_screen.dart';
import 'sarawak_divisions.dart';
import 'services/api_service.dart';
import 'widgets/center_notice.dart';
import 'l10n/app_lang.dart';

const _green = Color(0xFF059669);
const _ink = Color(0xFF0F172A);
const _muted = Color(0xFF64748B);
const _line = Color(0xFFE2E8F0);

const List<String> kAddressLabels = ['Home', 'Work', 'Farm', 'Other'];

IconData addressLabelIcon(String? label) {
  switch (label) {
    case 'Work':
      return LucideIcons.briefcase;
    case 'Farm':
      return LucideIcons.sprout;
    case 'Other':
      return LucideIcons.mapPin;
    default:
      return LucideIcons.home;
  }
}

/// The user's saved delivery addresses.
///
/// With [selectMode] it works like a "Deliver to" picker: tapping an
/// address closes the screen and returns it. Otherwise it is the address
/// book from the Profile tab (add, edit, delete, set default).
class AddressBookScreen extends StatefulWidget {
  final String email;
  final String defaultRecipientName;
  final String defaultPhone;
  final bool selectMode;
  final String? selectedId;

  const AddressBookScreen({
    super.key,
    required this.email,
    this.defaultRecipientName = '',
    this.defaultPhone = '',
    this.selectMode = false,
    this.selectedId,
  });

  @override
  State<AddressBookScreen> createState() => _AddressBookScreenState();
}

class _AddressBookScreenState extends State<AddressBookScreen> {
  List<Map<String, dynamic>> _addresses = [];
  bool _isLoading = true;
  bool _isSaving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final account = await ApiService.getMyAccount(widget.email);
      final list = account['addresses'];
      if (!mounted) return;
      setState(() {
        _addresses = list is List ? list.whereType<Map<String, dynamic>>().toList() : [];
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e is ApiException ? e.message : 'Could not load your addresses.';
        _isLoading = false;
      });
    }
  }

  /// Saves [next] as the whole address book. Returns true on success.
  Future<bool> _save(List<Map<String, dynamic>> next, String doneMessage) async {
    setState(() => _isSaving = true);
    try {
      final saved = await ApiService.saveAddresses(widget.email, next);
      if (!mounted) return false;
      setState(() {
        _addresses = saved;
        _isSaving = false;
      });
      showCenterNotice(context, SnackBar(content: Text(tr(doneMessage)), backgroundColor: _green));
      return true;
    } catch (e) {
      if (!mounted) return false;
      setState(() => _isSaving = false);
      showCenterNotice(
        context,
        SnackBar(
          content: Text(tr(e is ApiException ? e.message : 'Could not save. Please try again.')),
          backgroundColor: Colors.red,
        ),
      );
      return false;
    }
  }

  Future<void> _openForm({Map<String, dynamic>? existing}) async {
    final result = await Navigator.push<Map<String, dynamic>>(
      context,
      MaterialPageRoute(
        builder: (_) => AddressFormScreen(
          initial: existing,
          defaultRecipientName: widget.defaultRecipientName,
          defaultPhone: widget.defaultPhone,
          // The first address is always the default.
          forceDefault: _addresses.isEmpty || (existing != null && _addresses.length == 1),
        ),
      ),
    );
    if (result == null) return;

    final next = _addresses.map((a) => Map<String, dynamic>.from(a)).toList();
    String message;
    if (result['_delete'] == true) {
      next.removeWhere((a) => a['id'] == existing?['id']);
      message = 'Address deleted';
    } else if (existing == null) {
      next.add(result);
      message = 'Address added';
    } else {
      final i = next.indexWhere((a) => a['id'] == existing['id']);
      if (i != -1) next[i] = {...result, 'id': existing['id']};
      message = 'Address updated';
    }
    // Only one default: the one just marked, if any.
    if (result['isDefault'] == true && result['_delete'] != true) {
      for (final a in next) {
        final same = existing == null ? identical(a, result) : a['id'] == existing['id'];
        a['isDefault'] = same;
      }
    }

    final ok = await _save(next, message);
    // Picking a brand-new address at checkout uses it straight away.
    if (ok && widget.selectMode && existing == null && mounted) {
      final added = _addresses.lastWhere((_) => true, orElse: () => {});
      if (added.isNotEmpty) Navigator.pop(context, added);
    }
  }

  Future<void> _setDefault(Map<String, dynamic> address) async {
    final next = _addresses
        .map((a) => {...a, 'isDefault': a['id'] == address['id']})
        .toList();
    await _save(next, 'Default address updated');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF1F5F9),
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: _ink,
        elevation: 0,
        title: Text(
          tr(widget.selectMode ? 'Select Delivery Address' : 'My Addresses'),
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
        ),
        bottom: const PreferredSize(preferredSize: Size.fromHeight(1), child: Divider(color: _line, height: 1)),
      ),
      body: _buildBody(),
      bottomNavigationBar: _isLoading || _error != null
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: OutlinedButton.icon(
                  onPressed: _isSaving || _addresses.length >= 10 ? null : () => _openForm(),
                  icon: const Icon(LucideIcons.plus, size: 16),
                  label: Text(
                    tr(_addresses.length >= 10 ? 'Up to 10 addresses' : 'Add New Address'),
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _green,
                    side: const BorderSide(color: _green),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
            ),
    );
  }

  Widget _buildBody() {
    if (_isLoading) return const Center(child: CircularProgressIndicator(color: _green));
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(tr(_error!), style: const TextStyle(color: _muted)),
            const SizedBox(height: 12),
            OutlinedButton(onPressed: _load, child: Text(tr('Retry'))),
          ],
        ),
      );
    }
    if (_addresses.isEmpty) {
      return Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(LucideIcons.mapPin, size: 40, color: Color(0xFF94A3B8)),
              SizedBox(height: 12),
              Text(tr('No saved addresses yet'), style: TextStyle(fontWeight: FontWeight.bold, color: _muted)),
              SizedBox(height: 4),
              Text(
                tr('Add your home, work or farm address so you can pick it quickly at checkout.'),
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
            ],
          ),
        ),
      );
    }

    return Stack(
      children: [
        ListView.separated(
          padding: const EdgeInsets.symmetric(vertical: 12),
          itemCount: _addresses.length,
          separatorBuilder: (context, index) => const SizedBox(height: 8),
          itemBuilder: (_, i) => _buildAddressCard(_addresses[i]),
        ),
        if (_isSaving)
          const Positioned.fill(
            child: ColoredBox(
              color: Color(0x66FFFFFF),
              child: Center(child: CircularProgressIndicator(color: _green)),
            ),
          ),
      ],
    );
  }

  Widget _buildAddressCard(Map<String, dynamic> a) {
    final isDefault = a['isDefault'] == true;
    final selected = widget.selectMode && a['id']?.toString() == widget.selectedId;
    final phone = (a['phone'] ?? '').toString();
    final division = (a['division'] ?? '').toString();

    return Material(
      color: Colors.white,
      child: InkWell(
        onTap: widget.selectMode ? () => Navigator.pop(context, a) : () => _openForm(existing: a),
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 14, 12, 14),
          decoration: BoxDecoration(
            border: Border(left: BorderSide(color: selected ? _green : Colors.transparent, width: 3)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2, right: 10),
                child: widget.selectMode
                    ? Icon(
                        selected ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                        size: 20,
                        color: selected ? _green : const Color(0xFF94A3B8),
                      )
                    : Icon(addressLabelIcon(a['label']?.toString()), size: 18, color: _green),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: (a['recipientName'] ?? '').toString(),
                            style: const TextStyle(fontWeight: FontWeight.bold, color: _ink),
                          ),
                          if (phone.isNotEmpty)
                            TextSpan(text: '  |  $phone', style: const TextStyle(color: _muted)),
                        ],
                      ),
                      style: const TextStyle(fontSize: 13),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      tr((a['address'] ?? '').toString()),
                      style: const TextStyle(fontSize: 12, color: Color(0xFF334155), height: 1.35),
                    ),
                    if (division.isNotEmpty)
                      Text(tr(division), style: const TextStyle(fontSize: 12, color: Color(0xFF334155))),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        if (isDefault) _tag('Default', const Color(0xFFDC2626)),
                        _tag((a['label'] ?? 'Home').toString(), _muted),
                        if (!isDefault && !widget.selectMode)
                          GestureDetector(
                            onTap: _isSaving ? null : () => _setDefault(a),
                            child: _tag('Set as default', _green, filled: false),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              TextButton(
                onPressed: _isSaving ? null : () => _openForm(existing: a),
                style: TextButton.styleFrom(minimumSize: const Size(40, 24), padding: const EdgeInsets.symmetric(horizontal: 6)),
                child: Text(tr('Edit'), style: TextStyle(fontSize: 12, color: _green, fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tag(String text, Color color, {bool filled = false}) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
        decoration: BoxDecoration(
          color: filled ? color : Colors.transparent,
          borderRadius: BorderRadius.circular(3),
          border: Border.all(color: color),
        ),
        child: Text(tr(text), style: TextStyle(fontSize: 10, color: filled ? Colors.white : color, fontWeight: FontWeight.w600)),
      );
}

/// Add / edit one address. Pops with the address map, `{'_delete': true}`
/// to delete it, or null when cancelled.
class AddressFormScreen extends StatefulWidget {
  final Map<String, dynamic>? initial;
  final String defaultRecipientName;
  final String defaultPhone;
  final bool forceDefault;

  const AddressFormScreen({
    super.key,
    this.initial,
    this.defaultRecipientName = '',
    this.defaultPhone = '',
    this.forceDefault = false,
  });

  @override
  State<AddressFormScreen> createState() => _AddressFormScreenState();
}

class _AddressFormScreenState extends State<AddressFormScreen> {
  late final TextEditingController _name;
  late final TextEditingController _phone;
  late final TextEditingController _address;
  late String _label;
  String? _division;
  double? _lat;
  double? _lng;
  late bool _isDefault;
  bool _triedSave = false;

  bool get _isEdit => widget.initial != null;

  @override
  void initState() {
    super.initState();
    final a = widget.initial ?? {};
    _name = TextEditingController(text: (a['recipientName'] ?? widget.defaultRecipientName).toString());
    _phone = TextEditingController(text: (a['phone'] ?? widget.defaultPhone).toString());
    _address = TextEditingController(text: (a['address'] ?? '').toString());
    _label = kAddressLabels.contains(a['label']) ? a['label'] as String : 'Home';
    _division = matchSarawakDivision(a['division']?.toString());
    _lat = (a['lat'] as num?)?.toDouble();
    _lng = (a['lng'] as num?)?.toDouble();
    _isDefault = widget.forceDefault || a['isDefault'] == true;
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _address.dispose();
    super.dispose();
  }

  Future<void> _pickOnMap() async {
    final picked = await Navigator.push<PickedLocation>(
      context,
      MaterialPageRoute(
        builder: (_) => LocationPickerScreen(
          title: tr('Address location'),
          confirmLabel: 'Use pinned location',
          currentLocationLabel: 'Use my current location',
        ),
      ),
    );
    if (picked == null) return;
    setState(() {
      _lat = picked.lat;
      _lng = picked.lng;
      if (picked.label.isNotEmpty && _address.text.trim().isEmpty) _address.text = picked.label;
      _division ??= matchSarawakDivision(picked.label);
    });
  }

  void _submit() {
    setState(() => _triedSave = true);
    final missing = <String>[
      if (_name.text.trim().isEmpty) 'recipient name',
      if (_address.text.trim().isEmpty) 'address details',
      if (_lat == null || _lng == null) 'map pin',
    ];
    if (missing.isNotEmpty) {
      showCenterNotice(
        context,
        SnackBar(content: Text(trf('Please add the {0}.', [missing.join(', ')])), backgroundColor: Colors.red),
      );
      return;
    }
    Navigator.pop(context, <String, dynamic>{
      'label': _label,
      'recipientName': _name.text.trim(),
      'phone': _phone.text.trim(),
      'address': _address.text.trim(),
      'division': _division ?? '',
      'lat': _lat,
      'lng': _lng,
      'isDefault': _isDefault,
    });
  }

  Future<void> _confirmDelete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(tr('Delete this address?')),
        content: Text(tr(_address.text.trim())),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('Cancel'))),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(tr('Delete'), style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    if (ok == true && mounted) Navigator.pop(context, <String, dynamic>{'_delete': true});
  }

  InputDecoration _dec(String label, {String? hint, String? error, IconData? icon}) => InputDecoration(
        labelText: label,
        hintText: hint,
        errorText: error,
        prefixIcon: icon == null ? null : Icon(icon, size: 16),
        border: const OutlineInputBorder(),
        isDense: true,
      );

  @override
  Widget build(BuildContext context) {
    final hasPin = _lat != null && _lng != null;
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: _ink,
        elevation: 0.5,
        title: Text(tr(_isEdit ? 'Edit Address' : 'New Address'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(tr('CONTACT'), style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.grey, letterSpacing: 0.8)),
          const SizedBox(height: 8),
          TextField(
            controller: _name,
            textCapitalization: TextCapitalization.words,
            decoration: _dec('Recipient Name *',
                icon: LucideIcons.user, error: _triedSave && _name.text.trim().isEmpty ? 'Required' : null),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            decoration: _dec('Phone Number', hint: 'e.g. +60123456789', icon: LucideIcons.phone),
          ),
          const SizedBox(height: 20),
          Text(tr('ADDRESS'), style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.grey, letterSpacing: 0.8)),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            // Re-created when the map fills the division in.
            key: ValueKey(_division),
            initialValue: _division,
            decoration: _dec('Sarawak Division', icon: LucideIcons.map),
            items: kSarawakDivisions.map((d) => DropdownMenuItem(value: d, child: Text(tr(d)))).toList(),
            onChanged: (v) => setState(() => _division = v),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _address,
            minLines: 2,
            maxLines: 4,
            decoration: _dec('Address Details *',
                hint: 'Unit / lot no., street, area, postcode, town',
                icon: LucideIcons.mapPin,
                error: _triedSave && _address.text.trim().isEmpty ? 'Required' : null),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _pickOnMap,
            icon: const Icon(LucideIcons.map, size: 15),
            label: Text(tr(hasPin ? 'Change Pin on Map' : 'Pin Location on Map *'), style: const TextStyle(fontWeight: FontWeight.bold)),
            style: OutlinedButton.styleFrom(
              foregroundColor: _green,
              side: BorderSide(color: _triedSave && !hasPin ? Colors.red : const Color(0xFF6EE7B7)),
              padding: const EdgeInsets.symmetric(vertical: 12),
            ),
          ),
          if (!hasPin)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                tr('The pin is used to work out the delivery fee.'),
                style: TextStyle(fontSize: 11, color: _triedSave ? Colors.red : Colors.grey),
              ),
            )
          else ...[
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LocationPreview(lat: _lat!, lng: _lng!, width: double.infinity, height: 140),
            ),
          ],
          const SizedBox(height: 20),
          Text(tr('LABEL AS'), style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.grey, letterSpacing: 0.8)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: kAddressLabels.map((l) {
              final sel = l == _label;
              return ChoiceChip(
                avatar: Icon(addressLabelIcon(l), size: 14, color: sel ? Colors.white : _muted),
                label: Text(tr(l), style: TextStyle(fontWeight: FontWeight.bold, color: sel ? Colors.white : _ink)),
                selected: sel,
                showCheckmark: false,
                selectedColor: _green,
                backgroundColor: const Color(0xFFF1F5F9),
                onSelected: (_) => setState(() => _label = l),
              );
            }).toList(),
          ),
          const SizedBox(height: 12),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _isDefault,
            activeThumbColor: _green,
            title: Text(tr('Set as default address'), style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
            subtitle: widget.forceDefault
                ? Text(tr('Your only address is always the default'), style: TextStyle(fontSize: 11))
                : Text(tr('Picked first at checkout'), style: TextStyle(fontSize: 11)),
            onChanged: widget.forceDefault ? null : (v) => setState(() => _isDefault = v),
          ),
          if (_isEdit) ...[
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: _confirmDelete,
              icon: const Icon(LucideIcons.trash2, size: 16, color: Colors.red),
              label: Text(tr('Delete Address'), style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
            ),
          ],
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: ElevatedButton(
            onPressed: _submit,
            style: ElevatedButton.styleFrom(
              backgroundColor: _green,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: Text(tr('Save'), style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ),
      ),
    );
  }
}
