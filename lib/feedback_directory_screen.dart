import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'services/api_service.dart';
import 'user_profile_screen.dart';
import 'l10n/app_lang.dart';
import 'widgets/responsive_grid.dart';

const _green = Color(0xFF059669);
const _ink = Color(0xFF0F172A);
const _muted = Color(0xFF64748B);
const _line = Color(0xFFE2E8F0);

/// Real reviews and ratings, taken from completed orders.
///
/// When [viewerEmail] is the same as [userEmail] it is the user's own page:
/// "Received" (what trade partners said about them) and "Given" (what they
/// said about others). For anyone else it shows the reviews that person
/// received.
class FeedbackDirectoryScreen extends StatefulWidget {
  final String viewerEmail;
  final String userEmail;
  final String userName;

  const FeedbackDirectoryScreen({
    super.key,
    required this.viewerEmail,
    required this.userEmail,
    required this.userName,
  });

  @override
  State<FeedbackDirectoryScreen> createState() => _FeedbackDirectoryScreenState();
}

/// Opens the reviews of [userEmail]. Does nothing without an email.
void openFeedbackDirectory(
  BuildContext context, {
  required String viewerEmail,
  required String userEmail,
  required String userName,
}) {
  if (userEmail.isEmpty) return;
  Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => FeedbackDirectoryScreen(
        viewerEmail: viewerEmail,
        userEmail: userEmail,
        userName: userName,
      ),
    ),
  );
}

class _FeedbackDirectoryScreenState extends State<FeedbackDirectoryScreen> {
  Map<String, dynamic> _summary = {};
  List<Map<String, dynamic>> _received = [];
  List<Map<String, dynamic>> _given = [];
  bool _isLoading = true;
  String? _error;

  bool _showGiven = false;
  String _timeFilter = 'all'; // 'all', 'today', 'week', 'month', 'selected'
  DateTime? _selectedDate;
  int? _starFilter; // null = all stars

  bool get _isMine =>
      widget.viewerEmail.toLowerCase().trim() == widget.userEmail.toLowerCase().trim();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = _received.isEmpty && _given.isEmpty;
      _error = null;
    });
    try {
      final data = await ApiService.getReviews(widget.userEmail);
      if (!mounted) return;
      setState(() {
        _summary = (data['summary'] as Map<String, dynamic>?) ?? {};
        _received = (data['received'] as List<Map<String, dynamic>>?) ?? [];
        _given = (data['given'] as List<Map<String, dynamic>>?) ?? [];
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e is ApiException ? e.message : 'Could not load reviews. Please try again.';
        _isLoading = false;
      });
    }
  }

  DateTime? _dateOf(Map<String, dynamic> r) => DateTime.tryParse(r['at']?.toString() ?? '')?.toLocal();

  bool _sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

  List<Map<String, dynamic>> get _visible {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return (_showGiven ? _given : _received).where((r) {
      if (_starFilter != null && r['rating'] != _starFilter) return false;
      final d = _dateOf(r);
      if (d == null) return _timeFilter == 'all';
      switch (_timeFilter) {
        case 'today':
          return _sameDay(d, now);
        case 'week':
          return !d.isBefore(today.subtract(const Duration(days: 6)));
        case 'month':
          return !d.isBefore(today.subtract(const Duration(days: 29)));
        case 'selected':
          return _selectedDate == null || _sameDay(d, _selectedDate!);
        default:
          return true;
      }
    }).toList();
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
          tr(_isMine ? 'My Reviews & Feedback' : trf('Reviews: {0}', [widget.userName])),
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
        ),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(color: _line, height: 1),
        ),
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator(color: _green));
    }
    if (_error != null && _received.isEmpty && _given.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(tr(_error!), textAlign: TextAlign.center, style: const TextStyle(color: _muted)),
              const SizedBox(height: 12),
              OutlinedButton(onPressed: _load, child: Text(tr('Retry'))),
            ],
          ),
        ),
      );
    }

    final visible = _visible;
    return RefreshIndicator(
      color: _green,
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          _buildSummary(),
          if (_isMine) _buildReceivedGivenTabs(),
          _buildTimeFilters(context),
          _buildStarFilters(),
          const SizedBox(height: 4),
          if (visible.isEmpty)
            _buildEmptyState()
          else
            // Responsive grid: 1 review per row on phones, 2-3 on tablets.
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: ResponsiveCardGrid(children: [for (final r in visible) _buildReviewTile(r)]),
            ),
        ],
      ),
    );
  }

  // Overall rating from the reviews received (all time).
  Widget _buildSummary() {
    final avg = (_summary['average'] as num?)?.toDouble();
    final count = (_summary['count'] as num?)?.toInt() ?? 0;
    final stars = (_summary['stars'] as Map?) ?? {};

    return Container(
      color: Colors.white,
      padding: const EdgeInsets.all(16),
      margin: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                tr(_isMine ? 'MY RATING' : 'RATING'),
                style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.grey, letterSpacing: 0.8),
              ),
              const SizedBox(height: 4),
              Text(
                tr(avg == null ? '–' : avg.toStringAsFixed(1)),
                style: const TextStyle(fontSize: 32, fontWeight: FontWeight.bold, color: _ink),
              ),
              _stars(avg ?? 0, size: 16),
              const SizedBox(height: 4),
              Text(
                tr(count == 0 ? 'No reviews yet' : trf('{0} review{1}', [count, count == 1 ? '' : 's'])),
                style: const TextStyle(fontSize: 11, color: _muted, fontWeight: FontWeight.w600),
              ),
            ],
          ),
          const SizedBox(width: 20),
          // How many reviews gave each star.
          Expanded(
            child: Column(
              children: [5, 4, 3, 2, 1].map((n) {
                final c = (stars['$n'] as num?)?.toInt() ?? 0;
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    children: [
                      SizedBox(width: 12, child: Text(trf('{0}', [n]), style: const TextStyle(fontSize: 10, color: _muted))),
                      const Icon(Icons.star, size: 10, color: Colors.amber),
                      const SizedBox(width: 6),
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: count == 0 ? 0 : c / count,
                            minHeight: 6,
                            backgroundColor: const Color(0xFFF1F5F9),
                            color: Colors.amber,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      SizedBox(
                        width: 18,
                        child: Text(trf('{0}', [c]), textAlign: TextAlign.right, style: const TextStyle(fontSize: 10, color: _muted)),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReceivedGivenTabs() {
    Widget tab(String label, bool given) {
      final selected = _showGiven == given;
      return Expanded(
        child: GestureDetector(
          onTap: () => setState(() => _showGiven = given),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              color: selected ? _green : Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: selected ? _green : const Color(0xFFCBD5E1)),
            ),
            alignment: Alignment.center,
            child: Text(
              tr(label),
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: selected ? Colors.white : const Color(0xFF475569)),
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: Row(
        children: [
          tab(trf('Received ({0})', [_received.length]), false),
          const SizedBox(width: 8),
          tab(trf('Given ({0})', [_given.length]), true),
        ],
      ),
    );
  }

  Widget _chip(String label, bool selected, VoidCallback onTap, {IconData? icon, Color color = _green}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(right: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: selected ? color : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: selected ? color : const Color(0xFFCBD5E1)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 12, color: selected ? Colors.white : const Color(0xFF475569)),
              const SizedBox(width: 4),
            ],
            Text(
              tr(label),
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: selected ? Colors.white : const Color(0xFF475569)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTimeFilters(BuildContext context) {
    final picked = _timeFilter == 'selected' && _selectedDate != null;
    return SizedBox(
      height: 34,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        children: [
          for (final f in const [
            ['all', 'All Time'],
            ['today', 'Today'],
            ['week', 'This Week'],
            ['month', 'This Month'],
          ])
            _chip(f[1], _timeFilter == f[0], () => setState(() => _timeFilter = f[0])),
          _chip(
            picked ? _formatDate(_selectedDate!) : 'Select Date...',
            _timeFilter == 'selected',
            () async {
              final now = DateTime.now();
              final date = await showDatePicker(
                context: context,
                initialDate: _selectedDate ?? now,
                firstDate: DateTime(2025, 1, 1),
                lastDate: now,
              );
              if (date != null) {
                setState(() {
                  _selectedDate = date;
                  _timeFilter = 'selected';
                });
              }
            },
            icon: LucideIcons.calendar,
            color: const Color(0xFF0284C7),
          ),
        ],
      ),
    );
  }

  Widget _buildStarFilters() {
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 8),
      child: SizedBox(
        height: 30,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          children: [
            _chip('All Stars', _starFilter == null, () => setState(() => _starFilter = null), color: const Color(0xFFD97706)),
            for (final n in const [5, 4, 3, 2, 1])
              _chip('$n ★', _starFilter == n, () => setState(() => _starFilter = n), color: const Color(0xFFD97706)),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    final anyAtAll = (_showGiven ? _given : _received).isNotEmpty;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24),
      child: Column(
        children: [
          Icon(LucideIcons.messageSquare, size: 40, color: Colors.grey[400]),
          const SizedBox(height: 12),
          Text(
            tr(anyAtAll
                ? 'No reviews match these filters'
                : _showGiven
                    ? 'You haven\'t reviewed anyone yet'
                    : (_isMine ? 'No reviews yet' : trf('{0} has no reviews yet', [widget.userName]))),
            textAlign: TextAlign.center,
            style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.grey, fontSize: 13),
          ),
          const SizedBox(height: 4),
          Text(
            tr(anyAtAll
                ? 'Try another date or star filter above'
                : 'Reviews appear here after a completed order, when the buyer and seller rate each other.'),
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.grey, fontSize: 11),
          ),
        ],
      ),
    );
  }

  Widget _buildReviewTile(Map<String, dynamic> r) {
    final rating = (r['rating'] as num?)?.toInt() ?? 0;
    final date = _dateOf(r);
    // In "Given" show who was rated; otherwise who wrote the review.
    final otherEmail = (_showGiven ? r['toEmail'] : r['fromEmail'])?.toString() ?? '';
    final otherName = (_showGiven ? r['toName'] : r['fromName'])?.toString() ?? 'Trade partner';
    final String roleLabel;
    if (_showGiven) {
      roleLabel = r['fromRole'] == 'buyer' ? 'You rated the seller' : 'You rated the buyer';
    } else {
      roleLabel = r['fromRole'] == 'buyer' ? 'Buyer' : 'Seller';
    }
    final feedback = (r['feedback'] ?? '').toString().trim();

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              UserAvatar(
                email: otherEmail,
                name: otherName,
                radius: 16,
                onTap: () => openUserProfile(context, email: otherEmail, name: otherName),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr(otherName),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5, color: _ink),
                    ),
                    Text(tr(roleLabel), style: const TextStyle(fontSize: 10, color: Colors.grey)),
                  ],
                ),
              ),
              _stars(rating.toDouble(), size: 13),
            ],
          ),
          if (feedback.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              trf('"{0}"', [feedback]),
              style: const TextStyle(fontSize: 12, fontStyle: FontStyle.italic, color: Color(0xFF334155), height: 1.45),
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEFF6FF),
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: const Color(0xFFDBEAFE)),
                  ),
                  child: Text(
                    trf('✓ {0} · {1}', [r['item'] ?? 'Order', r['orderNumber'] ?? '']),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Color(0xFF1D4ED8)),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              const Spacer(),
              if (date != null)
                Text(
                  tr(_formatDate(date)),
                  style: const TextStyle(fontSize: 10, color: Colors.grey, fontWeight: FontWeight.bold),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _stars(double value, {double size = 14}) => Row(
        mainAxisSize: MainAxisSize.min,
        children: List.generate(5, (i) {
          final IconData icon;
          if (value >= i + 1) {
            icon = Icons.star;
          } else if (value >= i + 0.5) {
            icon = Icons.star_half;
          } else {
            icon = Icons.star_border;
          }
          return Icon(icon, color: Colors.amber, size: size);
        }),
      );

  static const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  String _formatDate(DateTime d) => '${d.day} ${_months[d.month - 1]} ${d.year}';
}
