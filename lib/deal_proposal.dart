import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'l10n/app_lang.dart';

// Deal proposals sent inside a chat: either side fills in the offer with
// [showDealProposalSheet] - as the seller ("I'm selling") or as the buyer
// ("I want to buy") - and both see it as a [DealCard] that the other person
// accepts or rejects. Whoever is the BUYER pays (backend dealSides()).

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
/// ({proposerRole, item, quantity, unit, pricePerUnit, totalPrice, method,
/// date}), or null if closed. [lockedItem] (the linked sourcing request's
/// title) fills the item and stops it from being changed; in such chats the
/// server decides the roles (the request's poster is the buyer).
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
  // 'seller' = "I'm selling this", 'buyer' = "I want to buy this".
  String _role = 'seller';
  bool get _buying => _role == 'buyer';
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
      'proposerRole': _role,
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
              const SizedBox(height: 4),
              if (!_itemLocked) ...[
                Text(tr('In this deal, I am...'), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: _muted)),
                const SizedBox(height: 6),
                Row(
                  children: [
                    for (final option in const [
                      ('seller', 'Selling', LucideIcons.store, 'The other person pays me'),
                      ('buyer', 'Buying', LucideIcons.shoppingCart, 'I pay the other person'),
                    ]) ...[
                      Expanded(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: () => setState(() => _role = option.$1),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
                            decoration: BoxDecoration(
                              color: _role == option.$1 ? const Color(0xFFECFDF5) : Colors.white,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: _role == option.$1 ? _green : const Color(0xFFCBD5E1), width: _role == option.$1 ? 1.5 : 1),
                            ),
                            child: Column(
                              children: [
                                Icon(option.$3, size: 18, color: _role == option.$1 ? _green : _muted),
                                const SizedBox(height: 4),
                                Text(tr(option.$2), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: _role == option.$1 ? _green : _slate)),
                                Text(tr(option.$4), textAlign: TextAlign.center, style: const TextStyle(fontSize: 10, color: _muted)),
                              ],
                            ),
                          ),
                        ),
                      ),
                      if (option.$1 == 'seller') const SizedBox(width: 8),
                    ],
                  ],
                ),
                const SizedBox(height: 14),
              ] else
                const SizedBox(height: 4),
              TextFormField(
                controller: _item,
                readOnly: _itemLocked,
                maxLength: _itemLocked ? null : 120,
                textCapitalization: TextCapitalization.sentences,
                style: _itemLocked ? const TextStyle(color: _muted) : null,
                decoration: _decoration(
                  'Item / produce',
                  helper: _itemLocked ? "From the buyer's sourcing request" : (_buying ? 'What you want to buy, e.g. Organic highland ginger' : 'e.g. Organic highland ginger'),
                ).copyWith(
                  filled: _itemLocked,
                  fillColor: const Color(0xFFF1F5F9),
                  suffixIcon: _itemLocked ? const Icon(LucideIcons.lock, size: 16, color: _muted) : null,
                ),
                validator: (v) => (v ?? '').trim().isEmpty ? (_buying ? 'Enter the item you want to buy' : 'Enter the item you are offering') : null,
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
                      decoration: _decoration(_buying ? 'Quantity you want' : 'Offered quantity'),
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
                child: Text(tr(_buying ? 'SEND OFFER TO BUY' : 'SEND PROPOSAL'), style: const TextStyle(fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A deal proposal shown in the chat. The side that didn't send it gets
/// Accept / Reject buttons while the deal is still pending. It always says
/// who sells and who pays, since either side can propose.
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
    // Older deals have no role: the proposer was the seller.
    final proposerBuys = deal['proposerRole'] == 'buyer';
    final iAmSeller = isMine ? !proposerBuys : proposerBuys;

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
                child: Text(tr(proposerBuys ? 'Offer to Buy' : 'Deal Proposal'), style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: _slate)),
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
          row(LucideIcons.store, 'Seller', iAmSeller ? tr('You') : otherName),
          row(LucideIcons.shoppingCart, 'Buyer (pays)', iAmSeller ? otherName : tr('You')),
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

/// A delivery address the buyer chose: typed, from the address book, or
/// pinned on the map.
typedef ChosenAddress = ({String address, double? lat, double? lng});

/// Sent automatically after the buyer accepts a deal. The buyer chooses how
/// to pay (online with Stripe, or cash on delivery / at pickup) and, for
/// delivery deals, where to deliver. The seller sees the same card, waiting
/// or showing what the buyer chose.
class CheckoutCard extends StatefulWidget {
  final Map checkout;

  /// True for the buyer (the one who fills it in).
  final bool isBuyer;
  final String otherName;
  final Widget meta;

  /// Saves the choice. Throws to show an error and keep the form open.
  final Future<void> Function({required String paymentOption, required String address, double? lat, double? lng})? onConfirm;

  /// Opens the address book / the map to pick the delivery address.
  final Future<ChosenAddress?> Function()? onPickSaved;
  final Future<ChosenAddress?> Function()? onPickOnMap;

  /// Starts the Stripe payment (online orders that are not paid yet).
  final VoidCallback? onPay;

  const CheckoutCard({
    super.key,
    required this.checkout,
    required this.isBuyer,
    required this.otherName,
    required this.meta,
    this.onConfirm,
    this.onPickSaved,
    this.onPickOnMap,
    this.onPay,
  });

  @override
  State<CheckoutCard> createState() => _CheckoutCardState();
}

class _CheckoutCardState extends State<CheckoutCard> {
  // Nothing chosen yet: the buyer picks online (Stripe) or cash.
  String? _payment;
  final _address = TextEditingController();
  double? _lat;
  double? _lng;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _address.dispose();
    super.dispose();
  }

  bool get _isDelivery => widget.checkout['method'] == 'delivery';

  void _use(ChosenAddress? a) {
    if (a == null || !mounted) return;
    setState(() {
      _address.text = a.address;
      _lat = a.lat;
      _lng = a.lng;
      _error = null;
    });
  }

  Future<void> _confirm() async {
    final address = _address.text.trim();
    final payment = _payment;
    if (payment == null) {
      setState(() => _error = tr('Choose how you will pay'));
      return;
    }
    if (_isDelivery && address.isEmpty) {
      setState(() => _error = tr('Enter the delivery address'));
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.onConfirm!(paymentOption: payment, address: address, lat: _lat, lng: _lng);
    } catch (e) {
      if (mounted) setState(() => _error = tr(e.toString()));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _option(String value, IconData icon, String title, String subtitle, {bool enabled = true}) {
    final selected = enabled && _payment == value;
    final tile = InkWell(
      onTap: _saving || !enabled
          ? null
          : () => setState(() {
                _payment = value;
                _error = null;
              }),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFFECFDF5) : Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: selected ? _green : const Color(0xFFE2E8F0), width: selected ? 1.5 : 1),
        ),
        child: Row(
          children: [
            Icon(selected ? Icons.radio_button_checked : Icons.radio_button_off, size: 16, color: selected ? _green : _muted),
            const SizedBox(width: 6),
            Icon(icon, size: 15, color: _slate),
            const SizedBox(width: 6),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(tr(title), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: _slate)),
                  Text(tr(subtitle), style: const TextStyle(fontSize: 10, color: _muted)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    return enabled ? tile : Opacity(opacity: 0.5, child: tile);
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.checkout;
    final confirmed = c['status'] == 'confirmed';
    final total = num.tryParse('${c['totalPrice'] ?? ''}') ?? 0;
    final date = DateTime.tryParse(c['date']?.toString() ?? '')?.toLocal();
    final cashLabel = _isDelivery ? 'Cash on Delivery' : 'Cash at Pickup';

    Widget line(IconData icon, String text, {Color color = _slate, bool bold = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 13, color: _muted),
              const SizedBox(width: 6),
              Expanded(
                child: Text(text, style: TextStyle(fontSize: 11.5, color: color, fontWeight: bold ? FontWeight.bold : FontWeight.w500)),
              ),
            ],
          ),
        );

    final children = <Widget>[
      Row(
        children: [
          const Icon(LucideIcons.receipt, size: 16, color: _green),
          const SizedBox(width: 6),
          Expanded(
            child: Text(tr('Order Checkout'), style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: _slate)),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: confirmed ? const Color(0xFFD1FAE5) : const Color(0xFFFEF3C7),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              tr(confirmed ? 'Confirmed' : 'Action needed'),
              style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: confirmed ? _green : const Color(0xFFB45309)),
            ),
          ),
        ],
      ),
      const Divider(height: 16),
      Text(
        trf('Automatic message • Order {0}', [c['orderNumber'] ?? '']),
        style: const TextStyle(fontSize: 10, color: _muted, fontStyle: FontStyle.italic),
      ),
      const SizedBox(height: 4),
      line(LucideIcons.package, tr((c['item'] ?? '').toString())),
      line(_isDelivery ? LucideIcons.truck : LucideIcons.store,
          '${tr(_isDelivery ? 'Delivery' : 'Self-collection')}${date == null ? '' : ' • ${_dealDate(date)}'}'),
      line(LucideIcons.wallet, 'RM ${_money(total)}', color: _green, bold: true),
      const SizedBox(height: 8),
    ];

    if (confirmed) {
      final cash = c['paymentOption'] == 'cash';
      final address = (c['deliveryAddress'] ?? '').toString();
      children.addAll([
        line(cash ? LucideIcons.banknote : LucideIcons.creditCard, tr(cash ? cashLabel : 'Online payment (Stripe)'), bold: true),
        if (_isDelivery && address.isNotEmpty) line(LucideIcons.mapPin, trf('Deliver to: {0}', [address])),
        const SizedBox(height: 6),
        Text(
          tr(widget.isBuyer
              ? (cash
                  ? trf('Pay RM {0} in cash to the seller {1}.', [_money(total), _isDelivery ? 'on delivery' : 'at pickup'])
                  : 'Pay now so the seller can start preparing your order. You can also pay later in Orders > My Order.')
              : (cash
                  ? 'You can start preparing this order in My Contract.'
                  : 'You can start preparing once the buyer has paid online.')),
          style: const TextStyle(fontSize: 10.5, color: _muted),
        ),
        if (widget.isBuyer && !cash && widget.onPay != null) ...[
          const SizedBox(height: 8),
          ElevatedButton.icon(
            onPressed: widget.onPay,
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF635BFF), foregroundColor: Colors.white, elevation: 0),
            icon: const Icon(LucideIcons.lock, size: 13),
            label: Text(tr('Pay Now'), style: const TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ]);
    } else if (!widget.isBuyer || widget.onConfirm == null) {
      children.add(Text(
        trf('Waiting for {0} to choose a payment method{1}.', [widget.otherName, _isDelivery ? tr(' and delivery address') : '']),
        style: const TextStyle(fontSize: 11, color: _muted, fontStyle: FontStyle.italic),
      ));
    } else {
      children.addAll([
        Text(tr('1. How will you pay?'), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: _slate)),
        const SizedBox(height: 6),
        // Both are always shown; Stripe can't charge less than RM 2.00.
        _option(
          'online',
          LucideIcons.creditCard,
          'Online payment (Stripe)',
          total >= 2 ? 'Card / FPX with Stripe, held until you confirm' : 'Needs an order total of at least RM 2.00',
          enabled: total >= 2,
        ),
        _option('cash', LucideIcons.banknote, cashLabel, _isDelivery ? 'Pay the seller when the order arrives' : 'Pay the seller when you collect'),
        if (_isDelivery) ...[
          const SizedBox(height: 6),
          Text(tr('2. Where should it be delivered?'), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: _slate)),
          const SizedBox(height: 6),
          TextField(
            controller: _address,
            enabled: !_saving,
            minLines: 2,
            maxLines: 3,
            style: const TextStyle(fontSize: 12),
            onChanged: (_) {
              // Typing by hand drops the pin from the map / address book.
              _lat = null;
              _lng = null;
            },
            decoration: InputDecoration(
              hintText: tr('Name, phone, full address'),
              hintStyle: const TextStyle(fontSize: 11),
              isDense: true,
              contentPadding: const EdgeInsets.all(8),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
            ),
          ),
          if (_lat != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(children: [
                const Icon(LucideIcons.mapPin, size: 12, color: _green),
                const SizedBox(width: 4),
                Text(tr('Map pin attached'), style: const TextStyle(fontSize: 10, color: _green, fontWeight: FontWeight.w600)),
              ]),
            ),
          Row(
            children: [
              if (widget.onPickSaved != null)
                TextButton.icon(
                  onPressed: _saving ? null : () async => _use(await widget.onPickSaved!()),
                  icon: const Icon(LucideIcons.bookOpen, size: 13),
                  label: Text(tr('Saved'), style: const TextStyle(fontSize: 11)),
                ),
              if (widget.onPickOnMap != null)
                TextButton.icon(
                  onPressed: _saving ? null : () async => _use(await widget.onPickOnMap!()),
                  icon: const Icon(LucideIcons.map, size: 13),
                  label: Text(tr('Pin on map'), style: const TextStyle(fontSize: 11)),
                ),
            ],
          ),
        ],
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(_error!, style: const TextStyle(fontSize: 11, color: Color(0xFFDC2626))),
          ),
        ElevatedButton(
          onPressed: _saving ? null : _confirm,
          style: ElevatedButton.styleFrom(backgroundColor: _green, foregroundColor: Colors.white, elevation: 0),
          child: _saving
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : Text(tr('Confirm'), style: const TextStyle(fontWeight: FontWeight.bold)),
        ),
      ]);
    }

    children.addAll([const SizedBox(height: 4), Align(alignment: Alignment.bottomRight, child: widget.meta)]);

    return Container(
      width: 270,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: confirmed ? const Color(0xFFA7F3D0) : const Color(0xFFFDE68A)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
    );
  }
}
