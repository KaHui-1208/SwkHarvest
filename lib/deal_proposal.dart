import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'l10n/app_lang.dart';

// Deal proposals sent inside a chat: the seller fills in the offer with
// [showDealProposalSheet], and both sides see it as a [DealCard] that the
// buyer can accept or reject.

const _green = Color(0xFF059669);
const _slate = Color(0xFF0F172A);
const _muted = Color(0xFF64748B);

/// Units a deal can be priced in. Must match DEAL_UNITS in chatRoutes.js.
const dealUnits = ['kg', 'g', 'tonne', 'pcs', 'bundle', 'crate', 'sack'];

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

String _dealDate(DateTime d) => '${_weekdays[d.weekday - 1]}, ${d.day} ${_months[d.month - 1]} ${d.year}';

/// "1,234.50"
String _money(num value) {
  final parts = value.toStringAsFixed(2).split('.');
  final whole = parts[0].replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
  return '$whole.${parts[1]}';
}

/// "500", "2.5"
String _qty(num value) => value == value.roundToDouble() ? value.toInt().toString() : value.toString();

/// Opens the "Propose Deal" form. Returns the deal to send
/// ({item, quantity, unit, pricePerUnit, totalPrice, method, date}), or null if
/// the seller closed it. [lockedItem] (the linked sourcing request's title)
/// fills the item and stops it from being changed.
Future<Map<String, dynamic>?> showDealProposalSheet(BuildContext context, {String? lockedItem}) {
  return showModalBottomSheet<Map<String, dynamic>>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _DealProposalSheet(lockedItem: lockedItem),
  );
}

class _DealProposalSheet extends StatefulWidget {
  final String? lockedItem;

  const _DealProposalSheet({this.lockedItem});

  @override
  State<_DealProposalSheet> createState() => _DealProposalSheetState();
}

class _DealProposalSheetState extends State<_DealProposalSheet> {
  final _formKey = GlobalKey<FormState>();
  final _item = TextEditingController();
  final _quantity = TextEditingController();
  final _price = TextEditingController();
  final _total = TextEditingController();
  String _unit = 'kg';
  String? _method;
  DateTime? _date;
  bool _dateMissing = false;
  // Once the seller types their own total, stop overwriting it.
  bool _totalEdited = false;

  static final _decimal = FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}'));

  bool get _itemLocked => (widget.lockedItem ?? '').isNotEmpty;

  @override
  void initState() {
    super.initState();
    if (_itemLocked) _item.text = widget.lockedItem!;
    _quantity.addListener(_recalculateTotal);
    _price.addListener(_recalculateTotal);
  }

  @override
  void dispose() {
    _item.dispose();
    _quantity.dispose();
    _price.dispose();
    _total.dispose();
    super.dispose();
  }

  void _recalculateTotal() {
    if (_totalEdited) return;
    final qty = double.tryParse(_quantity.text);
    final price = double.tryParse(_price.text);
    _total.text = qty != null && price != null ? (qty * price).toStringAsFixed(2) : '';
  }

  Future<void> _pickDate() async {
    final today = DateUtils.dateOnly(DateTime.now());
    final picked = await showDatePicker(
      context: context,
      initialDate: _date ?? today,
      firstDate: today,
      lastDate: today.add(const Duration(days: 365)),
      helpText: 'Delivery / collection date',
    );
    if (picked != null) {
      setState(() {
        _date = picked;
        _dateMissing = false;
      });
    }
  }

  void _submit() {
    final formOk = _formKey.currentState!.validate();
    setState(() => _dateMissing = _date == null);
    if (!formOk || _method == null || _date == null) return;

    Navigator.pop(context, {
      'item': _item.text.trim(),
      'quantity': double.parse(_quantity.text),
      'unit': _unit,
      'pricePerUnit': double.parse(_price.text),
      'totalPrice': double.parse(_total.text),
      'method': _method,
      // Noon local time, so the calendar day survives timezone conversion.
      'date': DateTime(_date!.year, _date!.month, _date!.day, 12).toUtc().toIso8601String(),
    });
  }

  String? _positive(String? v, String what) {
    final n = double.tryParse(v ?? '');
    if (n == null || n <= 0) return trf('Enter {0}', [what]);
    return null;
  }

  InputDecoration _decoration(String label, {String? prefix, String? suffix, String? helper}) => InputDecoration(
        labelText: label,
        prefixText: prefix,
        suffixText: suffix,
        helperText: helper,
        border: const OutlineInputBorder(),
        isDense: true,
      );

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(16, 12, 16, MediaQuery.of(context).viewInsets.bottom + 20),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 5,
                  decoration: BoxDecoration(color: const Color(0xFFCBD5E1), borderRadius: BorderRadius.circular(10)),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  const Icon(LucideIcons.fileSignature, color: _green, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(tr('PROPOSE DEAL'), style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: _slate)),
                  ),
                  IconButton(icon: const Icon(LucideIcons.x, size: 20), onPressed: () => Navigator.pop(context)),
                ],
              ),
              const Divider(),
              const SizedBox(height: 8),
              TextFormField(
                controller: _item,
                readOnly: _itemLocked,
                maxLength: _itemLocked ? null : 120,
                textCapitalization: TextCapitalization.sentences,
                style: _itemLocked ? const TextStyle(color: _muted) : null,
                decoration: _decoration(
                  'Item / produce',
                  helper: _itemLocked ? "From the buyer's sourcing request" : 'e.g. Organic highland ginger',
                ).copyWith(
                  filled: _itemLocked,
                  fillColor: const Color(0xFFF1F5F9),
                  suffixIcon: _itemLocked ? const Icon(LucideIcons.lock, size: 16, color: _muted) : null,
                ),
                validator: (v) => (v ?? '').trim().isEmpty ? 'Enter the item you are offering' : null,
              ),
              const SizedBox(height: 4),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 3,
                    child: TextFormField(
                      controller: _quantity,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: [_decimal],
                      decoration: _decoration('Offered quantity'),
                      validator: (v) => _positive(v, 'a quantity'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 2,
                    child: DropdownButtonFormField<String>(
                      initialValue: _unit,
                      decoration: _decoration('Unit'),
                      items: dealUnits.map((u) => DropdownMenuItem(value: u, child: Text(tr(u)))).toList(),
                      onChanged: (v) => setState(() => _unit = v ?? _unit),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _price,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [_decimal],
                decoration: _decoration('Price per unit', prefix: 'RM ', suffix: '/ $_unit'),
                validator: (v) => _positive(v, 'a price'),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _total,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [_decimal],
                onChanged: (_) => _totalEdited = true,
                decoration: _decoration(
                  'Total price',
                  prefix: 'RM ',
                  helper: _totalEdited ? 'Custom total' : 'Quantity × price — you can change it',
                ),
                validator: (v) => double.tryParse(v ?? '') == null ? 'Enter the total price' : null,
              ),
              const SizedBox(height: 16),
              Text(tr('Delivery / collection method'),
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: _muted)),
              const SizedBox(height: 6),
              FormField<String>(
                validator: (_) => _method == null ? 'Choose a method' : null,
                builder: (field) => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final option in const [
                          ('delivery', 'Delivery', LucideIcons.truck),
                          ('collection', 'Self-collection', LucideIcons.store),
                        ])
                          ChoiceChip(
                            avatar: Icon(option.$3, size: 16, color: _method == option.$1 ? Colors.white : _muted),
                            label: Text(tr(option.$2)),
                            selected: _method == option.$1,
                            showCheckmark: false,
                            selectedColor: _green,
                            labelStyle: TextStyle(
                              color: _method == option.$1 ? Colors.white : _slate,
                              fontWeight: FontWeight.w600,
                            ),
                            onSelected: (_) {
                              setState(() => _method = option.$1);
                              field.didChange(option.$1);
                            },
                          ),
                      ],
                    ),
                    if (field.hasError)
                      Padding(
                        padding: const EdgeInsets.only(top: 4, left: 4),
                        child: Text(tr(field.errorText!), style: const TextStyle(color: Colors.red, fontSize: 12)),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _pickDate,
                icon: Icon(LucideIcons.calendar, size: 16, color: _dateMissing ? Colors.red : _slate),
                label: Text(
                  tr(_date == null
                      ? trf('Choose {0} date', [_method == 'collection' ? tr('collection') : _method == 'delivery' ? tr('delivery') : tr('delivery / collection')])
                      : _dealDate(_date!)),
                  style: TextStyle(color: _dateMissing ? Colors.red : _slate, fontWeight: FontWeight.w600),
                ),
                style: OutlinedButton.styleFrom(
                  alignment: Alignment.centerLeft,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                  side: BorderSide(color: _dateMissing ? Colors.red : const Color(0xFFCBD5E1)),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                ),
              ),
              if (_dateMissing)
                Padding(
                  padding: EdgeInsets.only(top: 4, left: 4),
                  child: Text(tr('Choose a date'), style: TextStyle(color: Colors.red, fontSize: 12)),
                ),
              const SizedBox(height: 20),
              ElevatedButton(
                onPressed: _submit,
                style: ElevatedButton.styleFrom(
                  backgroundColor: _green,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                child: Text(tr('SEND PROPOSAL'), style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A deal proposal shown in the chat. The buyer (the side that didn't send
/// it) gets Accept / Reject buttons while the deal is still pending.
class DealCard extends StatelessWidget {
  final Map deal;
  final bool isMine;
  final String otherName;
  final bool busy;
  final VoidCallback? onAccept;
  final VoidCallback? onReject;
  final Widget meta;

  const DealCard({
    super.key,
    required this.deal,
    required this.isMine,
    required this.otherName,
    required this.meta,
    this.busy = false,
    this.onAccept,
    this.onReject,
  });

  @override
  Widget build(BuildContext context) {
    final status = deal['status']?.toString() ?? 'pending';
    final unit = deal['unit']?.toString() ?? '';
    final quantity = deal['quantity'] as num? ?? 0;
    final price = deal['pricePerUnit'] as num? ?? 0;
    final total = deal['totalPrice'] as num? ?? 0;
    final isDelivery = deal['method'] == 'delivery';
    final date = DateTime.tryParse(deal['date']?.toString() ?? '')?.toLocal();

    final (statusLabel, statusColor, statusBg) = switch (status) {
      'accepted' => ('Accepted', _green, const Color(0xFFD1FAE5)),
      'rejected' => ('Rejected', const Color(0xFFDC2626), const Color(0xFFFEE2E2)),
      _ => ('Pending', const Color(0xFFB45309), const Color(0xFFFEF3C7)),
    };

    Widget row(IconData icon, String label, String value, {bool strong = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(
            children: [
              Icon(icon, size: 14, color: _muted),
              const SizedBox(width: 6),
              Text(tr(label), style: const TextStyle(fontSize: 12, color: _muted)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  tr(value),
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    fontSize: strong ? 14 : 12.5,
                    fontWeight: strong ? FontWeight.w800 : FontWeight.w600,
                    color: strong ? _green : _slate,
                  ),
                ),
              ),
            ],
          ),
        );

    return Container(
      width: 260,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(LucideIcons.fileSignature, size: 16, color: _green),
              const SizedBox(width: 6),
              Expanded(
                child: Text(tr('Deal Proposal'), style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: _slate)),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(color: statusBg, borderRadius: BorderRadius.circular(6)),
                child: Text(tr(statusLabel),
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: statusColor)),
              ),
            ],
          ),
          const Divider(height: 16),
          if ((deal['item'] ?? '').toString().isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(tr(deal['item'].toString()),
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: _slate)),
            ),
          row(LucideIcons.package, 'Quantity', '${_qty(quantity)} $unit'),
          row(LucideIcons.tag, 'Price', 'RM ${_money(price)} / $unit'),
          row(isDelivery ? LucideIcons.truck : LucideIcons.store, 'Method', isDelivery ? 'Delivery' : 'Self-collection'),
          row(LucideIcons.calendar, isDelivery ? 'Delivery date' : 'Collection date', date == null ? '-' : _dealDate(date)),
          const Divider(height: 16),
          row(LucideIcons.wallet, 'Total', 'RM ${_money(total)}', strong: true),
          const SizedBox(height: 8),
          if (status == 'pending' && !isMine && onAccept != null)
            busy
                ? const Center(
                    child: SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: _green)),
                  )
                : Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: onReject,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFFDC2626),
                            side: const BorderSide(color: Color(0xFFFECACA)),
                          ),
                          child: Text(tr('Reject'), style: TextStyle(fontWeight: FontWeight.bold)),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: ElevatedButton(
                          onPressed: onAccept,
                          style: ElevatedButton.styleFrom(backgroundColor: _green, foregroundColor: Colors.white, elevation: 0),
                          child: Text(tr('Accept'), style: TextStyle(fontWeight: FontWeight.bold)),
                        ),
                      ),
                    ],
                  )
          else
            Text(
              tr(switch (status) {
                'accepted' => isMine ? trf('{0} accepted this offer', [otherName]) : 'You accepted this offer',
                'rejected' => isMine ? trf('{0} rejected this offer', [otherName]) : 'You rejected this offer',
                _ => isMine ? trf('Waiting for {0} to respond', [otherName]) : 'Waiting for your response',
              }),
              style: const TextStyle(fontSize: 11, color: _muted, fontStyle: FontStyle.italic),
            ),
          const SizedBox(height: 4),
          Align(alignment: Alignment.bottomRight, child: meta),
        ],
      ),
    );
  }
}
