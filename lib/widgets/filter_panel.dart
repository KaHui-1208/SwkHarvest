import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../l10n/app_lang.dart';

// Shopee-style search filtering, shared by the Marketplace and Sourcing
// Requests:
//   [FilterButton]       "Filter" button beside the search box, with a count
//   [showFilterPanel]    panel sliding in from the right: groups of option
//                        boxes + a price range, with Reset / Apply
//   [SortBar]            Relevance | Latest | Top Rated | Price (up / down)
//   [ActiveFilterChips]  what is applied, each removable with x

const _green = Color(0xFF059669);
const _ink = Color(0xFF0F172A);
const _muted = Color(0xFF64748B);

/// One group of options in the panel, e.g. "Category".
class FilterGroup {
  final String key;
  final String title;
  final List<(String value, String label)> options;
  /// true: several options can be picked (matches ANY of them).
  final bool multi;

  const FilterGroup({required this.key, required this.title, required this.options, this.multi = true});
}

/// What the user picked: option values per group key, and a price range.
class FilterValues {
  final Map<String, Set<String>> selected;
  final double? minPrice;
  final double? maxPrice;

  const FilterValues({this.selected = const {}, this.minPrice, this.maxPrice});

  Set<String> of(String key) => selected[key] ?? const {};
  bool has(String key, String value) => of(key).contains(value);

  /// Number of applied choices (the badge on the Filter button).
  int get count => selected.values.fold(0, (n, s) => n + s.length) + (minPrice != null || maxPrice != null ? 1 : 0);
  bool get isEmpty => count == 0;

  bool priceMatches(double? price) {
    if (minPrice == null && maxPrice == null) return true;
    if (price == null) return false;
    if (minPrice != null && price < minPrice!) return false;
    if (maxPrice != null && price > maxPrice!) return false;
    return true;
  }

  FilterValues without(String key, String value) => FilterValues(
        selected: {for (final e in selected.entries) e.key: e.key == key ? ({...e.value}..remove(value)) : e.value},
        minPrice: minPrice,
        maxPrice: maxPrice,
      );

  FilterValues withoutPrice() => FilterValues(selected: selected);
}

/// The "Filter" button with the number of applied filters.
class FilterButton extends StatelessWidget {
  final int count;
  final VoidCallback onTap;

  const FilterButton({super.key, required this.count, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final active = count > 0;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        height: 42,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: active ? const Color(0xFFECFDF5) : const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: active ? _green : const Color(0xFFE2E8F0)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(LucideIcons.slidersHorizontal, size: 16, color: active ? _green : const Color(0xFF334155)),
            const SizedBox(width: 6),
            Text(tr('Filter'), style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: active ? _green : const Color(0xFF334155))),
            if (active) ...[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(color: _green, borderRadius: BorderRadius.circular(10)),
                child: Text('$count', style: const TextStyle(fontSize: 10, color: Colors.white, fontWeight: FontWeight.bold)),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Opens the filter panel from the right. Returns the new values on
/// "Apply", or null if the user closed it.
Future<FilterValues?> showFilterPanel(
  BuildContext context, {
  required List<FilterGroup> groups,
  required FilterValues values,
  String? priceTitle, // null: no price range
  List<(double?, double?, String)> priceShortcuts = const [],
}) {
  return showGeneralDialog<FilterValues>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Filter',
    barrierColor: Colors.black45,
    transitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (_, _, _) => _FilterPanel(groups: groups, initial: values, priceTitle: priceTitle, priceShortcuts: priceShortcuts),
    transitionBuilder: (_, animation, _, child) => SlideTransition(
      position: Tween(begin: const Offset(1, 0), end: Offset.zero).animate(CurvedAnimation(parent: animation, curve: Curves.easeOutCubic)),
      child: child,
    ),
  );
}

class _FilterPanel extends StatefulWidget {
  final List<FilterGroup> groups;
  final FilterValues initial;
  final String? priceTitle;
  final List<(double?, double?, String)> priceShortcuts;

  const _FilterPanel({required this.groups, required this.initial, this.priceTitle, this.priceShortcuts = const []});

  @override
  State<_FilterPanel> createState() => _FilterPanelState();
}

class _FilterPanelState extends State<_FilterPanel> {
  late Map<String, Set<String>> _picked;
  final _min = TextEditingController();
  final _max = TextEditingController();
  final Set<String> _expanded = {}; // groups showing all their options
  String? _priceError;

  static const _collapsedCount = 9;

  @override
  void initState() {
    super.initState();
    _picked = {for (final g in widget.groups) g.key: {...widget.initial.of(g.key)}};
    _min.text = _fmt(widget.initial.minPrice);
    _max.text = _fmt(widget.initial.maxPrice);
  }

  @override
  void dispose() {
    _min.dispose();
    _max.dispose();
    super.dispose();
  }

  String _fmt(double? v) => v == null ? '' : (v == v.roundToDouble() ? v.toInt().toString() : v.toString());

  void _toggle(FilterGroup g, String value) {
    setState(() {
      final set = _picked[g.key]!;
      if (set.contains(value)) {
        set.remove(value);
      } else {
        if (!g.multi) set.clear();
        set.add(value);
      }
    });
  }

  void _reset() {
    setState(() {
      for (final s in _picked.values) {
        s.clear();
      }
      _min.clear();
      _max.clear();
      _priceError = null;
    });
  }

  void _apply() {
    final min = double.tryParse(_min.text.trim());
    final max = double.tryParse(_max.text.trim());
    if (min != null && max != null && min > max) {
      setState(() => _priceError = 'The minimum is higher than the maximum');
      return;
    }
    Navigator.pop(context, FilterValues(selected: {for (final e in _picked.entries) e.key: {...e.value}}, minPrice: min, maxPrice: max));
  }

  Widget _optionBox(String label, bool selected, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 9),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? const Color(0xFFECFDF5) : const Color(0xFFF1F5F9),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: selected ? _green : Colors.transparent),
        ),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Text(
              tr(label),
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11.5, color: selected ? _green : _ink, fontWeight: selected ? FontWeight.bold : FontWeight.w500),
            ),
          ],
        ),
      ),
    );
  }

  Widget _grid(List<Widget> children) => GridView.count(
        crossAxisCount: 3,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        childAspectRatio: 2.4,
        children: children,
      );

  Widget _title(String text, {String? hint}) => Padding(
        padding: const EdgeInsets.only(top: 18, bottom: 10),
        child: Row(
          children: [
            Expanded(child: Text(tr(text), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: _ink))),
            if (hint != null) Text(tr(hint), style: const TextStyle(fontSize: 10.5, color: _muted)),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.of(context).size.width;
    return Align(
      alignment: Alignment.centerRight,
      child: Material(
        color: Colors.white,
        child: SizedBox(
          width: width < 480 ? width * 0.88 : 400,
          height: double.infinity,
          child: SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
                  child: Row(
                    children: [
                      const Icon(LucideIcons.slidersHorizontal, size: 18, color: _green),
                      const SizedBox(width: 8),
                      Expanded(child: Text(tr('Search Filter'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: _ink))),
                      IconButton(icon: const Icon(LucideIcons.x, size: 20), onPressed: () => Navigator.pop(context)),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    children: [
                      for (final g in widget.groups)
                        if (g.options.isNotEmpty) ...[
                          _title(g.title, hint: g.multi ? 'Choose any' : 'Choose one'),
                          _grid([
                            for (final (value, label) in (_expanded.contains(g.key) ? g.options : g.options.take(_collapsedCount)))
                              _optionBox(label, _picked[g.key]!.contains(value), () => _toggle(g, value)),
                          ]),
                          if (g.options.length > _collapsedCount)
                            Center(
                              child: TextButton.icon(
                                onPressed: () => setState(() => _expanded.contains(g.key) ? _expanded.remove(g.key) : _expanded.add(g.key)),
                                icon: Icon(_expanded.contains(g.key) ? LucideIcons.chevronUp : LucideIcons.chevronDown, size: 14),
                                label: Text(tr(_expanded.contains(g.key) ? 'Show less' : 'Show more'), style: const TextStyle(fontSize: 11.5)),
                              ),
                            ),
                        ],
                      if (widget.priceTitle != null) ...[
                        _title(widget.priceTitle!),
                        Row(
                          children: [
                            Expanded(child: _priceField(_min, 'Min')),
                            const Padding(padding: EdgeInsets.symmetric(horizontal: 8), child: Text('—', style: TextStyle(color: _muted))),
                            Expanded(child: _priceField(_max, 'Max')),
                          ],
                        ),
                        if (_priceError != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(tr(_priceError!), style: const TextStyle(color: Colors.red, fontSize: 11)),
                          ),
                        if (widget.priceShortcuts.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          _grid([
                            for (final (lo, hi, label) in widget.priceShortcuts)
                              _optionBox(label, _min.text == _fmt(lo) && _max.text == _fmt(hi), () {
                                setState(() {
                                  _min.text = _fmt(lo);
                                  _max.text = _fmt(hi);
                                  _priceError = null;
                                });
                              }),
                          ]),
                        ],
                      ],
                    ],
                  ),
                ),
                const Divider(height: 1),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      Expanded(
                        child: SizedBox(
                          height: 44,
                          child: OutlinedButton(
                            onPressed: _reset,
                            style: OutlinedButton.styleFrom(
                              foregroundColor: _green,
                              side: const BorderSide(color: _green),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                            child: Text(tr('Reset'), style: const TextStyle(fontWeight: FontWeight.bold)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: SizedBox(
                          height: 44,
                          child: ElevatedButton(
                            onPressed: _apply,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: _green,
                              foregroundColor: Colors.white,
                              elevation: 0,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                            child: Text(tr('Apply'), style: const TextStyle(fontWeight: FontWeight.bold)),
                          ),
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

  Widget _priceField(TextEditingController controller, String hint) => TextField(
        controller: controller,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}'))],
        textAlign: TextAlign.center,
        onChanged: (_) => setState(() => _priceError = null),
        style: const TextStyle(fontSize: 13),
        decoration: InputDecoration(
          hintText: tr(hint),
          prefixText: 'RM ',
          isDense: true,
          filled: true,
          fillColor: const Color(0xFFF1F5F9),
          contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: BorderSide.none),
        ),
      );
}

/// Shopee-style sort tabs. [value] is one of the option keys; the price
/// option toggles between 'priceAsc' and 'priceDesc'.
class SortBar extends StatelessWidget {
  final String value;
  final ValueChanged<String> onChanged;
  final List<(String key, String label)> options; // without the price tab
  final String? priceLabel; // null: no price tab

  const SortBar({super.key, required this.value, required this.onChanged, required this.options, this.priceLabel = 'Price'});

  @override
  Widget build(BuildContext context) {
    Widget tab(String label, bool selected, VoidCallback onTap, {Widget? trailing}) => Expanded(
          child: InkWell(
            onTap: onTap,
            child: Container(
              height: 38,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: selected ? _green : Colors.transparent, width: 2)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      tr(label),
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, fontWeight: selected ? FontWeight.bold : FontWeight.w500, color: selected ? _green : const Color(0xFF475569)),
                    ),
                  ),
                  if (trailing != null) ...[const SizedBox(width: 2), trailing],
                ],
              ),
            ),
          ),
        );

    final priceSelected = value == 'priceAsc' || value == 'priceDesc';
    return Row(
      children: [
        for (final (key, label) in options) tab(label, value == key, () => onChanged(key)),
        if (priceLabel != null)
          tab(
            priceLabel!,
            priceSelected,
            () => onChanged(value == 'priceAsc' ? 'priceDesc' : 'priceAsc'),
            trailing: Icon(
              !priceSelected ? LucideIcons.arrowUpDown : (value == 'priceAsc' ? LucideIcons.arrowUp : LucideIcons.arrowDown),
              size: 13,
              color: priceSelected ? _green : const Color(0xFF94A3B8),
            ),
          ),
      ],
    );
  }
}

/// The applied filters as removable chips, plus "Clear all".
class ActiveFilterChips extends StatelessWidget {
  final List<(String label, VoidCallback onRemove)> chips;
  final VoidCallback onClearAll;
  final String? summary; // e.g. "12 results"

  const ActiveFilterChips({super.key, required this.chips, required this.onClearAll, this.summary});

  @override
  Widget build(BuildContext context) {
    if (chips.isEmpty && summary == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        children: [
          Expanded(
            child: SizedBox(
              height: 28,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  if (summary != null)
                    Center(
                      child: Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: Text(summary!, style: const TextStyle(fontSize: 11, color: _muted, fontWeight: FontWeight.w600)),
                      ),
                    ),
                  for (final (label, onRemove) in chips)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: InkWell(
                        onTap: onRemove,
                        borderRadius: BorderRadius.circular(14),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          decoration: BoxDecoration(
                            color: const Color(0xFFECFDF5),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: const Color(0xFFA7F3D0)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(label, style: const TextStyle(fontSize: 11, color: Color(0xFF047857), fontWeight: FontWeight.w600)),
                              const SizedBox(width: 4),
                              const Icon(LucideIcons.x, size: 12, color: Color(0xFF047857)),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (chips.isNotEmpty)
            TextButton(
              onPressed: onClearAll,
              style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 6), minimumSize: const Size(0, 28)),
              child: Text(tr('Clear all'), style: const TextStyle(fontSize: 11, color: Colors.red, fontWeight: FontWeight.bold)),
            ),
        ],
      ),
    );
  }
}
