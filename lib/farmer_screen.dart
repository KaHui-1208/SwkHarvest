import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:url_launcher/url_launcher.dart';
import 'address_book_screen.dart';
import 'admin_accounts_screen.dart';
import 'admin_review_screen.dart';
import 'chat_screen.dart';
import 'feedback_directory_screen.dart';
import 'location_picker_screen.dart';
import 'login_screen.dart';
import 'notification_screen.dart';
import 'registration_screen.dart';
import 'services/api_service.dart';
import 'services/chat_translator.dart';
import 'services/push_service.dart';
import 'services/session.dart';
import 'user_profile_screen.dart';
import 'verification_screen.dart';
import 'sarawak_divisions.dart';
import 'widgets/filter_panel.dart';
import 'widgets/listing_translation.dart';
import 'widgets/photo_viewer.dart';
import 'widgets/center_notice.dart';
import 'widgets/responsive_grid.dart';
import 'l10n/app_lang.dart';

/// Listing types. Free, donation and lower price are "surplus" produce and
/// are always posted under Limited Time.
const Map<String, String> kListingTypeLabels = {
  'standard': 'Standard',
  'free': 'Free',
  'donation': 'Donation',
  'discount': 'Lower Price',
};
const Map<String, String> kListingTypeHints = {
  'standard': 'Normal produce at your usual price.',
  'free': 'Surplus produce given away for free to anyone.',
  'donation': 'Surplus produce donated to charities, food banks or communities (RM 0).',
  'discount': 'Surplus produce sold below your usual price.',
};

/// The listing's type; old listings only have the isFree flag.
String listingTypeOf(Map<String, dynamic> crop) {
  final t = (crop['listingType'] ?? '').toString();
  if (kListingTypeLabels.containsKey(t) && t != 'standard') return t;
  return crop['isFree'] == true ? 'free' : 'standard';
}


class FarmerScreen extends StatefulWidget {
  final String? accountType; // 'personal' or 'business'
  final String? userName;    // 'Ethan' or 'ProRestaurantXXX'
  final String? userEmail;   // email
  final String? userLoc;     // location
  final String? verificationCode; // IC or SSM

  const FarmerScreen({
    super.key,
    this.accountType,
    this.userName,
    this.userEmail,
    this.userLoc,
    this.verificationCode,
  });

  @override
  State<FarmerScreen> createState() => _FarmerScreenState();
}

class _FarmerScreenState extends State<FarmerScreen> with WidgetsBindingObserver {
  /// Not logged in: the guest can only browse the Marketplace (Browse Crops).
  /// Everything else asks them to log in or register first.
  bool get _isGuest => (widget.userEmail ?? '').trim().isEmpty;

  /// For guests: shows the "log in or register" sheet and returns true, so
  /// the caller stops. Returns false (does nothing) for logged-in users.
  bool get _canTrade => _myAccount['verified'] == true || _myAccount['isAdmin'] == true;

  /// Unverified accounts can only view (MyKad + face check, or SSM, not
  /// passed): no buying and no chatting. Returns true when the user is NOT
  /// allowed (and has been shown why), like [_requireLogin]. [chat] picks
  /// the wording. The server checks this again (utils/verification.js).
  Future<bool> _requireVerified({bool chat = false}) async {
    if (!_canTrade) await _loadMyAccount(); // may have just passed
    if (!mounted) return true;
    if (_canTrade) return false;
    final status = (_myAccount['verificationStatus'] ?? 'unverified').toString();
    final checking = status == 'pending';
    final message = _myAccount['faceVerificationStatus'] == 'checking'
        ? 'We are still checking your face against your MyKAD. You can buy and chat once it passes - you will get a notification in a minute or two.'
        : checking
            ? 'An admin is checking your documents. You can buy and chat once they approve - you will get a notification.'
            : status == 'rejected'
                ? 'Your verification did not pass. Do the check again, or ask an admin for help in Profile > Verification.'
                : 'To keep buyers and sellers safe, unverified accounts can only view. Verify your MyKAD and face (or SSM) to buy and chat. You can still message SwkHarvest Support.';
    await showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Icon(checking ? LucideIcons.scanFace : LucideIcons.shieldAlert, size: 36, color: const Color(0xFF059669)),
              const SizedBox(height: 12),
              Text(
                tr(checking ? 'Verification in progress' : chat ? 'Verify your account to chat' : 'Verify your account to buy'),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
              ),
              const SizedBox(height: 8),
              Text(
                tr(message),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 13, color: Color(0xFF64748B)),
              ),
              const SizedBox(height: 20),
              if (!checking)
                ElevatedButton(
                  onPressed: () {
                    Navigator.pop(sheet);
                    _openVerification();
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF059669),
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: Text(tr('Verify now'), style: const TextStyle(fontWeight: FontWeight.bold)),
                ),
              TextButton(
                onPressed: () => Navigator.pop(sheet),
                child: Text(tr(checking ? 'OK' : 'Not now'), style: const TextStyle(color: Color(0xFF64748B))),
              ),
            ],
          ),
        ),
      ),
    );
    return true;
  }

  bool _requireLogin([String? reason]) {
    if (!_isGuest) return false;
    showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Icon(LucideIcons.lock, size: 36, color: Color(0xFF059669)),
              const SizedBox(height: 12),
              Text(
                tr('Log in to continue'),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
              ),
              const SizedBox(height: 8),
              Text(
                tr(reason ?? 'Log in or create a free account to use this feature.'),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 13, color: Color(0xFF64748B)),
              ),
              const SizedBox(height: 20),
              ElevatedButton(
                onPressed: () {
                  Navigator.pop(sheet);
                  Navigator.push(context, MaterialPageRoute(builder: (_) => const LoginScreen()));
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF059669),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                child: Text(tr('Log In'), style: const TextStyle(fontWeight: FontWeight.bold)),
              ),
              const SizedBox(height: 10),
              OutlinedButton(
                onPressed: () {
                  Navigator.pop(sheet);
                  // Login screen underneath, so finishing registration lands there.
                  Navigator.push(context, MaterialPageRoute(builder: (_) => const LoginScreen()));
                  Navigator.push(context, MaterialPageRoute(builder: (_) => const RegistrationScreen()));
                },
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF059669),
                  side: const BorderSide(color: Color(0xFF059669)),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                child: Text(tr('Register'), style: const TextStyle(fontWeight: FontWeight.bold)),
              ),
              TextButton(
                onPressed: () => Navigator.pop(sheet),
                child: Text(tr('Keep browsing'), style: const TextStyle(color: Color(0xFF64748B))),
              ),
            ],
          ),
        ),
      ),
    );
    return true;
  }

  int _bottomNavIndex = 0; // 0: Crops, 1: Orders, 2: Messages
  bool _showNotifications = false;

  // Section tabs for Farmers
  int _farmerSubsectionIndex = 1; // 0: My Harvest Listings, 1: Browse Crops (main, shown first), 2: Sourcing Requests
  // Marketplace lists (My Listings, Browse Crops, Requests) share one scroll
  // controller, and so do the Orders lists (My Contract, My Order); only one
  // list is on screen at a time. Used by the "Back to top" button.
  final ScrollController _marketScroll = ScrollController();
  final ScrollController _ordersScroll = ScrollController();
  int _requestFilterIndex = 0; // 0: All Requests, 1: Buyer Demands, 2: My Sourcing Requests
  int _contractsSubTabNavIndex = 0; // 0: My Contracts (Sales), 1: My Orders (Farmer Purchases)

  // Farmer's own harvest listings, loaded from the backend database — no mock data.
  List<Map<String, dynamic>> _myListings = [];
  bool _isLoadingMyListings = true;
  String? _myListingsError;

  // Every farmer's published listings (Browse Crops marketplace), loaded from
  // the backend database — includes the current farmer's own posts too.
  List<Map<String, dynamic>> _marketplaceListings = [];
  bool _isLoadingMarketplace = true;
  String? _marketplaceError;

  // Marketplace search, Shopee-style: text search + Filter panel + sort bar
  // (widgets/filter_panel.dart). Filter groups: see _marketFilterGroups().
  String _searchQuery = '';
  final TextEditingController _marketSearchController = TextEditingController();
  FilterValues _marketFilter = const FilterValues();
  String _marketSort = 'relevance'; // relevance | latest | rating | priceAsc | priceDesc

  // Sourcing requests search, same style (see _requestFilterGroups()).
  String _requestSearch = '';
  final TextEditingController _requestSearchController = TextEditingController();
  FilterValues _requestFilter = const FilterValues();
  String _requestSort = 'relevance'; // relevance (urgent first) | latest | rating | priceAsc | priceDesc

  // Sourcing requests (buyer demands) loaded from the backend database;
  // expired requests are filtered out by the server.
  List<Map<String, dynamic>> _buyerRequests = [];
  bool _isLoadingRequests = true;
  String? _requestsError;

  // The bell's notifications, loaded from the server (new orders, payments,
  // order steps, reviews, chat messages, deal answers). Refreshed every 15 s.
  List<Map<String, dynamic>> _notifications = [];
  Timer? _notificationsTimer;

  // Unread chat messages, shown as a badge on the bottom Messages icon.
  // Refreshed with the notifications (every 15 s, on app resume and on a
  // push), and live from the inbox while the Messages tab is open.
  int _unreadMessages = 0;

  void _setUnreadMessages(int count) {
    if (mounted && count != _unreadMessages) setState(() => _unreadMessages = count);
  }

  Future<void> _loadUnreadMessages() async {
    final email = widget.userEmail?.toLowerCase().trim() ?? '';
    if (email.isEmpty) return;
    try {
      final list = await ApiService.getConversations(email);
      // Archived chats don't count (a new message un-archives them anyway).
      _setUnreadMessages(list
          .where((c) => c['archived'] != true)
          .fold<int>(0, (sum, c) => sum + ((c['unreadCount'] as num?)?.toInt() ?? 0)));
    } catch (_) {
      // Keep the last count; the next refresh tries again.
    }
  }

  Future<void> _loadNotifications() async {
    final email = widget.userEmail?.toLowerCase().trim() ?? '';
    if (email.isEmpty) return;
    _loadUnreadMessages();
    try {
      final items = await ApiService.getNotifications(email);
      if (!mounted) return;
      setState(() {
        _notifications = [
          for (final n in items)
            {
              'id': n['id'].toString(),
              'title': n['title'] ?? '',
              'message': n['message'] ?? '',
              'type': n['type'] ?? 'info',
              'target': n['target'] ?? '',
              'isRead': n['isRead'] == true,
              'time': _timeAgo(DateTime.tryParse(n['createdAt']?.toString() ?? '')?.toLocal()),
            },
        ];
      });
    } catch (_) {
      // Keep the last list; the next refresh tries again.
    }
  }

  // "Just now", "5 min ago", "3 hours ago", "2 days ago", or the date.
  String _timeAgo(DateTime? t) {
    if (t == null) return '';
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 1) return 'Just now';
    if (d.inMinutes < 60) return trf('{0} min ago', [d.inMinutes]);
    if (d.inHours < 24) return trf('{0} hour{1} ago', [d.inHours, d.inHours == 1 ? '' : 's']);
    if (d.inDays < 7) return trf('{0} day{1} ago', [d.inDays, d.inDays == 1 ? '' : 's']);
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${t.day} ${months[t.month - 1]} ${t.year}';
  }

  // Tapping a notification marks it read and opens the related tab.
  void _openNotification(String id) {
    final idx = _notifications.indexWhere((n) => n['id'] == id);
    if (idx == -1) return;
    final n = _notifications[idx];
    final wasUnread = n['isRead'] == false;
    final target = n['target'];
    setState(() {
      n['isRead'] = true;
      if (target == 'orders' || target == 'chat') {
        _showNotifications = false;
        _bottomNavIndex = target == 'orders' ? 1 : 2;
      }
    });
    if (target == 'orders') {
      _loadOrders();
      _startOrdersPolling();
    } else if (target == 'chat') {
      _stopOrdersPolling();
    }
    final email = widget.userEmail?.toLowerCase().trim() ?? '';
    if (wasUnread && email.isNotEmpty) {
      ApiService.markNotificationRead(id, email).catchError((_) {});
    }
  }

  // A phone push was tapped: open its tab and mark it read, like tapping it
  // in the bell list.
  Future<void> _openFromPush(String target, String? notificationId) async {
    await _loadNotifications();
    if (!mounted) return;
    if (notificationId != null && _notifications.any((n) => n['id'] == notificationId)) {
      _openNotification(notificationId);
      return;
    }
    if (target == 'orders' || target == 'chat') {
      setState(() {
        _showNotifications = false;
        _bottomNavIndex = target == 'orders' ? 1 : 2;
      });
      if (target == 'orders') {
        _loadOrders();
        _startOrdersPolling();
      }
    }
  }

  void _markAllNotificationsRead() {
    setState(() {
      for (final n in _notifications) {
        n['isRead'] = true;
      }
    });
    final email = widget.userEmail?.toLowerCase().trim() ?? '';
    if (email.isNotEmpty) ApiService.markAllNotificationsRead(email).catchError((_) {});
  }

  // Orders loaded from the backend database, created when a buyer accepts a
  // deal in chat. "My Contract" = orders where this user is the seller,
  // "My Order" = orders where this user is the buyer.
  List<Map<String, dynamic>> _myContracts = [];
  List<Map<String, dynamic>> _myOrders = [];
  bool _isLoadingOrders = true;
  String? _ordersError;

  // Logged-in user's profile photo (data URL), shown on the Profile tab.
  String _myProfilePhoto = '';
  bool _isUploadingPhoto = false;

  // The user's own account from the server (name, phone, division, masked
  // ID, member since, saved addresses). Empty until loaded.
  Map<String, dynamic> _myAccount = {};

  /// Current name: the edited one once the account has loaded.
  String? get _myName {
    final n = (_myAccount['name'] ?? '').toString().trim();
    return n.isNotEmpty ? n : widget.userName;
  }

  /// Home division, e.g. "Kuching Division".
  String? get _myLoc {
    final d = (_myAccount['division'] ?? '').toString().trim();
    if (d.isNotEmpty) return d.endsWith('Division') ? d : '$d Division';
    return widget.userLoc;
  }

  List<Map<String, dynamic>> get _myAddresses {
    final list = _myAccount['addresses'];
    return list is List ? list.whereType<Map<String, dynamic>>().toList() : [];
  }

  Future<void> _loadMyAccount() async {
    final email = widget.userEmail ?? '';
    if (email.isEmpty) return;
    try {
      final account = await ApiService.getMyAccount(email);
      if (!mounted || account.isEmpty) return;
      setState(() => _myAccount = account);
    } catch (_) {
      // Profile falls back to the login details.
    }
  }

  Future<void> _editMyName() async {
    final email = widget.userEmail ?? '';
    if (email.isEmpty) return;
    final controller = TextEditingController(text: _myName ?? '');
    final newName = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(tr('Edit Name'), style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 60,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(
            labelText: tr('Display name'),
            helperText: tr('Shown on your listings, requests and chats'),
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: Text(tr('Cancel'))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF059669), foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(c, controller.text.trim()),
            child: Text(tr('Save')),
          ),
        ],
      ),
    );
    if (newName == null || newName == _myName) return;
    await _saveMyAccount(name: newName, done: 'Name updated');
  }

  Future<void> _editMyPhone() async {
    final controller = TextEditingController(text: (_myAccount['phoneNumber'] ?? '').toString());
    final newPhone = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(tr('Phone Number'), style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: TextInputType.phone,
          decoration: InputDecoration(
            labelText: tr('Malaysian phone number'),
            hintText: tr('e.g. +60123456789'),
            helperText: tr('Trade partners call this number about deliveries\nand pickups. You can also log in with it.'),
            helperMaxLines: 3,
            prefixIcon: Icon(LucideIcons.phone, size: 16),
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: Text(tr('Cancel'))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF059669), foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(c, controller.text.trim()),
            child: Text(tr('Save')),
          ),
        ],
      ),
    );
    if (newPhone == null || newPhone.isEmpty || newPhone == _myAccount['phoneNumber']) return;
    await _saveMyAccount(phoneNumber: newPhone, done: 'Phone number updated');
  }

  /// Opens the phone's dialer for [phone].
  Future<void> _callPhone(String phone) async {
    final number = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    if (number.isEmpty) return;
    final ok = await launchUrl(Uri(scheme: 'tel', path: number));
    if (!ok && mounted) {
      showCenterNotice(context, SnackBar(content: Text(trf('Could not open the dialer. Call {0}', [phone])), backgroundColor: Colors.red));
    }
  }

  /// Who to call about an order: the buyer for the seller, the seller for
  /// the buyer, with Call and Chat buttons.
  Widget _buildOrderContactCard(Map<String, dynamic> ord, {required bool isSeller, required bool isPickup}) {
    final name = ((isSeller ? ord['buyer'] : ord['farmer']) ?? (isSeller ? 'Buyer' : 'Seller')).toString();
    final email = ((isSeller ? ord['buyerEmail'] : ord['sellerEmail']) ?? '').toString();
    final phone = ((isSeller ? ord['buyerPhone'] : ord['sellerPhone']) ?? '').toString();
    final String hint;
    if (isSeller) {
      hint = isPickup ? 'Call the buyer when the order is ready to collect.' : 'Call the buyer when you arrive.';
    } else {
      hint = isPickup ? 'Call the seller when you arrive to collect.' : 'Call the seller about your delivery.';
    }
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFFEFF6FF),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFBFDBFE)),
      ),
      child: Row(
        children: [
          const Icon(LucideIcons.phone, size: 16, color: Color(0xFF1D4ED8)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  trf('{0}: {1}', [isSeller ? 'BUYER' : 'SELLER', name]),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF1E3A8A)),
                ),
                const SizedBox(height: 2),
                Text(
                  tr(phone.isEmpty ? 'No phone number - use chat' : phone),
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                ),
                Text(tr(hint), style: const TextStyle(fontSize: 9.5, color: Color(0xFF475569))),
              ],
            ),
          ),
          if (phone.isNotEmpty)
            ElevatedButton.icon(
              onPressed: () => _callPhone(phone),
              icon: const Icon(LucideIcons.phoneCall, size: 13),
              label: Text(tr('Call'), style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF059669),
                foregroundColor: Colors.white,
                elevation: 0,
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 10),
              ),
            ),
          if (email.isNotEmpty)
            IconButton(
              tooltip: tr('Chat'),
              visualDensity: VisualDensity.compact,
              onPressed: () => _openChatWith(contactEmail: email, contactName: name),
              icon: const Icon(LucideIcons.messageCircle, size: 18, color: Color(0xFF1D4ED8)),
            ),
        ],
      ),
    );
  }

  Future<void> _editMyDivision() async {
    String? selected = matchSarawakDivision(_myLoc);
    final picked = await showDialog<String>(
      context: context,
      builder: (c) => SimpleDialog(
        title: Text(tr('Home Division'), style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        children: kSarawakDivisions
            .map((d) => SimpleDialogOption(
                  onPressed: () => Navigator.pop(c, d),
                  child: Row(
                    children: [
                      Icon(d == selected ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                          size: 18, color: const Color(0xFF059669)),
                      const SizedBox(width: 10),
                      Text(tr(d)),
                    ],
                  ),
                ))
            .toList(),
      ),
    );
    if (picked == null || picked == selected) return;
    await _saveMyAccount(division: picked, done: 'Home division updated');
  }

  Future<void> _saveMyAccount({String? name, String? phoneNumber, String? division, required String done}) async {
    final email = widget.userEmail ?? '';
    try {
      final account = await ApiService.updateMyAccount(email, name: name, phoneNumber: phoneNumber, division: division);
      ProfileCache.invalidate(email);
      if (!mounted) return;
      setState(() => _myAccount = account);
      if (name != null) {
        // Listings / requests show the new name after a reload.
        _loadMarketplaceListings();
      }
      showCenterNotice(context, SnackBar(content: Text(tr(done)), backgroundColor: const Color(0xFF059669)));
    } catch (e) {
      if (!mounted) return;
      showCenterNotice(
        context,
        SnackBar(content: Text(tr(e is ApiException ? e.message : 'Could not save. Please try again.')), backgroundColor: Colors.red),
      );
    }
  }

  Future<void> _openMyAddresses() async {
    final email = widget.userEmail ?? '';
    if (email.isEmpty) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AddressBookScreen(
          email: email,
          defaultRecipientName: _myName ?? '',
          defaultPhone: (_myAccount['phoneNumber'] ?? '').toString(),
        ),
      ),
    );
    _loadMyAccount();
  }

  // Logged-in user's rating from reviews received (null = not reviewed yet).
  double? _myRating;
  int _myRatingCount = 0;

  Future<void> _loadMyRating() async {
    final email = widget.userEmail ?? '';
    if (email.isEmpty) return;
    try {
      final data = await ApiService.getReviews(email);
      final summary = (data['summary'] as Map<String, dynamic>?) ?? {};
      if (!mounted) return;
      setState(() {
        _myRating = (summary['average'] as num?)?.toDouble();
        _myRatingCount = (summary['count'] as num?)?.toInt() ?? 0;
      });
    } catch (_) {
      // Keep the last known rating; the card still opens the directory.
    }
  }

  Future<void> _loadMyProfilePhoto() async {
    final email = widget.userEmail ?? '';
    if (email.isEmpty) return;
    final profile = await ProfileCache.get(email);
    if (!mounted) return;
    setState(() => _myProfilePhoto = profile['profilePhoto']?.toString() ?? '');
  }

  Future<void> _changeProfilePhoto() async {
    final email = widget.userEmail ?? '';
    if (email.isEmpty || _isUploadingPhoto) return;

    // Small square-ish picture keeps chats and profile loads fast.
    final img = await _pickListingImage(maxWidth: 400, imageQuality: 75);
    if (img == null) return;

    setState(() => _isUploadingPhoto = true);
    try {
      await ApiService.updateProfilePhoto(email, img.dataUrl);
      ProfileCache.invalidate(email);
      if (!mounted) return;
      setState(() => _myProfilePhoto = img.dataUrl);
      showCenterNotice(context, 
        SnackBar(content: Text(tr('Profile photo updated')), backgroundColor: Color(0xFF059669)),
      );
    } catch (e) {
      if (!mounted) return;
      showCenterNotice(context, 
        SnackBar(content: Text(tr(e.toString())), backgroundColor: Colors.red),
      );
    } finally {
      if (mounted) setState(() => _isUploadingPhoto = false);
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (_isGuest) {
      // Guest: open on Browse Crops and load nothing that needs a login.
      _farmerSubsectionIndex = 1;
      _isLoadingMyListings = false;
      _isLoadingRequests = false;
      _isLoadingOrders = false;
      _loadMarketplaceListings();
      return;
    }
    // "Pay Now" on a chat checkout card uses this screen's Stripe flow.
    ChatConversationScreen.payOrder = _payOrderById;
    _loadNotifications();
    _notificationsTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted) _loadNotifications();
    });
    _loadMyListings();
    _loadMyProfilePhoto();
    _loadMyRating();
    _loadMyAccount();
    // Phone push notifications (when Firebase is set up).
    PushService.start(
      email: widget.userEmail?.toLowerCase().trim() ?? '',
      onOpen: _openFromPush,
      onForegroundMessage: _loadNotifications,
    );
    _loadMarketplaceListings();
    _loadRequests();
    _loadOrders();
  }

  // Loads this user's orders (sales and purchases) from the backend database.
  // When the orders (and so My Earnings) were last refreshed from the server.
  DateTime? _ordersLoadedAt;
  bool _ordersRequestRunning = false;

  Future<void> _loadOrders() async {
    final email = widget.userEmail?.toLowerCase().trim() ?? '';
    if (email.isEmpty) {
      setState(() => _isLoadingOrders = false);
      return;
    }
    // A poll, a pull-to-refresh and a resume can overlap; one request is enough.
    if (_ordersRequestRunning) return;
    _ordersRequestRunning = true;
    try {
      await _fetchOrders(email);
    } finally {
      _ordersRequestRunning = false;
    }
  }

  Future<void> _fetchOrders(String email) async {

    setState(() {
      _isLoadingOrders = _myContracts.isEmpty && _myOrders.isEmpty;
      _ordersError = null;
    });

    try {
      final orders = await ApiService.getOrders(email);
      if (!mounted) return;

      // Unsaved review drafts and attached PDFs only live in the app, so carry
      // them over from the previous copy of each order (saved reviews come
      // from the database).
      Map<String, dynamic> withLocalFields(Map<String, dynamic> fresh, List<Map<String, dynamic>> previous) {
        final old = previous.firstWhere((p) => p['dbId'] != null && p['dbId'] == fresh['dbId'], orElse: () => const {});
        for (final entry in old.entries) {
          fresh.putIfAbsent(entry.key, () => entry.value);
        }
        return fresh;
      }

      final newOrders = [
        for (final o in orders)
          if (o['buyerEmail'] == email) withLocalFields(_orderToCard(o), _myOrders),
        // Keep marketplace orders placed this session (not saved to the database yet).
        ..._myOrders.where((o) => o['dbId'] == null),
      ];

      final newContracts = [
        for (final o in orders)
          if (o['sellerEmail'] == email) withLocalFields(_orderToCard(o), _myContracts),
      ];

      // An order that should send the user to History for review: one that
      // reached Received / Picked Up since the last load or, on the first load,
      // the latest one completed in the past 7 days that this user hasn't
      // reviewed yet. [ratingKey] is the review this user writes on it.
      final weekAgo = DateTime.now().subtract(const Duration(days: 7));
      Map<String, dynamic> toReview(List<Map<String, dynamic>> list, Map<String, String>? known, String ratingKey) {
        return list.firstWhere(
          (o) {
            final id = o['dbId']?.toString();
            if (id == null || !_isOrderCompleted(o) || o[ratingKey] != null || _promptedReviewIds.contains(id)) {
              return false;
            }
            if (known == null) return (o['proofAt'] as DateTime?)?.isAfter(weekAgo) == true;
            final before = known[id];
            return before != null && before != o['status'];
          },
          orElse: () => const {},
        );
      }

      // Buyer rates the seller (sellerRating); seller rates the buyer (buyerRating).
      final purchaseToReview = toReview(newOrders, _knownPurchaseStatus, 'sellerRating');
      final contractToReview = toReview(newContracts, _knownContractStatus, 'buyerRating');

      setState(() {
        _myContracts = newContracts;
        _myOrders = newOrders;
        _isLoadingOrders = false;
        _ordersLoadedAt = DateTime.now();
      });
      _rememberOrderStatuses();

      // An order just completed (or is still waiting for this user's review):
      // go to the matching History page to rate and review it.
      if (purchaseToReview.isNotEmpty) {
        _openOrderHistory(asSeller: false, focusId: purchaseToReview['dbId'].toString());
      } else if (contractToReview.isNotEmpty) {
        _openOrderHistory(asSeller: true, focusId: contractToReview['dbId'].toString());
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _ordersError = e.toString();
        _isLoadingOrders = false;
      });
    }
  }

  /// Saves the rating & feedback typed on a completed order card. The buyer's
  /// review rates the seller; the seller's review rates the buyer.
  Future<void> _submitOrderReview(Map<String, dynamic> ord, void Function(VoidCallback fn) refresh) async {
    final text = (ord['tempFeedback'] ?? '').toString().trim();
    if (text.isEmpty) {
      showCenterNotice(context, 
        SnackBar(content: Text(tr('⚠️ Please write some feedback before submitting.'))),
      );
      return;
    }
    final dbId = ord['dbId']?.toString();
    final email = widget.userEmail?.toLowerCase().trim() ?? '';
    if (dbId == null || email.isEmpty) {
      showCenterNotice(context, 
        SnackBar(content: Text(tr('This order cannot be reviewed.')), backgroundColor: Colors.red),
      );
      return;
    }

    refresh(() => ord['reviewSubmitting'] = true);
    try {
      final updated = await ApiService.reviewOrder(
        orderId: dbId,
        email: email,
        rating: (ord['tempRating'] as int?) ?? 5,
        feedback: text,
      );
      if (!mounted) return;
      final fresh = _orderToCard(updated);
      refresh(() {
        // Update the card in place so every list holding it sees the review.
        ord.addAll(fresh);
        ord.remove('reviewSubmitting');
        ord.remove('tempRating');
        ord.remove('tempFeedback');
      });
      showCenterNotice(context, 
        SnackBar(content: Text(tr('⭐ Rating & feedback saved. Thank you!')), backgroundColor: Color(0xFF059669)),
      );
    } catch (e) {
      if (!mounted) return;
      refresh(() => ord.remove('reviewSubmitting'));
      showCenterNotice(context, 
        SnackBar(content: Text(tr(e.toString())), backgroundColor: Colors.red),
      );
    }
  }

  // --- Auto-open History when an order completes ---------------------------
  // Status of each purchase / contract at the last load (null until the first
  // load).
  Map<String, String>? _knownPurchaseStatus;
  Map<String, String>? _knownContractStatus;
  // Orders already sent to History for review this session.
  final Set<String> _promptedReviewIds = {};
  bool _isHistoryOpen = false;
  // Refreshes orders while the Orders tab is open, so the buyer notices when
  // the seller marks a delivery as Arrived, and the seller notices when the
  // buyer confirms a pickup.
  Timer? _ordersPollTimer;

  void _rememberOrderStatuses() {
    Map<String, String> statuses(List<Map<String, dynamic>> list) => {
          for (final o in list)
            if (o['dbId'] != null) o['dbId'].toString(): (o['status'] ?? '').toString(),
        };
    _knownPurchaseStatus = statuses(_myOrders);
    _knownContractStatus = statuses(_myContracts);
  }

  void _startOrdersPolling() {
    _ordersPollTimer?.cancel();
    _ordersPollTimer = Timer.periodic(const Duration(seconds: 8), (_) {
      // Paused while History is open so a review being typed isn't disturbed;
      // closing History reloads straight away.
      if (mounted && _bottomNavIndex == 1 && !_isHistoryOpen) _loadOrders();
    });
  }

  void _stopOrdersPolling() {
    _ordersPollTimer?.cancel();
    _ordersPollTimer = null;
  }

  // Back from the background (e.g. after the Stripe page or another app):
  // the other side may have paid or confirmed meanwhile, so reload now.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) _loadNotifications();
    if (state == AppLifecycleState.resumed && mounted && _bottomNavIndex == 1 && !_isHistoryOpen) {
      _loadOrders();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _marketScroll.dispose();
    _ordersScroll.dispose();
    _marketSearchController.dispose();
    _requestSearchController.dispose();
    if (ChatConversationScreen.payOrder == _payOrderById) ChatConversationScreen.payOrder = null;
    _notificationsTimer?.cancel();
    _stopOrdersPolling();
    super.dispose();
  }

  /// Converts a database order into the map shape the order cards use.
  Map<String, dynamic> _orderToCard(Map<String, dynamic> o) {
    final isDelivery = o['method'] == 'delivery';
    final date = DateTime.tryParse(o['date']?.toString() ?? '')?.toLocal();
    final created = DateTime.tryParse(o['createdAt']?.toString() ?? '')?.toLocal();
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    String fmt(DateTime d) => '${d.day} ${months[d.month - 1]} ${d.year}';
    final quantity = o['quantity'] as num? ?? 0;

    return {
      'dbId': o['id'],
      'id': o['orderNumber'] ?? '',
      'cropName': o['item'] ?? 'Produce',
      'quantity': quantity == quantity.roundToDouble() ? quantity.toInt() : quantity,
      'unit': o['unit'] ?? 'kg',
      'price': (o['totalPrice'] as num? ?? 0).toDouble(),
      'farmer': o['sellerName'],
      'buyer': o['buyerName'],
      'status': o['status'] ?? 'Preparing',
      'method': o['method'],
      'address': (o['deliveryAddress'] ?? '').toString().isNotEmpty
          ? trf('Deliver to: {0}', [o['deliveryAddress']])
          : (o['pickupLocation'] ?? '').toString().isNotEmpty
              ? trf('Self-pickup at: {0}', [o['pickupLocation']])
              : '${isDelivery ? 'Delivery' : 'Self-collection'}${date == null ? '' : ' on ${fmt(date)}'}',
      'pickupLocation': o['pickupLocation'],
      'pickupLat': (o['pickupLat'] as num?)?.toDouble(),
      'pickupLng': (o['pickupLng'] as num?)?.toDouble(),
      'deliveryAddress': o['deliveryAddress'],
      'deliveryLat': (o['deliveryLat'] as num?)?.toDouble(),
      'deliveryLng': (o['deliveryLng'] as num?)?.toDouble(),
      'serviceFee': (o['serviceFee'] as num? ?? 0).toDouble(),
      // SwkHarvest's escrow cut; the seller gets the rest (incl. delivery fee).
      'platformFee': (o['platformFee'] as num? ?? o['serviceFee'] as num? ?? 0).toDouble(),
      'deliveryFare': (o['deliveryFare'] as Map?)?.cast<String, dynamic>(),
      'date': created == null ? 'Today' : fmt(created),
      // Extra details used by the purchase invoice.
      'pricePerUnit': (o['pricePerUnit'] as num?)?.toDouble(),
      // Fulfilment progress for the order card and transaction history.
      'statusHistory': [
        for (final h in (o['statusHistory'] as List? ?? const []))
          if (h is Map) {'status': h['status'], 'at': DateTime.tryParse(h['at']?.toString() ?? '')?.toLocal()},
      ],
      'proofImage': o['proofImage'],
      // Stripe payment
      'paymentStatus': o['paymentStatus'] ?? 'unpaid',
      'paymentOption': o['paymentOption'] ?? 'online',
      // Deal orders: 'pending' until the buyer chooses payment & address in chat.
      'checkoutStatus': o['checkoutStatus'] ?? 'confirmed',
      'source': o['source'] ?? 'deal',
      'paidAt': DateTime.tryParse(o['paidAt']?.toString() ?? '')?.toLocal(),
      'amountPaid': (o['amountPaid'] as num? ?? 0).toDouble(),
      'paymentMethod': (o['paymentMethod'] ?? '').toString(),
      // In-app escrow of the seller's share: held after payment, released
      // when the buyer confirms receiving / picking up the goods.
      'sellerPayment': (o['sellerPayment'] ?? 'none').toString(),
      'sellerAmount': (o['sellerAmount'] as num? ?? 0).toDouble(),
      'sellerPaymentReleasedAt': DateTime.tryParse(o['sellerPaymentReleasedAt']?.toString() ?? '')?.toLocal(),
      // Buyer cancellation and the Stripe refund of an online payment.
      'cancelReason': (o['cancelReason'] ?? '').toString(),
      'cancelNote': (o['cancelNote'] ?? '').toString(),
      'cancelledAt': DateTime.tryParse(o['cancelledAt']?.toString() ?? '')?.toLocal(),
      'refundStatus': (o['refundStatus'] ?? 'none').toString(),
      'refundAmount': (o['refundAmount'] as num? ?? 0).toDouble(),
      'refundRequestedAt': DateTime.tryParse(o['refundRequestedAt']?.toString() ?? '')?.toLocal(),
      'refundedAt': DateTime.tryParse(o['refundedAt']?.toString() ?? '')?.toLocal(),
      // Reviews: sellerRating = the buyer's rating of the seller, buyerRating =
      // the seller's rating of the buyer.
      'sellerRating': (o['sellerRating'] as num?)?.toInt(),
      'sellerFeedback': o['sellerFeedback'] ?? '',
      'buyerRating': (o['buyerRating'] as num?)?.toInt(),
      'buyerFeedback': o['buyerFeedback'] ?? '',
      'proofAt': DateTime.tryParse(o['proofAt']?.toString() ?? '')?.toLocal(),
      'sellerEmail': o['sellerEmail'],
      'buyerEmail': o['buyerEmail'],
      'buyerPhone': (o['buyerPhone'] ?? '').toString(),
      'sellerPhone': (o['sellerPhone'] ?? '').toString(),
      'scheduledDate': date == null ? null : fmt(date),
    };
  }

  // Loads every live sourcing request from the backend database.
  /// [quiet]: pull-to-refresh - keeps the list on screen instead of the
  /// full-screen spinner, and a failure only shows a notice.
  Future<void> _loadRequests({bool quiet = false}) async {
    if (!quiet) {
      setState(() {
        _isLoadingRequests = true;
        _requestsError = null;
      });
    }

    try {
      final requests = await ApiService.getRequests();
      if (!mounted) return;
      setState(() {
        _buyerRequests = requests;
        _isLoadingRequests = false;
        _requestsError = null;
      });
    } catch (e) {
      if (!mounted) return;
      if (quiet && _requestsError == null) return _refreshFailed(e);
      setState(() {
        _requestsError = e.toString();
        _isLoadingRequests = false;
      });
    }
  }

  void _refreshFailed(Object e) => showCenterNotice(
        context,
        SnackBar(content: Text(tr(e is ApiException ? e.message : 'Could not refresh. Check your internet connection.')), backgroundColor: Colors.red),
      );

  /// Pull-to-refresh for a screen that isn't a list (loading error, nothing
  /// found): makes it scrollable so it can be pulled down too.
  Widget _refreshableMessage(Future<void> Function() onRefresh, Widget child) => LayoutBuilder(
        builder: (context, constraints) => RefreshIndicator(
          color: const Color(0xFF059669),
          onRefresh: onRefresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            children: [ConstrainedBox(constraints: BoxConstraints(minHeight: constraints.maxHeight), child: child)],
          ),
        ),
      );

  Future<void> _refreshMarketplace() => _loadMarketplaceListings(quiet: true);
  Future<void> _refreshRequests() => _loadRequests(quiet: true);

  // Post time limits for sourcing requests, in hours. 1 hour is the
  // "Emergency" post. Must match ALLOWED_DURATION_HOURS in requestRoutes.js.
  static const _requestTimeLimits = <int, String>{
    1: 'Emergency (1 hour)',
    3: '3 hours',
    8: '8 hours',
    24: '1 day',
    72: '3 days',
    168: '7 days',
    336: '14 days',
    720: '30 days',
  };

  bool _isMyRequest(Map<String, dynamic> req) {
    final me = widget.userEmail?.toLowerCase().trim() ?? '';
    return me.isNotEmpty && req['buyerEmail']?.toString().toLowerCase() == me;
  }

  /// "Just now", "3h ago", "2 days ago" for when a request was posted.
  String _requestPostedLabel(Map<String, dynamic> req) {
    final created = DateTime.tryParse(req['createdAt']?.toString() ?? '');
    if (created == null) return '';
    final diff = DateTime.now().difference(created.toLocal());
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inHours < 1) return trf('{0}m ago', [diff.inMinutes]);
    if (diff.inDays < 1) return trf('{0}h ago', [diff.inHours]);
    return diff.inDays == 1 ? 'Yesterday' : trf('{0} days ago', [diff.inDays]);
  }

  /// "Expires in 5 days", "Expires in 3h" - time left before the request's
  /// time limit runs out.
  String _requestExpiresLabel(Map<String, dynamic> req) {
    final expires = DateTime.tryParse(req['expiresAt']?.toString() ?? '');
    if (expires == null) return '';
    final left = expires.toLocal().difference(DateTime.now());
    if (left.isNegative) return 'Expired';
    if (left.inHours < 1) return trf('Expires in {0}m', [left.inMinutes]);
    if (left.inDays < 1) return trf('Expires in {0}h', [left.inHours]);
    return left.inDays == 1 ? 'Expires in 1 day' : trf('Expires in {0} days', [left.inDays]);
  }

  /// Splits "#a, b" into ['#a', '#b'], or falls back to category-based tags.
  List<String> _parseRequestTags(String raw, String category) {
    if (raw.trim().isEmpty) return ['#request', '#${category.toLowerCase()}'];
    return raw
        .split(',')
        .map((tag) => tag.trim().startsWith('#') ? tag.trim() : '#${tag.trim()}')
        .where((tag) => tag.length > 1)
        .toList();
  }

  Future<void> _deleteRequest(Map<String, dynamic> req) async {
    try {
      await ApiService.deleteRequest(req['id'].toString(), email: widget.userEmail ?? '');
      if (!mounted) return;
      setState(() => _buyerRequests.removeWhere((item) => item['id'] == req['id']));
      showCenterNotice(context, 
        SnackBar(content: Text(tr('Sourcing request deleted.'))),
      );
    } catch (e) {
      if (!mounted) return;
      showCenterNotice(context, 
        SnackBar(content: Text(tr(e.toString())), backgroundColor: Colors.red),
      );
    }
  }

  // Loads this farmer's harvest listings from the backend database.
  /// [quiet]: pull-to-refresh - keeps the list on screen (no spinner), and
  /// a failure only shows a notice.
  Future<void> _loadMyListings({bool quiet = false}) async {
    final email = widget.userEmail;
    if (email == null || email.isEmpty) {
      setState(() => _isLoadingMyListings = false);
      return;
    }

    if (!quiet) {
      setState(() {
        _isLoadingMyListings = true;
        _myListingsError = null;
      });
    }

    try {
      final listings = await ApiService.getMyListings(email);
      if (!mounted) return;
      setState(() {
        _myListings = listings;
        _isLoadingMyListings = false;
        _myListingsError = null;
      });
    } catch (e) {
      if (!mounted) return;
      if (quiet && _myListingsError == null) return _refreshFailed(e);
      setState(() {
        _myListingsError = e.toString();
        _isLoadingMyListings = false;
      });
    }
  }

  // Loads every farmer's published listings (Browse Crops marketplace) from
  // the backend database — the current farmer's own posts are included.
  Future<void> _loadMarketplaceListings({bool quiet = false}) async {
    if (!quiet) {
      setState(() {
        _isLoadingMarketplace = true;
        _marketplaceError = null;
      });
    }

    try {
      final listings = await ApiService.getAllListings();
      if (!mounted) return;
      setState(() {
        _marketplaceListings = listings;
        _isLoadingMarketplace = false;
        _marketplaceError = null;
      });
    } catch (e) {
      if (!mounted) return;
      if (quiet && _marketplaceError == null) return _refreshFailed(e);
      setState(() {
        _marketplaceError = e.toString();
        _isLoadingMarketplace = false;
      });
    }
  }

  final ImagePicker _picker = ImagePicker();

  /// Asks whether to take a new photo with the camera or pick one from the
  /// gallery. Returns null if the sheet was dismissed.
  Future<ImageSource?> _chooseImageSource() {
    return showModalBottomSheet<ImageSource>(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(16, 16, 16, 4),
              child: Text(tr('Crop Display Image'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
            ),
            ListTile(
              leading: const Icon(LucideIcons.camera, color: Color(0xFF059669)),
              title: Text(tr('Take Photo')),
              subtitle: Text(tr('Use the camera'), style: TextStyle(fontSize: 11)),
              onTap: () => Navigator.pop(c, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(LucideIcons.image, color: Color(0xFF059669)),
              title: Text(tr('Choose from Gallery')),
              subtitle: Text(tr('Pick a photo already on your device'), style: TextStyle(fontSize: 11)),
              onTap: () => Navigator.pop(c, ImageSource.gallery),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  /// Opens the device's photo gallery, reads the picked image, and returns
  /// it as a `data:` URL (base64) along with the original file name. Returns
  /// null if the user cancelled the picker or the image was too large.
  Future<({String dataUrl, String name})?> _pickListingImage({
    double maxWidth = 1600,
    int imageQuality = 80,
    ImageSource source = ImageSource.gallery,
  }) async {
    try {
      final XFile? picked = await _picker.pickImage(
        source: source,
        maxWidth: maxWidth,
        maxHeight: maxWidth,
        imageQuality: imageQuality,
      );
      if (picked == null) return null;

      final bytes = await picked.readAsBytes();

      // ~7MB raw cap keeps the base64 payload under the backend's 10MB limit
      if (bytes.lengthInBytes > 7 * 1024 * 1024) {
        if (mounted) {
          showCenterNotice(context, 
            SnackBar(
              content: Text(tr('Image is too large. Please choose one under 7 MB.')),
              backgroundColor: Colors.red,
            ),
          );
        }
        return null;
      }

      final mime = picked.mimeType ??
          (picked.name.toLowerCase().endsWith('.png') ? 'image/png' : 'image/jpeg');

      return (
        dataUrl: 'data:$mime;base64,${base64Encode(bytes)}',
        name: picked.name,
      );
    } catch (e) {
      if (mounted) {
        showCenterNotice(context, 
          SnackBar(
            content: Text(trf('Could not open the photo picker: {0}', [e])),
            backgroundColor: Colors.red,
          ),
        );
      }
      return null;
    }
  }

  /// Resolves a listing's stored image (an http(s) URL from the marketplace
  /// mock data, or a `data:` base64 URL from a real device upload) into an
  /// [ImageProvider], or null when there is no image to show.
  ///
  /// Cached: decoding the base64 on every rebuild (and handing Flutter a new
  /// MemoryImage, which also misses its image cache) made scrolling and the
  /// hide-on-scroll header lag.
  ImageProvider? _listingImageProvider(String? value) {
    if (value == null || value.isEmpty) return null;
    final cached = _listingImages[value];
    if (cached != null) return cached;
    ImageProvider? provider;
    if (value.startsWith('data:')) {
      final comma = value.indexOf(',');
      final base64Part = comma != -1 ? value.substring(comma + 1) : value;
      try {
        provider = MemoryImage(base64Decode(base64Part));
      } catch (_) {
        return null;
      }
    } else {
      provider = NetworkImage(value);
    }
    if (_listingImages.length >= 300) _listingImages.remove(_listingImages.keys.first); // oldest out
    return _listingImages[value] = provider;
  }

  final Map<String, ImageProvider> _listingImages = {};

  /// Confirms with the farmer, then deletes a harvest listing from the
  /// backend database and removes it from the on-screen list.
  Future<void> _confirmDeleteListing(Map<String, dynamic> crop) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: Text(tr('Delete Listing?'), style: TextStyle(fontWeight: FontWeight.bold)),
        content: Text(trf('This will permanently remove "{0}" from your harvest listings.', [crop['name']])),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(tr('Cancel'), style: TextStyle(color: Color(0xFF64748B))),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(tr('Delete'), style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    final id = crop['id']?.toString();
    final email = widget.userEmail;
    if (id == null || email == null || email.isEmpty) {
      showCenterNotice(context, 
        SnackBar(
          content: Text(tr('Could not identify this listing. Please refresh and try again.')),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    try {
      await ApiService.deleteListing(id, farmerEmail: email);
      if (!mounted) return;
      setState(() {
        _myListings.removeWhere((c) => c['id'] == crop['id']);
      });
      _loadMarketplaceListings();
      showCenterNotice(context, 
        SnackBar(
          content: Text(trf('"{0}" listing deleted.', [crop['name']])),
          backgroundColor: Colors.red,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      showCenterNotice(context, 
        SnackBar(
          content: Text(tr(e is ApiException ? e.message : 'Failed to delete listing. Please try again.')),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: Row(
          children: [
            const Icon(LucideIcons.sprout, color: Color(0xFF059669)),
            const SizedBox(width: 8),
            Text(
              tr('SwkHarvest'),
              style: TextStyle(
                fontWeight: FontWeight.w800,
                color: const Color(0xFF0F172A),
                fontSize: 18,
              ),
            ),
          ],
        ),
        actions: [
          // ENG | 中文, beside the notification bell (requirements Part D #7).
          const Center(child: LanguageToggle()),
          const SizedBox(width: 4),
          Stack(
            alignment: Alignment.center,
            children: [
              IconButton(
                icon: const Icon(LucideIcons.bell, size: 18, color: Colors.grey),
                onPressed: () {
                  if (_requireLogin('Log in to see your notifications.')) return;
                  setState(() {
                    _showNotifications = !_showNotifications;
                  });
                  if (_showNotifications) _loadNotifications(); // show the latest
                },
                tooltip: tr('Notifications'),
              ),
              if (_notifications.any((n) => n['isRead'] == false))
                Positioned(
                  right: 8,
                  top: 8,
                  child: Container(
                    padding: const EdgeInsets.all(2),
                    decoration: BoxDecoration(
                      color: Colors.red,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    constraints: const BoxConstraints(
                      minWidth: 14,
                      minHeight: 14,
                    ),
                    child: Text(
                      tr(_notifications.where((n) => n['isRead'] == false).length.toString()),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 8,
                        fontWeight: FontWeight.bold,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
            ],
          ),
          if (_isGuest)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: TextButton(
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const LoginScreen())),
                child: Text(tr('Log In'), style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF059669))),
              ),
            )
          else
            IconButton(
              icon: const Icon(LucideIcons.logOut, size: 18, color: Colors.grey),
              onPressed: _handleLogout,
              tooltip: tr('Sign Out'),
            )
        ],
        backgroundColor: Colors.white,
        elevation: 0.5,
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _bottomNavIndex,
        type: BottomNavigationBarType.fixed,
        selectedItemColor: const Color(0xFF059669),
        unselectedItemColor: Colors.grey,
        selectedLabelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11),
        unselectedLabelStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 11),
        onTap: (index) {
          if (index != 0 &&
              _requireLogin(const [
                '',
                'Log in to see and track your orders.',
                'Log in to chat with farmers and buyers.',
                'Log in to see your profile.',
              ][index])) {
            return;
          }
          setState(() {
            _bottomNavIndex = index;
            _showNotifications = false;
          });
          // Pick up orders created from deals accepted since the last visit,
          // and keep refreshing while this tab is open.
          if (index == 1) {
            _loadOrders();
            _startOrdersPolling();
          } else {
            _stopOrdersPolling();
          }
        },
        items: [
          BottomNavigationBarItem(
            icon: Icon(LucideIcons.sprout),
            label: tr('Marketplace'),
          ),
          BottomNavigationBarItem(
            icon: Icon(LucideIcons.shoppingBag),
            label: tr('Orders'),
          ),
          BottomNavigationBarItem(
            icon: Badge(
              isLabelVisible: _unreadMessages > 0,
              label: Text(_unreadMessages > 99 ? '99+' : '$_unreadMessages'),
              backgroundColor: const Color(0xFFDC2626),
              child: const Icon(LucideIcons.messageSquare),
            ),
            label: tr('Messages'),
          ),
          BottomNavigationBarItem(
            icon: Icon(LucideIcons.user),
            label: tr('Profile'),
          ),
        ],
      ),
      body: Stack(
        children: [
          _bottomNavIndex == 0
              ? _buildFarmerMyCrops()
              : _bottomNavIndex == 1
                  ? _buildOrderHistory()
                  : _bottomNavIndex == 2
                      ? ChatScreen(
                          currentUserEmail: widget.userEmail,
                          currentUserName: _myName,
                          onUnreadChanged: _setUnreadMessages,
                        )
                      : _buildProfileScreen(),
          if (_showNotifications) ...[
            GestureDetector(
              onTap: () => setState(() => _showNotifications = false),
              child: Container(
                color: Colors.black.withValues(alpha: 0.35),
              ),
            ),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: NotificationScreen(
                notifications: _notifications,
                onMarkAllRead: _markAllNotificationsRead,
                onMarkAsRead: _openNotification,
                onClose: () {
                  setState(() {
                    _showNotifications = false;
                  });
                },
              ),
            ),
          ],
        ],
      ),
    );
  }

  // Marketplace top area (tab row + search / filters / banner) slides away
  // while the user scrolls down the list and comes back as soon as they
  // scroll up, or reach the top ("quick return").
  bool _marketHeaderHidden = false;
  int _marketHeaderTab = -1; // a different tab shows it again

  void _setMarketHeaderHidden(bool hidden) {
    if (hidden != _marketHeaderHidden) setState(() => _marketHeaderHidden = hidden);
  }

  bool _onMarketScroll(ScrollNotification n) {
    // Only the tab's own vertical list (not card carousels / chip rows).
    if (n.depth != 0 || n.metrics.axis != Axis.vertical) return false;
    if (n.metrics.pixels <= n.metrics.minScrollExtent) {
      _setMarketHeaderHidden(false);
    } else if (n is UserScrollNotification) {
      if (n.direction == ScrollDirection.reverse) _setMarketHeaderHidden(true); // finger moving up
      if (n.direction == ScrollDirection.forward) _setMarketHeaderHidden(false); // finger moving down
    }
    return false;
  }

  /// Wraps a part of the Marketplace top area that hides on scroll.
  Widget _hideOnScroll(Widget child) => ClipRect(
        child: AnimatedAlign(
          duration: const Duration(milliseconds: 150),
          curve: Curves.easeOutCubic,
          alignment: Alignment.bottomCenter,
          heightFactor: _marketHeaderHidden ? 0 : 1,
          child: child,
        ),
      );

  Widget _buildFarmerMyCrops() {
    if (_marketHeaderTab != _farmerSubsectionIndex) {
      _marketHeaderTab = _farmerSubsectionIndex;
      _marketHeaderHidden = false;
    }
    return NotificationListener<ScrollNotification>(
      onNotification: _onMarketScroll,
      child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _hideOnScroll(Container(
          color: Colors.white,
          child: Row(
            children: [
              // Browse Crops is the main tab, so it comes first.
              Expanded(
                child: InkWell(
                  onTap: () => setState(() => _farmerSubsectionIndex = 1),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(
                          color: _farmerSubsectionIndex == 1 ? const Color(0xFF059669) : Colors.transparent,
                          width: 2.5,
                        ),
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          tr('Browse Crops'),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                            color: _farmerSubsectionIndex == 1 ? const Color(0xFF059669) : const Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Expanded(
                child: InkWell(
                  onTap: () {
                    if (_requireLogin('Log in to post and manage your own harvest listings.')) return;
                    setState(() => _farmerSubsectionIndex = 0);
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(
                          color: _farmerSubsectionIndex == 0 ? const Color(0xFF059669) : Colors.transparent,
                          width: 2.5,
                        ),
                      ),
                    ),
                    child: Text(
                      tr('My Listings'),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                        color: _farmerSubsectionIndex == 0 ? const Color(0xFF059669) : const Color(0xFF64748B),
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: InkWell(
                  onTap: () {
                    if (_requireLogin('Log in to see and post sourcing requests.')) return;
                    setState(() => _farmerSubsectionIndex = 2);
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(
                          color: _farmerSubsectionIndex == 2 ? const Color(0xFF059669) : Colors.transparent,
                          width: 2.5,
                        ),
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          tr('Requests'),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                            color: _farmerSubsectionIndex == 2 ? const Color(0xFF059669) : const Color(0xFF64748B),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFEF3C7),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            trf('{0}', [_buyerRequests.length]),
                            style: const TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Color(0xFFB45309)),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        )),
        Expanded(
          child: BackToTopButton(
            controller: _marketScroll,
            resetKey: _farmerSubsectionIndex,
            child: _farmerSubsectionIndex == 0
                ? _buildFarmerCropsList()
                : _farmerSubsectionIndex == 1
                    ? _buildMarketplaceBrowseCrops()
                    : _buildBuyerRequestsSection(isFarmerView: true),
          ),
        ),
      ],
      ),
    );
  }

  /// Filter panel groups for the Marketplace ([allTags] from the listings).
  List<FilterGroup> _marketFilterGroups(List<String> allTags) => [
        const FilterGroup(key: 'category', title: 'Category', options: [
          ('Grains', 'Grains'),
          ('Spices', 'Spices'),
          ('Vegetables', 'Vegetables'),
          ('Fruits', 'Fruits'),
          ('Other', 'Other'),
        ]),
        const FilterGroup(key: 'type', title: 'Listing Type', options: [
          ('standard', 'Standard'),
          ('free', 'Free'),
          ('donation', 'Donation'),
          ('discount', 'Lower Price'),
          ('limited', 'Limited Time'),
        ]),
        FilterGroup(key: 'division', title: 'Location (Division)', options: [
          for (final d in kSarawakDivisions) (d, d.replaceAll(' Division', '')),
        ]),
        const FilterGroup(key: 'method', title: 'Delivery Options', options: [
          ('delivery', 'Delivery'),
          ('pickup', 'Self-pickup'),
        ]),
        const FilterGroup(key: 'rating', title: 'Seller Rating', multi: false, options: [
          ('4.5', '4.5 ★ & up'),
          ('4.0', '4.0 ★ & up'),
          ('3.0', '3.0 ★ & up'),
        ]),
        FilterGroup(key: 'tag', title: 'Tags', options: [
          for (final t in allTags) (t.toLowerCase(), t),
        ]),
      ];

  /// Filter panel groups for Sourcing Requests.
  List<FilterGroup> _requestFilterGroups() => [
        const FilterGroup(key: 'category', title: 'Category', options: [
          ('Grains', 'Grains'),
          ('Spices', 'Spices'),
          ('Vegetables', 'Vegetables'),
          ('Fruits', 'Fruits'),
          ('Other', 'Other'),
        ]),
        FilterGroup(key: 'division', title: 'Location (Division)', options: [
          for (final d in kSarawakDivisions) (d, d.replaceAll(' Division', '')),
        ]),
        const FilterGroup(key: 'urgency', title: 'Urgency', options: [
          ('emergency', 'Urgent only'),
        ]),
      ];

  /// Removable chips for what is applied in [values].
  List<(String, VoidCallback)> _activeChips(List<FilterGroup> groups, FilterValues values, ValueChanged<FilterValues> update) {
    String labelOf(FilterGroup g, String v) => g.options.firstWhere((o) => o.$1 == v, orElse: () => (v, v)).$2;
    String money(double v) => v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(2);
    return [
      for (final g in groups)
        for (final v in values.of(g.key)) (tr(labelOf(g, v)), () => update(values.without(g.key, v))),
      if (values.minPrice != null || values.maxPrice != null)
        (
          values.minPrice != null && values.maxPrice != null
              ? 'RM ${money(values.minPrice!)} - ${money(values.maxPrice!)}'
              : values.minPrice != null
                  ? 'RM ${money(values.minPrice!)}+'
                  : '≤ RM ${money(values.maxPrice!)}',
          () => update(values.withoutPrice()),
        ),
    ];
  }

  Widget _searchField({
    required TextEditingController controller,
    required String hint,
    required ValueChanged<String> onChanged,
    required VoidCallback onClear,
  }) {
    return TextField(
      controller: controller,
      onChanged: onChanged,
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        prefixIcon: const Icon(LucideIcons.search, size: 18, color: Color(0xFF64748B)),
        suffixIcon: controller.text.isNotEmpty
            ? IconButton(icon: const Icon(LucideIcons.x, size: 16), onPressed: onClear)
            : null,
        hintText: tr(hint),
        hintStyle: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
        filled: true,
        fillColor: const Color(0xFFF8FAFC),
        contentPadding: const EdgeInsets.symmetric(vertical: 8),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFF34D399))),
      ),
    );
  }

  Widget _buildMarketplaceBrowseCrops() {
    final List<String> allTags = [];
    for (var crop in _marketplaceListings) {
      if (crop['tags'] is List) {
        for (var t in crop['tags']) {
          final tStr = t.toString();
          if (!allTags.contains(tStr)) {
            allTags.add(tStr);
          }
        }
      }
    }

    final groups = _marketFilterGroups(allTags);
    final f = _marketFilter;
    final mq = _searchQuery.trim().toLowerCase();

    final filteredCrops = _marketplaceListings.where((crop) {
      final pTags = crop['tags'] is List ? (crop['tags'] as List).map((t) => t.toString().toLowerCase()).toList() : <String>[];
      String text(Object? v) => (v ?? '').toString().toLowerCase();

      if (mq.isNotEmpty &&
          !(text(crop['name']).contains(mq) ||
              text(crop['farmer']).contains(mq) ||
              text(crop['category']).contains(mq) ||
              text(crop['location']).contains(mq) ||
              pTags.any((t) => t.contains(mq)))) {
        return false;
      }
      if (f.of('category').isNotEmpty && !f.of('category').any((c) => c.toLowerCase() == text(crop['category']))) return false;
      if (f.of('division').isNotEmpty && !f.of('division').contains(matchSarawakDivision(crop['location']?.toString()))) return false;
      if (f.of('tag').isNotEmpty && !pTags.any(f.of('tag').contains)) return false;
      if (f.of('type').isNotEmpty) {
        final cropType = listingTypeOf(crop);
        final ok = f.of('type').any((t) => t == 'limited' ? crop['isLimitedTime'] == true : cropType == t);
        if (!ok) return false;
      }
      if (f.of('method').isNotEmpty) {
        final ok = f.of('method').any((m) => m == 'delivery' ? crop['offersDelivery'] == true : crop['offersSelfPickup'] != false);
        if (!ok) return false;
      }
      if (f.of('rating').isNotEmpty) {
        final min = double.tryParse(f.of('rating').first) ?? 0;
        if (((crop['rating'] as num?)?.toDouble() ?? 0) < min) return false;
      }
      if (!f.priceMatches((crop['price'] as num?)?.toDouble())) return false;
      return true;
    }).toList();

    double num0(Object? v) => (v as num?)?.toDouble() ?? 0;
    DateTime created(Map c) => DateTime.tryParse(c['createdAt']?.toString() ?? '') ?? DateTime(2000);
    switch (_marketSort) {
      case 'latest':
        filteredCrops.sort((a, b) => created(b).compareTo(created(a)));
      case 'rating':
        filteredCrops.sort((a, b) => num0(b['rating']).compareTo(num0(a['rating'])));
      case 'priceAsc':
        filteredCrops.sort((a, b) => num0(a['price']).compareTo(num0(b['price'])));
      case 'priceDesc':
        filteredCrops.sort((a, b) => num0(b['price']).compareTo(num0(a['price'])));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _hideOnScroll(Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
        Container(
          margin: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          padding: const EdgeInsets.all(16.0),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF0F172A), Color(0xFF047857)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                tr('Sarawak Agro Marketplace'),
                style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
              ),
              SizedBox(height: 4),
              Text(
                tr('Browse & source crops across Sarawak divisions, check market rates, and connect with fellow growers.'),
                style: TextStyle(color: Colors.white70, fontSize: 11),
              ),
            ],
          ),
        ),

        Container(
          color: Colors.white,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: _searchField(
                      controller: _marketSearchController,
                      hint: 'Search crop names, farmer, tags...',
                      onChanged: (val) => setState(() => _searchQuery = val),
                      onClear: () => setState(() {
                        _marketSearchController.clear();
                        _searchQuery = '';
                      }),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilterButton(
                    count: f.count,
                    onTap: () async {
                      final result = await showFilterPanel(
                        context,
                        groups: groups,
                        values: f,
                        priceTitle: 'Price Range (RM)',
                        priceShortcuts: const [(0, 0, 'Free'), (null, 5, 'Under RM 5'), (5, 20, 'RM 5 - 20'), (20, null, 'RM 20 & up')],
                      );
                      if (result != null) setState(() => _marketFilter = result);
                    },
                  ),
                ],
              ),
              const SizedBox(height: 4),
              SortBar(
                value: _marketSort,
                onChanged: (v) => setState(() => _marketSort = v),
                options: const [('relevance', 'Relevance'), ('latest', 'Latest'), ('rating', 'Top Rated')],
              ),
              ActiveFilterChips(
                chips: _activeChips(groups, f, (next) => setState(() => _marketFilter = next)),
                onClearAll: () => setState(() => _marketFilter = const FilterValues()),
                summary: f.isEmpty && mq.isEmpty ? null : trf('{0} results', [filteredCrops.length]),
              ),
              const SizedBox(height: 6),
            ],
          ),
        ),
        ],
        )),

        Expanded(
          child: _isLoadingMarketplace
              ? const Center(child: CircularProgressIndicator(color: Color(0xFF059669)))
              : _marketplaceError != null
                  ? _refreshableMessage(_refreshMarketplace, Center(
                      child: Padding(
                        padding: const EdgeInsets.all(32.0),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(LucideIcons.wifiOff, size: 36, color: Color(0xFF94A3B8)),
                            const SizedBox(height: 16),
                            Text(
                              tr('Could not load the marketplace'),
                              style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF475569)),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              tr(_marketplaceError!),
                              style: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 16),
                            OutlinedButton(
                              onPressed: _loadMarketplaceListings,
                              child: Text(tr('Retry')),
                            ),
                          ],
                        ),
                      ),
                    ))
                  : filteredCrops.isEmpty
              ? _refreshableMessage(_refreshMarketplace, Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32.0),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(color: const Color(0xFFF1F5F9), shape: BoxShape.circle),
                          child: const Icon(LucideIcons.sliders, size: 36, color: Color(0xFF94A3B8)),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          tr('No crops match filters'),
                          style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF475569)),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          tr('Try adjusting search or removing location limits.'),
                          style: TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                ))
              : Builder(builder: (context) {
                  // Guests see the first few matches; the rest need a login.
                  final shown = _isGuest && filteredCrops.length > _guestViewLimit
                      ? filteredCrops.take(_guestViewLimit).toList()
                      : filteredCrops;
                  final hidden = filteredCrops.length - shown.length;
                  return _responsiveGridList(
                    itemCount: shown.length,
                    onRefresh: _refreshMarketplace,
                    itemBuilder: (context, index) => _buildMarketplaceCropCard(shown[index]),
                    footer: hidden > 0 ? _buildGuestMoreCard(hidden) : null,
                  );
                }),
        ),
      ],
    );
  }

  // Whether a listing offers buyer self-pickup / seller delivery. Listings
  // saved before these options existed count as self-pickup only.
  bool _offersSelfPickup(Map<String, dynamic> crop) => crop['offersSelfPickup'] != false;
  bool _offersDelivery(Map<String, dynamic> crop) => crop['offersDelivery'] == true;

  // One of the two "Delivery / Self-pickup" options in the checkout sheet.
  Widget _buildCheckoutMethodOption({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool selected,
    required bool enabled,
    required VoidCallback onTap,
  }) {
    final bool dimmed = !enabled && !selected;
    return InkWell(
      onTap: enabled ? onTap : null,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFFECFDF5) : Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? const Color(0xFF059669) : const Color(0xFFE2E8F0),
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(
              icon,
              size: 18,
              color: dimmed ? const Color(0xFFCBD5E1) : (selected ? const Color(0xFF059669) : const Color(0xFF64748B)),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tr(title),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: dimmed ? const Color(0xFF94A3B8) : const Color(0xFF0F172A),
                    ),
                  ),
                  Text(tr(subtitle), style: const TextStyle(fontSize: 9, color: Colors.grey)),
                ],
              ),
            ),
            if (selected) const Icon(Icons.check_circle, size: 16, color: Color(0xFF059669)),
          ],
        ),
      ),
    );
  }

  // Small badges showing how the buyer can receive the produce.
  Widget _buildFulfillmentChips(Map<String, dynamic> crop) {
    Widget chip(IconData icon, String label) => Container(
          margin: const EdgeInsets.only(right: 6),
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
          decoration: BoxDecoration(
            color: const Color(0xFFEFF6FF),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: const Color(0xFFBFDBFE)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 11, color: const Color(0xFF1D4ED8)),
              const SizedBox(width: 4),
              Text(tr(label), style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: Color(0xFF1E40AF))),
            ],
          ),
        );

    return Wrap(
      runSpacing: 4,
      children: [
        if (_offersSelfPickup(crop)) chip(LucideIcons.store, 'Self-pickup'),
        if (_offersDelivery(crop)) chip(LucideIcons.truck, 'Seller delivers'),
      ],
    );
  }

  // Where buyers collect self-pickup orders: the typed pickup address, falling
  // back to the listing's general location for older listings.
  String _pickupAddressOf(Map<String, dynamic> crop) {
    final address = (crop['pickupAddress'] ?? '').toString().trim();
    if (address.isNotEmpty) return address;
    final location = (crop['location'] ?? '').toString().trim();
    return location.isNotEmpty ? location : "the seller's farm";
  }

  // Pickup point input in the add / edit listing forms, shown when self-pickup
  // is ticked. The farmer types the address or selects the spot on the map
  // (which also fills in the address).
  /// "Deliver to" box at checkout: the chosen saved address, tap to change.
  Widget _buildDeliverToCard({
    required Map<String, dynamic>? address,
    required bool hasSavedAddresses,
    required bool enabled,
    required VoidCallback onTap,
  }) {
    final phone = (address?['phone'] ?? '').toString();
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: enabled ? onTap : null,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFFFFF7ED),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFFDBA74)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.only(top: 2),
              child: Icon(LucideIcons.mapPin, size: 18, color: Color(0xFFEA580C)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: address == null
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(tr('Deliver to'), style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF9A3412))),
                        const SizedBox(height: 2),
                        Text(
                          tr(hasSavedAddresses
                              ? 'Choose one of your saved addresses, or type one below'
                              : 'Save an address for next time, or type one below'),
                          style: const TextStyle(fontSize: 12, color: Color(0xFF334155)),
                        ),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(tr('Deliver to'), style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF9A3412))),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(3),
                                border: Border.all(color: const Color(0xFFEA580C)),
                              ),
                              child: Text(tr((address['label'] ?? 'Home').toString()),
                                  style: const TextStyle(fontSize: 9, color: Color(0xFFEA580C), fontWeight: FontWeight.bold)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          trf('{0}{1}', [address['recipientName'], phone.isEmpty ? '' : '  |  $phone']),
                          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                        ),
                        Text(
                          tr([address['address'], address['division']]
                              .where((v) => (v ?? '').toString().isNotEmpty)
                              .join(', ')),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11.5, color: Color(0xFF475569)),
                        ),
                      ],
                    ),
            ),
            const SizedBox(width: 6),
            Text(
              tr(address == null ? (hasSavedAddresses ? 'Choose' : 'Add') : 'Change'),
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFFEA580C)),
            ),
            const Icon(LucideIcons.chevronRight, size: 16, color: Color(0xFFEA580C)),
          ],
        ),
      ),
    );
  }

  Widget _buildPickupLocationField({
    required TextEditingController controller,
    required double? lat,
    required double? lng,
    required void Function(double? lat, double? lng) onChanged,
    String title = 'Pickup location *',
    String helper = 'Buyers who choose self-pickup will see this address.',
    String fieldLabel = 'Pickup address',
    String hint = 'e.g. Lot 12, Jalan Batu Kawa, Kuching',
    String pickerTitle = 'Pickup location',
  }) {
    final hasPin = lat != null && lng != null;
    final missing = controller.text.trim().isEmpty && !hasPin;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: missing ? Colors.red : const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            tr(title),
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Color(0xFF334155)),
          ),
          const SizedBox(height: 2),
          Text(
            tr(helper),
            style: const TextStyle(fontSize: 10, color: Colors.grey),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: controller,
            minLines: 1,
            maxLines: 3,
            onChanged: (_) => onChanged(lat, lng),
            decoration: InputDecoration(
              labelText: fieldLabel,
              hintText: hint,
              prefixIcon: const Icon(LucideIcons.mapPin, size: 16),
              border: const OutlineInputBorder(),
              isDense: true,
              errorText: missing ? 'Type the address or select it on the map' : null,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF059669),
                    side: const BorderSide(color: Color(0xFF6EE7B7)),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  onPressed: () async {
                    final picked = await Navigator.push<PickedLocation>(
                      context,
                      MaterialPageRoute(
                        builder: (_) => LocationPickerScreen(
                          title: pickerTitle,
                          confirmLabel: 'Use pinned location',
                          currentLocationLabel: 'Use my current location',
                        ),
                      ),
                    );
                    if (picked == null) return;
                    if (picked.label.isNotEmpty) {
                      controller.text = picked.label;
                    } else if (controller.text.trim().isEmpty) {
                      controller.text = '${picked.lat.toStringAsFixed(5)}, ${picked.lng.toStringAsFixed(5)}';
                    }
                    onChanged(picked.lat, picked.lng);
                  },
                  icon: const Icon(LucideIcons.map, size: 14),
                  label: Text(tr(hasPin ? 'Change on Map' : 'Select on Map'), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                ),
              ),
              if (hasPin) ...[
                const SizedBox(width: 8),
                TextButton(
                  onPressed: () => onChanged(null, null),
                  child: Text(tr('Remove pin'), style: TextStyle(fontSize: 11, color: Colors.red)),
                ),
              ],
            ],
          ),
          if (hasPin) ...[
            const SizedBox(height: 8),
            LocationPreview(lat: lat, lng: lng, width: double.infinity, height: 120),
          ],
        ],
      ),
    );
  }

  // Pickup point shown to buyers (checkout and order card): the address, plus
  // a map preview and directions when the farmer pinned it on the map.
  Widget _buildPickupPointCard({
    required String address,
    double? lat,
    double? lng,
    String? note,
    String title = 'PICKUP LOCATION',
  }) {
    final hasPin = lat != null && lng != null;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFFEFF6FF),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFBFDBFE)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(LucideIcons.mapPin, size: 14, color: Color(0xFF1D4ED8)),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(tr(title), style: const TextStyle(fontSize: 8, fontWeight: FontWeight.bold, color: Color(0xFF1D4ED8))),
                    const SizedBox(height: 2),
                    Text(tr(address), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF1E3A8A), height: 1.35)),
                    if (note != null) ...[
                      const SizedBox(height: 4),
                      Text(tr(note), style: const TextStyle(fontSize: 10, color: Color(0xFF1E40AF), height: 1.35)),
                    ],
                  ],
                ),
              ),
            ],
          ),
          if (hasPin) ...[
            const SizedBox(height: 8),
            GestureDetector(
              onTap: () => openInGoogleMaps(lat, lng),
              child: LocationPreview(lat: lat, lng: lng, width: double.infinity, height: 110),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                style: TextButton.styleFrom(padding: EdgeInsets.zero, visualDensity: VisualDensity.compact),
                onPressed: () => openInGoogleMaps(lat, lng),
                icon: const Icon(LucideIcons.navigation, size: 13, color: Color(0xFF1D4ED8)),
                label: Text(tr('Get directions (Google Maps)'),
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF1D4ED8))),
              ),
            ),
          ],
        ],
      ),
    );
  }

  // Checkbox pair used by the add / edit listing forms.
  Widget _buildFulfillmentSelector({
    required bool selfPickup,
    required bool delivery,
    required void Function(bool selfPickup, bool delivery) onChanged,
  }) {
    final noneSelected = !selfPickup && !delivery;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: noneSelected ? Colors.red : const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(12, 4, 12, 0),
            child: Text(
              tr('How can buyers receive this produce?'),
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Color(0xFF334155)),
            ),
          ),
          CheckboxListTile(
            dense: true,
            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
            controlAffinity: ListTileControlAffinity.leading,
            activeColor: const Color(0xFF059669),
            value: selfPickup,
            onChanged: (v) => onChanged(v ?? false, delivery),
            title: Text(tr('Self-pickup'), style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
            subtitle: Text(tr('Buyer collects from your farm'), style: TextStyle(fontSize: 10)),
            secondary: const Icon(LucideIcons.store, size: 18, color: Color(0xFF64748B)),
          ),
          CheckboxListTile(
            dense: true,
            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
            controlAffinity: ListTileControlAffinity.leading,
            activeColor: const Color(0xFF059669),
            value: delivery,
            onChanged: (v) => onChanged(selfPickup, v ?? false),
            title: Text(tr('Delivery by seller'), style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
            subtitle: Text(tr('You deliver to the buyer'), style: TextStyle(fontSize: 10)),
            secondary: const Icon(LucideIcons.truck, size: 18, color: Color(0xFF64748B)),
          ),
          if (noneSelected)
            Padding(
              padding: EdgeInsets.fromLTRB(12, 0, 12, 6),
              child: Text(
                tr('Select at least one option.'),
                style: TextStyle(fontSize: 10, color: Colors.red, fontWeight: FontWeight.w600),
              ),
            ),
        ],
      ),
    );
  }

  // Opens the in-app chat with another user.
  /// [support]: the SwkHarvest Support chat, open to unverified users too
  /// (so they can get help verifying).
  Future<void> _openChatWith({
    required String contactEmail,
    required String contactName,
    String? initialMessage,
    String? requestId,
    bool support = false,
  }) async {
    final me = widget.userEmail ?? '';
    if (me.isEmpty) {
      showCenterNotice(context, 
        SnackBar(content: Text(tr('Please log in to send messages.')), backgroundColor: Colors.red),
      );
      return;
    }
    if (!support && (await _requireVerified(chat: true) || !mounted)) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => ChatConversationScreen(
          currentUserEmail: me,
          currentUserName: _myName ?? me,
          contactEmail: contactEmail,
          contactName: contactName,
          initialMessage: initialMessage,
          requestId: requestId,
        ),
      ),
    );
  }

  // Chat button on a marketplace listing: message the farmer who posted it.
  void _openListingChat(Map<String, dynamic> crop) {
    final farmerEmail = crop['farmerEmail']?.toString() ?? '';
    if (farmerEmail.isEmpty) {
      showCenterNotice(context, 
        SnackBar(content: Text(tr('This seller cannot be contacted.'))),
      );
      return;
    }
    _openChatWith(
      contactEmail: farmerEmail,
      contactName: crop['farmer']?.toString() ?? '',
      initialMessage: "Hi ${crop['farmer'] ?? ''}, I saw your marketplace listing for ${crop['name']}. Is it still available?",
    );
  }

  /// How many crops a guest (not logged in) can see in Browse Crops.
  static const _guestViewLimit = 5;

  /// End of a guest's Browse Crops list: how many more crops there are, with
  /// a button to log in or register to see them all.
  /// Cards per row (see widgets/responsive_grid.dart).
  static int _gridColumns(double width) => gridColumns(width);

  /// A scrolling card list laid out as a responsive grid. Cards are built
  /// lazily one row at a time and keep their own bottom margin as the row gap.
  /// [footer] (e.g. the guest "View More" card) spans the full width at the end.
  Widget _responsiveGridList({
    required int itemCount,
    required IndexedWidgetBuilder itemBuilder,
    Widget? footer,
    bool equalHeight = true,
    Future<void> Function()? onRefresh,
  }) {
    const gap = 12.0;
    return LayoutBuilder(builder: (context, constraints) {
      const padding = EdgeInsets.symmetric(horizontal: 16, vertical: 8);
      final cols = _gridColumns(constraints.maxWidth - padding.horizontal);
      final rows = (itemCount / cols).ceil();
      final list = ListView.builder(
        controller: _marketScroll, // used by Browse Crops and Requests
        // Scrollable even when short, so it can always be pulled to refresh.
        physics: onRefresh != null ? const AlwaysScrollableScrollPhysics() : null,
        padding: padding,
        itemCount: rows + (footer != null ? 1 : 0),
        itemBuilder: (context, row) {
          if (row == rows) return footer!;
          if (cols == 1) return itemBuilder(context, row);
          // Cards in a row share the tallest card's height (balanced rows).
          final cells = Row(
            crossAxisAlignment: equalHeight ? CrossAxisAlignment.stretch : CrossAxisAlignment.start,
            children: [
              for (var c = 0; c < cols; c++) ...[
                if (c > 0) const SizedBox(width: gap),
                Expanded(
                  child: row * cols + c < itemCount ? itemBuilder(context, row * cols + c) : const SizedBox.shrink(),
                ),
              ],
            ],
          );
          return equalHeight ? IntrinsicHeight(child: cells) : cells;
        },
      );
      if (onRefresh == null) return list;
      return RefreshIndicator(color: const Color(0xFF059669), onRefresh: onRefresh, child: list);
    });
  }

  /// Card grid for the Orders tab and History. Cards in a row share the
  /// tallest card's height, so short and long order cards line up evenly.
  Widget _cardGrid(List<Widget> cards) => ResponsiveCardGrid(equalHeight: true, children: cards);

  Widget _buildGuestMoreCard(int hidden) {
    return Container(
      margin: const EdgeInsets.only(top: 4, bottom: 16),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFFECFDF5),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFA7F3D0)),
      ),
      child: Column(
        children: [
          const Icon(LucideIcons.lock, size: 28, color: Color(0xFF059669)),
          const SizedBox(height: 10),
          Text(
            trf('{0} more crops available', [hidden]),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF065F46)),
          ),
          const SizedBox(height: 6),
          Text(
            tr('Log in or register for free to see every crop on the Marketplace.'),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12, color: Color(0xFF047857)),
          ),
          const SizedBox(height: 14),
          ElevatedButton(
            onPressed: () => _requireLogin('Log in or register to see all crops.'),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF059669),
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: Text(tr('View More Crops'), style: const TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  // True when the listing was posted by the logged-in farmer.
  bool _isOwnListing(Map<String, dynamic> crop) {
    final me = (widget.userEmail ?? '').toLowerCase().trim();
    final owner = (crop['farmerEmail'] ?? '').toString().toLowerCase().trim();
    return me.isNotEmpty && owner == me;
  }

  Widget _buildMarketplaceCropCard(Map<String, dynamic> crop) {
    final isOwn = _isOwnListing(crop);
    // Seller-typed texts the buyer can translate (widgets/listing_translation.dart).
    final tags = crop['tags'] is List ? (crop['tags'] as List).take(2).map((t) => t.toString()).toList() : <String>[];
    final texts = [(crop['name'] ?? '').toString(), ...tags];
    final listingId = crop['id']?.toString();
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      // Two parts: details on top, buttons at the bottom. In a balanced grid
      // row the spare height goes between them, so buttons line up.
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Builder(builder: (context) {
                  final thumb = _listingImageProvider(crop['imageUrl'] as String?);
                  if (thumb == null) {
                    return Container(
                      width: 55,
                      height: 55,
                      decoration: BoxDecoration(
                        color: const Color(0xFFECFDF5),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Center(
                        child: Icon(LucideIcons.leaf, color: Color(0xFF059669), size: 24),
                      ),
                    );
                  }
                  // Tap the photo to see it full screen and zoom in.
                  final heroTag = crop['id'] == null ? null : 'crop-photo-${crop['id']}';
                  Widget image = ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image(image: thumb, width: 55, height: 55, fit: BoxFit.cover),
                  );
                  if (heroTag != null) image = Hero(tag: heroTag, child: image);
                  return Semantics(
                    button: true,
                    label: tr('View photo'),
                    child: GestureDetector(
                      onTap: () => showPhotoViewer(context, thumb, title: tr((crop['name'] ?? '').toString()), heroTag: heroTag),
                      child: Stack(
                        children: [
                          image,
                          Positioned(
                            right: 3,
                            bottom: 3,
                            child: Container(
                              padding: const EdgeInsets.all(2),
                              decoration: BoxDecoration(color: Colors.black45, borderRadius: BorderRadius.circular(4)),
                              child: const Icon(Icons.zoom_in, size: 12, color: Colors.white),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: TranslatedText(
                              texts,
                              0,
                              id: listingId,
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5, color: Color(0xFF0F172A)),
                            ),
                          ),
                          if (isOwn)
                            Container(
                              margin: const EdgeInsets.only(left: 4),
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: const Color(0xFFDBEAFE),
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(color: const Color(0xFF93C5FD)),
                              ),
                              child: Text(
                                tr('YOUR POST'),
                                style: TextStyle(color: Color(0xFF1D4ED8), fontSize: 9, fontWeight: FontWeight.bold),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      // Seller, rating and location wrap onto a second line
                      // on narrow cards instead of overflowing.
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(LucideIcons.user, size: 12, color: Colors.grey),
                              const SizedBox(width: 4),
                              Flexible(
                                child: Text(
                                  tr(isOwn ? trf('{0} (You)', [crop['farmer'] ?? tr('Farmer')]) : (crop['farmer'] ?? 'Farmer')),
                                  style: const TextStyle(color: Colors.grey, fontSize: 11),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (crop['sellerVerified'] == true) _verifiedTick(),
                            ],
                          ),
                          InkWell(
                            onTap: () {
                              if (_requireLogin("Log in to see this seller's reviews and profile.")) return;
                              openFeedbackDirectory(
                                context,
                                viewerEmail: widget.userEmail ?? '',
                                userEmail: (crop['farmerEmail'] ?? '').toString(),
                                userName: (crop['farmer'] ?? 'Farmer').toString(),
                              );
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                              decoration: BoxDecoration(
                                color: crop['rating'] is num ? const Color(0xFFFEF3C7) : const Color(0xFFF1F5F9),
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(
                                  color: crop['rating'] is num ? const Color(0xFFFDE68A) : const Color(0xFFE2E8F0),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    crop['rating'] is num ? Icons.star : Icons.star_border,
                                    color: crop['rating'] is num ? Colors.amber : const Color(0xFF94A3B8),
                                    size: 10,
                                  ),
                                  const SizedBox(width: 2),
                                  Text(
                                    tr(crop['rating'] is num ? '${crop['rating']} ↗' : 'No ratings yet'),
                                    style: TextStyle(
                                      color: crop['rating'] is num ? const Color(0xFF92400E) : const Color(0xFF64748B),
                                      fontSize: 9,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(LucideIcons.mapPin, size: 12, color: Colors.grey),
                              const SizedBox(width: 4),
                              Text(tr((crop['location'] ?? '').toString().replaceAll(' Division', '').trim().isEmpty ? 'Sarawak' : (crop['location'] ?? '').toString().replaceAll(' Division', '').trim()), style: const TextStyle(color: Colors.grey, fontSize: 11)),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      // Category and tags wrap onto more lines when the card is narrow.
                      Wrap(
                        spacing: 4,
                        runSpacing: 4,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF1F5F9),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              tr(crop['category'] ?? 'Produce'),
                              style: const TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Color(0xFF475569)),
                            ),
                          ),
                          for (var t = 0; t < tags.length; t++)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFD1FAE5),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: TranslatedText(texts, 1 + t, id: listingId, style: const TextStyle(color: Color(0xFF065F46), fontSize: 9, fontWeight: FontWeight.bold)),
                              ),
                        ],
                      ),
                      if (!isOwn) TranslateLink(texts, id: listingId),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 12,
                        runSpacing: 2,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          _buildPriceTag(crop),
                          Text(trf('• {0}kg in reserve', [crop['stock']]), style: const TextStyle(color: Colors.grey, fontSize: 11)),
                        ],
                      ),
                      const SizedBox(height: 6),
                      _buildFulfillmentChips(crop),
                      if (crop['isLimitedTime'] == true) ...[
                        const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFFBEB),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: const Color(0xFFFCD34D)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(LucideIcons.clock, size: 12, color: Color(0xFFD97706)),
                              const SizedBox(width: 4),
                              Text(
                                tr(_listingEndsLabel(crop)),
                                style: const TextStyle(color: Color(0xFFB45309), fontSize: 10, fontWeight: FontWeight.bold),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
          const Divider(height: 1, color: Color(0xFFE2E8F0)),
          // Own posts are view-only: no ordering from or messaging yourself.
          if (isOwn)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
              child: Row(
                children: [
                  const Icon(LucideIcons.eye, size: 14, color: Color(0xFF64748B)),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      tr('This is your listing — view only'),
                      style: TextStyle(fontSize: 11, color: Color(0xFF64748B), fontWeight: FontWeight.w600),
                    ),
                  ),
                  TextButton(
                    onPressed: () => setState(() => _farmerSubsectionIndex = 0),
                    child: Text(
                      tr('Manage in My Listings'),
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF059669)),
                    ),
                  ),
                ],
              ),
            )
          else
          Padding(
            padding: const EdgeInsets.all(12.0),
            child: Row(
              children: [
                Expanded(
                  flex: 3,
                  child: ElevatedButton(
                    onPressed: () async {
                      if (_requireLogin('Log in or register to order this crop.')) return;
                      if (await _requireVerified() || !mounted) return;
                      _showOrderPlacementSheet(context, crop);
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF059669),
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    child: Text(tr('Source / Order Crop'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 1,
                  child: OutlinedButton(
                    onPressed: () {
                      if (_requireLogin('Log in to message this seller.')) return;
                      _openListingChat(crop);
                    },
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF059669),
                      side: const BorderSide(color: Color(0xFFCBD5E1)),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    child: const Icon(LucideIcons.messageSquare, size: 16),
                  ),
                ),
              ],
            ),
          )
            ],
          ),
        ],
      ),
    );
  }

  // Vehicle sizes, services and the escrow fee from the server, loaded once.
  Future<Map<String, dynamic>>? _deliveryOptionsFuture;
  Future<Map<String, dynamic>> _deliveryOptions() {
    final future = _deliveryOptionsFuture ??= ApiService.getDeliveryOptions();
    // Let a failed load be retried next time.
    future.catchError((_) {
      _deliveryOptionsFuture = null;
      return <String, dynamic>{};
    });
    return future;
  }

  List<Map<String, dynamic>> _optionList(Map<String, dynamic>? options, String key) =>
      ((options?[key] as List?) ?? []).map((v) => (v as Map).cast<String, dynamic>()).toList();

  // Listing form: the vehicle the seller delivers with (sets the base fare).
  Widget _buildDeliveryVehiclePicker({required String? selected, required void Function(String id) onChanged}) {
    return FutureBuilder<Map<String, dynamic>>(
      future: _deliveryOptions(),
      builder: (context, snap) {
        final vehicles = _optionList(snap.data, 'vehicles');
        return Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: selected == null ? Colors.red : const Color(0xFFE2E8F0)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(tr('Your delivery vehicle *'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Color(0xFF334155))),
              Text(
                tr('You deliver the order yourself. The base fare covers the first 5 km, then RM 1/km. ' 'You receive the delivery fee (minus a small SwkHarvest escrow fee on online payments).'),
                style: TextStyle(fontSize: 10, color: Colors.grey),
              ),
              const SizedBox(height: 8),
              if (snap.hasError)
                Text(tr(snap.error.toString()), style: const TextStyle(fontSize: 10, color: Colors.red))
              else if (vehicles.isEmpty)
                const Center(child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)))
              else
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final v in vehicles)
                      ChoiceChip(
                        label: Text(trf('{0} · RM {1}', [v['label'], (v['baseFare'] as num).toStringAsFixed(0)]), style: const TextStyle(fontSize: 11)),
                        selected: selected == v['id'],
                        selectedColor: const Color(0xFFA7F3D0),
                        onSelected: (_) => onChanged(v['id'] as String),
                      ),
                  ],
                ),
            ],
          ),
        );
      },
    );
  }

  // Checkout: the seller's vehicle and additional services for delivery orders.
  Widget _buildDeliveryExtras({
    required List<Map<String, dynamic>> vehicles,
    required List<Map<String, dynamic>> extraServices,
    required String? optionsError,
    required String? vehicle,
    required Set<String> services,
    required bool enabled,
    required void Function(String id, bool on) onService,
  }) {
    const label = TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF64748B), letterSpacing: 0.5);
    if (optionsError != null) {
      return Text(tr(optionsError), style: const TextStyle(fontSize: 11, color: Colors.red));
    }
    if (vehicles.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 8),
        child: Center(child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(tr('SELLER DELIVERS WITH'), style: label),
        const SizedBox(height: 4),
        Builder(builder: (_) {
          final v = vehicles.cast<Map<String, dynamic>?>().firstWhere((x) => x!['id'] == vehicle, orElse: () => null);
          return Row(
            children: [
              Icon(LucideIcons.truck, size: 14, color: v == null ? Colors.red : const Color(0xFF059669)),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  tr(v == null
                      ? 'The seller has not set a delivery vehicle yet, so delivery cannot be priced.'
                      : trf('{0} · base fare RM {1} for the first 5 km, then RM 1/km', [v['label'], (v['baseFare'] as num).toStringAsFixed(2)])),
                  style: TextStyle(fontSize: 11, color: v == null ? Colors.red : const Color(0xFF334155)),
                ),
              ),
            ],
          );
        }),
        if (extraServices.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(tr('ADDITIONAL SERVICES'), style: label),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final sv in extraServices)
                FilterChip(
                  label: Text(trf('{0} · +RM {1}', [sv['label'], (sv['price'] as num).toStringAsFixed(0)]), style: const TextStyle(fontSize: 11)),
                  selected: services.contains(sv['id']),
                  selectedColor: const Color(0xFFA7F3D0),
                  onSelected: enabled ? (on) => onService(sv['id'] as String, on) : null,
                ),
            ],
          ),
        ],
      ],
    );
  }

  // Lines that make up a delivery's Logistics & Escrow Fee (from the server's
  // quote or an order's saved deliveryFare).
  Widget _buildFareBreakdown(Map<String, dynamic> fare, {double fontSize = 10}) {
    String rm(Object? n) => 'RM ${((n as num?) ?? 0).toDouble().toStringAsFixed(2)}';
    final km = (fare['distanceKm'] as num?)?.toDouble() ?? 0;
    final extraKm = (fare['extraKm'] as num?)?.toInt() ?? 0;
    final estimated = fare['distanceSource'] == 'estimate';
    final rows = <List<String>>[
      [trf('{0} base fare (first 5 km)', [fare['vehicleLabel'] ?? tr('Vehicle')]), rm(fare['baseFare'])],
      [
        trf('Distance {0} km{1}' '{2}', [km.toStringAsFixed(1), estimated ? tr(' (est.)') : '', extraKm > 0 ? trf(' · {0} km × RM 1', [extraKm]) : tr(' · within 5 km')]),
        rm(fare['mileageFee']),
      ],
      for (final sv in (fare['services'] as List? ?? []))
        [(sv as Map)['label']?.toString() ?? 'Service', rm(sv['price'])],
    ];
    final style = TextStyle(fontSize: fontSize, color: const Color(0xFF047857));
    return Padding(
      padding: const EdgeInsets.only(left: 8, top: 2),
      child: Column(
        children: [
          for (final r in rows)
            Row(
              children: [
                Expanded(child: Text(trf('• {0}', [r[0]]), style: style)),
                Text(tr(r[1]), style: style),
              ],
            ),
        ],
      ),
    );
  }

  void _showOrderPlacementSheet(BuildContext context, Map<String, dynamic> crop) {
    // Stock left on the listing; the order can't be more than this.
    final num stockLeft = (crop['stock'] as num?) ?? 0;
    String fmtKg(num v) => v == v.roundToDouble() ? v.toInt().toString() : v.toString();
    final qtyController = TextEditingController(text: fmtKg(stockLeft < 50 ? stockLeft : 50));
    final addressController = TextEditingController();
    double? deliveryLat;
    double? deliveryLng;
    bool isPlacing = false;
    final bool canDeliver = _offersDelivery(crop);
    final bool canPickup = _offersSelfPickup(crop);
    // Default to delivery when the seller offers it, otherwise self-pickup.
    String method = canDeliver ? 'delivery' : 'collection';
    // 'online' = pay now with Stripe; 'cash' = pay the seller in cash on
    // delivery / pickup.
    String paymentOption = 'online';

    // Delivery pricing: the buyer picks a vehicle and extra services; the
    // server works out the Logistics & Escrow Fee from the road distance.
    List<Map<String, dynamic>> vehicles = [];
    List<Map<String, dynamic>> extraServices = [];
    String? optionsError;
    // The seller's own delivery vehicle, set on the listing.
    final String? vehicle = (crop['deliveryVehicle'] ?? '').toString().isEmpty ? null : crop['deliveryVehicle'].toString();
    final Set<String> services = {};
    Map<String, dynamic>? quote;
    String? quoteError;
    bool quoting = false;
    int quoteRequest = 0;
    StateSetter? sheetSetter;
    void setSheet(VoidCallback fn) {
      final set = sheetSetter;
      if (set != null) {
        try {
          set(fn);
          return;
        } catch (_) {} // sheet already closed
      }
      fn();
    }

    Future<void> refreshQuote() async {
      if (method != 'delivery' || vehicle == null || deliveryLat == null || deliveryLng == null) {
        setSheet(() {
          quote = null;
          quoteError = null;
          quoting = false;
        });
        return;
      }
      final request = ++quoteRequest;
      setSheet(() {
        quoting = true;
        quoteError = null;
      });
      try {
        final q = await ApiService.getDeliveryQuote(
          listingId: crop['id'].toString(),
          deliveryLat: deliveryLat!,
          deliveryLng: deliveryLng!,
          services: services.toList(),
        );
        if (request != quoteRequest) return; // a newer quote is on its way
        setSheet(() {
          quote = q;
          quoting = false;
        });
      } catch (e) {
        if (request != quoteRequest) return;
        setSheet(() {
          quote = null;
          quoteError = e.toString();
          quoting = false;
        });
      }
    }

    // The number the seller calls on arrival / when the order is ready.
    final contactPhoneController = TextEditingController(text: (_myAccount['phoneNumber'] ?? '').toString());

    // Saved address picked for delivery (null = typed / pinned by hand).
    Map<String, dynamic>? chosenAddress;
    void useAddress(Map<String, dynamic> a) {
      chosenAddress = a;
      final phone = (a['phone'] ?? '').toString();
      if (phone.isNotEmpty) contactPhoneController.text = phone;
      final division = (a['division'] ?? '').toString();
      addressController.text = [
        '${a['recipientName']}${phone.isEmpty ? '' : ' ($phone)'}',
        a['address'],
        if (division.isNotEmpty) division,
      ].join(', ');
      deliveryLat = (a['lat'] as num?)?.toDouble();
      deliveryLng = (a['lng'] as num?)?.toDouble();
    }

    Future<void> chooseSavedAddress(BuildContext ctx) async {
      final email = widget.userEmail ?? '';
      if (email.isEmpty) return;
      final picked = await Navigator.push<Map<String, dynamic>>(
        ctx,
        MaterialPageRoute(
          builder: (_) => AddressBookScreen(
            email: email,
            selectMode: true,
            selectedId: chosenAddress?['id']?.toString(),
            defaultRecipientName: _myName ?? '',
            defaultPhone: (_myAccount['phoneNumber'] ?? '').toString(),
          ),
        ),
      );
      _loadMyAccount(); // the address book may have changed
      if (picked == null) return;
      setSheet(() => useAddress(picked));
      refreshQuote();
    }

    // Start with the default saved address, like a "Deliver to" box.
    if (canDeliver) {
      final saved = _myAddresses;
      if (saved.isNotEmpty) {
        useAddress(saved.firstWhere((a) => a['isDefault'] == true, orElse: () => saved.first));
        Future.microtask(refreshQuote);
      }
    }

    if (canDeliver) {
      _deliveryOptions().then((o) {
        setSheet(() {
          vehicles = _optionList(o, 'vehicles');
          extraServices = _optionList(o, 'services');
        });
      }).catchError((e) {
        setSheet(() => optionsError = e.toString());
      });
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (bc) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            sheetSetter = setSheetState;
            double qty = double.tryParse(qtyController.text) ?? 0.0;
            double rawPrice = qty * (crop['price'] as num).toDouble();
            // Self-pickup pays no fee; delivery pays the server's quote.
            final bool isDelivery = method == 'delivery';
            final double serviceFee = isDelivery ? ((quote?['total'] as num?)?.toDouble() ?? 0) : 0;
            final bool feeReady = !isDelivery || (quote != null && !quoting);
            double totalPrice = rawPrice + serviceFee;
            // Free / donated produce collected by the buyer costs nothing:
            // no payment step at all.
            final bool nothingToPay = rawPrice <= 0 && method == 'collection';

            return Container(
              padding: EdgeInsets.only(
                top: 16,
                left: 16,
                right: 16,
                bottom: MediaQuery.of(bc).viewInsets.bottom + 24,
              ),
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.only(
                  topLeft: Radius.circular(24),
                  topRight: Radius.circular(24),
                ),
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 5,
                        decoration: BoxDecoration(
                          color: const Color(0xFFCBD5E1),
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          tr('SECURE SOURCING CHECKOUT'),
                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF0F172A), letterSpacing: 0.5),
                        ),
                        IconButton(
                          icon: const Icon(LucideIcons.x, size: 20),
                          onPressed: () => Navigator.pop(bc),
                        ),
                      ],
                    ),
                    const Divider(color: Color(0xFFE2E8F0)),
                    const SizedBox(height: 8),

                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 45,
                            height: 45,
                            decoration: BoxDecoration(
                              color: const Color(0xFFECFDF5),
                              borderRadius: BorderRadius.circular(8),
                              image: _listingImageProvider(crop['imageUrl'] as String?) != null
                                  ? DecorationImage(
                                      image: _listingImageProvider(crop['imageUrl'] as String?)!,
                                      fit: BoxFit.cover,
                                    )
                                  : null,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  tr(crop['name']),
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF0F172A)),
                                ),
                                Text(
                                  trf('Supplier: {0} • RM {1}/kg', [crop['farmer'], crop['price']]),
                                  style: const TextStyle(fontSize: 10, color: Colors.grey),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: TextField(
                            controller: qtyController,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            onChanged: (val) => setSheetState(() {}),
                            decoration: InputDecoration(
                              labelText: tr('Sourcing Quantity (kg)'),
                              border: const OutlineInputBorder(),
                              isDense: true,
                              errorText: stockLeft <= 0
                                  ? 'Out of stock'
                                  : qty > stockLeft
                                      ? trf('Only {0} kg left', [fmtKg(stockLeft)])
                                      : null,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        // Stock left; tap to order all of it.
                        InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: stockLeft <= 0
                              ? null
                              : () => setSheetState(() => qtyController.text = fmtKg(stockLeft)),
                          child: Container(
                            width: 92,
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                            decoration: BoxDecoration(
                              color: stockLeft <= 0
                                  ? const Color(0xFFFEF2F2)
                                  : stockLeft < 20
                                      ? const Color(0xFFFFFBEB)
                                      : const Color(0xFFECFDF5),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: stockLeft <= 0
                                    ? const Color(0xFFFECACA)
                                    : stockLeft < 20
                                        ? const Color(0xFFFDE68A)
                                        : const Color(0xFFA7F3D0),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(tr('STOCK LEFT'), style: TextStyle(fontSize: 8, fontWeight: FontWeight.bold, color: Color(0xFF64748B))),
                                const SizedBox(height: 1),
                                Text(
                                  trf('{0} kg', [fmtKg(stockLeft)]),
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                    color: stockLeft <= 0
                                        ? const Color(0xFFDC2626)
                                        : stockLeft < 20
                                            ? const Color(0xFFB45309)
                                            : const Color(0xFF059669),
                                  ),
                                ),
                                if (stockLeft > 0)
                                  Text(tr('Tap to order all'), style: TextStyle(fontSize: 8, color: Colors.grey)),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    Text(
                      tr('HOW DO YOU WANT TO RECEIVE IT?'),
                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF64748B), letterSpacing: 0.5),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: _buildCheckoutMethodOption(
                            icon: LucideIcons.truck,
                            title: tr('Delivery'),
                            subtitle: canDeliver ? 'Seller delivers to you' : 'Not offered by seller',
                            selected: method == 'delivery',
                            enabled: canDeliver && !isPlacing,
                            onTap: () {
                              setSheetState(() => method = 'delivery');
                              refreshQuote();
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _buildCheckoutMethodOption(
                            icon: LucideIcons.store,
                            title: tr('Self-pickup'),
                            subtitle: canPickup ? 'Collect from the farm' : 'Not offered by seller',
                            selected: method == 'collection',
                            enabled: canPickup && !isPlacing,
                            onTap: () {
                              setSheetState(() => method = 'collection');
                              refreshQuote();
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    if (method == 'delivery') ...[
                      _buildDeliverToCard(
                        address: chosenAddress,
                        hasSavedAddresses: _myAddresses.isNotEmpty,
                        enabled: !isPlacing,
                        onTap: () => chooseSavedAddress(context),
                      ),
                      const SizedBox(height: 8),
                    ],
                    if (method == 'delivery')
                      _buildPickupLocationField(
                        controller: addressController,
                        lat: deliveryLat,
                        lng: deliveryLng,
                        onChanged: (lat, lng) {
                          final pinMoved = lat != deliveryLat || lng != deliveryLng;
                          setSheetState(() {
                            deliveryLat = lat;
                            deliveryLng = lng;
                            // Typing or moving the pin by hand = a one-off address.
                            chosenAddress = null;
                          });
                          if (pinMoved) refreshQuote();
                        },
                        title: tr('Delivery address *'),
                        helper: 'Select it on the map: the delivery fee is based on the road distance from the farm.',
                        fieldLabel: 'Delivery Address / Storage Terminal',
                        hint: 'e.g. Kuching Port Cold Warehouse, Block 12',
                        pickerTitle: 'Delivery location',
                      )
                    else
                      _buildPickupPointCard(
                        address: _pickupAddressOf(crop),
                        lat: (crop['pickupLat'] as num?)?.toDouble(),
                        lng: (crop['pickupLng'] as num?)?.toDouble(),
                        note: 'The seller will mark the order "Ready for Pickup" when you can collect it.',
                      ),
                    if (method == 'delivery') ...[
                      const SizedBox(height: 12),
                      _buildDeliveryExtras(
                        vehicles: vehicles,
                        extraServices: extraServices,
                        optionsError: optionsError,
                        vehicle: vehicle,
                        services: services,
                        enabled: !isPlacing,
                        onService: (id, on) {
                          setSheetState(() => on ? services.add(id) : services.remove(id));
                          refreshQuote();
                        },
                      ),
                    ],
                    const SizedBox(height: 16),

                    // Contact number for both delivery and self-pickup.
                    TextField(
                      controller: contactPhoneController,
                      keyboardType: TextInputType.phone,
                      enabled: !isPlacing,
                      onChanged: (_) => setSheetState(() {}),
                      decoration: InputDecoration(
                        labelText: tr('Your contact number *'),
                        hintText: tr('e.g. +60123456789'),
                        helperText: method == 'delivery'
                            ? 'The seller calls this number when they arrive.'
                            : 'The seller calls this number when your order is ready to collect.',
                        prefixIcon: const Icon(LucideIcons.phone, size: 16),
                        border: const OutlineInputBorder(),
                        isDense: true,
                        errorText: contactPhoneController.text.trim().isEmpty ? 'Needed so the seller can call you' : null,
                      ),
                    ),
                    const SizedBox(height: 16),
                    if (nothingToPay)
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFECFDF5),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFF10B981)),
                        ),
                        child: Row(
                          children: [
                            Icon(LucideIcons.leaf, size: 16, color: Color(0xFF047857)),
                            SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                tr('Nothing to pay - this surplus produce is free. Just collect it at the pickup point.'),
                                style: TextStyle(fontSize: 11, color: Color(0xFF047857), fontWeight: FontWeight.w600),
                              ),
                            ),
                          ],
                        ),
                      )
                    else ...[
                    Text(
                      tr('HOW DO YOU WANT TO PAY?'),
                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF64748B), letterSpacing: 0.5),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: _buildCheckoutMethodOption(
                            icon: LucideIcons.creditCard,
                            title: tr('Pay Online'),
                            subtitle: tr('Card / FPX via Stripe, now'),
                            selected: paymentOption == 'online',
                            enabled: !isPlacing,
                            onTap: () => setSheetState(() => paymentOption = 'online'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _buildCheckoutMethodOption(
                            icon: LucideIcons.banknote,
                            title: tr('Cash'),
                            subtitle: method == 'delivery' ? 'Pay the seller on delivery' : 'Pay the seller at pickup',
                            selected: paymentOption == 'cash',
                            enabled: !isPlacing,
                            onTap: () => setSheetState(() => paymentOption = 'cash'),
                          ),
                        ),
                      ],
                    ),
                    if (paymentOption == 'cash') ...[
                      const SizedBox(height: 6),
                      Text(
                        trf('Prepare RM {0} in cash. When you get the produce, you confirm ' 'you received it and paid, then the seller confirms they collected the cash.', [totalPrice.toStringAsFixed(2)]),
                        style: const TextStyle(fontSize: 10, color: Color(0xFF64748B)),
                      ),
                    ],
                    ],
                    const SizedBox(height: 16),

                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFECFDF5),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Column(
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(tr('Subtotal:'), style: TextStyle(fontSize: 11, color: Color(0xFF065F46))),
                              Text(trf('RM {0}', [rawPrice.toStringAsFixed(2)]), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF065F46))),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(tr('Logistics & Escrow Fee:'), style: TextStyle(fontSize: 11, color: Color(0xFF065F46))),
                              Text(
                                tr(!isDelivery
                                    ? 'RM 0.00'
                                    : quoting
                                        ? 'Calculating...'
                                        : quote == null
                                            ? '—'
                                            : 'RM ${serviceFee.toStringAsFixed(2)}'),
                                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF065F46)),
                              ),
                            ],
                          ),
                          if (!isDelivery)
                            Align(
                              alignment: Alignment.centerLeft,
                              child: Text(tr('No fee for self-pickup'), style: TextStyle(fontSize: 9, color: Color(0xFF047857))),
                            )
                          else if (quoteError != null)
                            Align(
                              alignment: Alignment.centerLeft,
                              child: Text(tr(quoteError!), style: const TextStyle(fontSize: 10, color: Colors.red)),
                            )
                          else if (quote == null && !quoting)
                            Align(
                              alignment: Alignment.centerLeft,
                              child: Text(
                                tr(vehicle == null
                                    ? 'The seller has not set a delivery vehicle yet'
                                    : 'Select your delivery location on the map to see the fee'),
                                style: const TextStyle(fontSize: 9, color: Color(0xFF047857)),
                              ),
                            )
                          else if (quote != null && !quoting)
                            _buildFareBreakdown(quote!),
                          const Divider(color: Color(0xFFA7F3D0)),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(tr('Total Contract Amount:'), style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF065F46))),
                              Text(trf('RM {0}', [totalPrice.toStringAsFixed(2)]), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Color(0xFF047857))),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),

                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF059669),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        elevation: 0,
                      ),
                      onPressed: isPlacing || !feeReady
                          ? null
                          : () async {
                        if (qty <= 0) return;
                        if (qty > stockLeft) {
                          showCenterNotice(this.context, SnackBar(
                            content: Text(tr(stockLeft <= 0
                                ? trf('{0} is out of stock.', [crop['name']])
                                : trf('Only {0} kg of {1} is left. Please lower the quantity.', [fmtKg(stockLeft), crop['name']]))),
                            backgroundColor: Colors.red,
                          ));
                          return;
                        }
                        if (method == 'delivery' && addressController.text.trim().isEmpty && deliveryLat == null) {
                          showCenterNotice(this.context, 
                            SnackBar(
                              content: Text(tr('Please type a delivery address or select it on the map.')),
                              backgroundColor: Colors.red,
                            ),
                          );
                          return;
                        }
                        if (contactPhoneController.text.trim().isEmpty) {
                          showCenterNotice(this.context,
                            SnackBar(
                              content: Text(tr('Please enter your contact number so the seller can call you.')),
                              backgroundColor: Colors.red,
                            ),
                          );
                          return;
                        }
                        final email = widget.userEmail?.toLowerCase().trim() ?? '';
                        if (email.isEmpty) {
                          showCenterNotice(context, 
                            SnackBar(content: Text(tr('Please log in again to place an order.')), backgroundColor: Colors.red),
                          );
                          return;
                        }

                        // Save the order in the database so the listing owner
                        // sees it under "My Contract".
                        setSheetState(() => isPlacing = true);
                        Map<String, dynamic> saved;
                        try {
                          saved = await ApiService.createOrder(
                            buyerEmail: email,
                            buyerName: _myName,
                            listingId: crop['id'].toString(),
                            quantity: qty,
                            method: method,
                            deliveryAddress: method != 'delivery'
                                ? null
                                : addressController.text.trim().isNotEmpty
                                    ? addressController.text.trim()
                                    : '${deliveryLat!.toStringAsFixed(5)}, ${deliveryLng!.toStringAsFixed(5)}',
                            deliveryLat: method == 'delivery' ? deliveryLat : null,
                            deliveryLng: method == 'delivery' ? deliveryLng : null,
                            services: method == 'delivery' ? services.toList() : const [],
                            paymentOption: nothingToPay ? 'online' : paymentOption,
                            contactPhone: contactPhoneController.text.trim(),
                          );
                        } catch (e) {
                          if (bc.mounted) setSheetState(() => isPlacing = false);
                          if (!mounted) return;
                          showCenterNotice(this.context, 
                            SnackBar(content: Text(tr(e.toString())), backgroundColor: Colors.red),
                          );
                          return;
                        }
                        if (!mounted) return;

                        final card = _orderToCard(saved);
                        final newOrderId = card['id'];
                        setState(() {
                          _myOrders.insert(0, card);
                        });
                        if (bc.mounted) Navigator.pop(bc);
                        // Stock went down, so refresh the marketplace.
                        _loadMarketplaceListings();
                        if (nothingToPay || saved['paymentStatus'] == 'paid') {
                          showCenterNotice(this.context,
                            SnackBar(
                              content: Text(trf('Order #{0} placed. Nothing to pay - collect it at the pickup point.', [newOrderId])),
                              backgroundColor: const Color(0xFF059669),
                            ),
                          );
                          return;
                        }
                        if (paymentOption == 'cash') {
                          showCenterNotice(this.context,
                            SnackBar(
                              content: Text(trf('Order #{0} placed. Pay RM {1} in cash ' '{2}.', [newOrderId, totalPrice.toStringAsFixed(2), method == 'delivery' ? 'on delivery' : 'at pickup'])),
                              backgroundColor: const Color(0xFF059669),
                            ),
                          );
                          return;
                        }
                        showCenterNotice(this.context,
                          SnackBar(
                            content: Text(trf('Order #{0} placed. Opening Stripe to pay...', [newOrderId])),
                            backgroundColor: const Color(0xFF059669),
                          ),
                        );
                        // Take the buyer straight to the Stripe payment page.
                        _payForOrder(card);
                      },
                      child: Text(
                        tr(nothingToPay
                            ? 'Confirm Free Order'
                            : paymentOption == 'cash' ? 'Confirm Order (Pay Cash)' : 'Confirm Order & Pay with Stripe'),
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildFarmerCropsList() {
    // Pull down to reload the listings and the order / earnings numbers.
    return RefreshIndicator(
      color: const Color(0xFF059669),
      onRefresh: () => Future.wait([_loadMyListings(quiet: true), _loadOrders()]),
      child: ListView(
      controller: _marketScroll,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16.0),
      children: [
        Text(
          tr('GROWER METRICS'),
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.grey, letterSpacing: 1.1),
        ),
        const SizedBox(height: 12),
        Builder(builder: (context) {
          // Real numbers from this seller's contracts: orders still in
          // progress, and money from completed ones (after the platform fee
          // for online payments; the full price for cash orders).
          final active = _myContracts.where((o) => !_isOrderClosed(o)).length;
          final revenue = _myContracts.where(_isOrderCompleted).fold<double>(0, (sum, o) {
            final seller = o['sellerAmount'] as double? ?? 0;
            final price = (o['price'] as num? ?? 0).toDouble();
            return sum + (!_isCashOrder(o) && seller > 0 ? seller : price);
          });
          return Row(
            children: [
              Expanded(
                child: _buildStatItem('Orders', trf('{0} Active', [active]), const Color(0xFFECFDF5), const Color(0xFF059669)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _buildStatItem('Earnings', 'RM ${revenue.toStringAsFixed(2)}', const Color(0xFFFEF3C7), const Color(0xFFD97706)),
              ),
            ],
          );
        }),
        const SizedBox(height: 20),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              tr('MY ACTIVE HARVEST LISTINGS'),
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.grey, letterSpacing: 1.1),
            ),
            ElevatedButton.icon(
              onPressed: _showAddHarvestListingSheet,
              icon: const Icon(LucideIcons.plus, size: 14, color: Colors.white),
              label: Text(tr('New Listing'), style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.white)),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF059669),
                elevation: 0,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (_isLoadingMyListings)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(child: CircularProgressIndicator(color: Color(0xFF059669))),
          )
        else if (_myListingsError != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Text(
              trf('Could not load your listings: {0}', [_myListingsError]),
              style: const TextStyle(color: Colors.red, fontSize: 12),
            ),
          )
        else if (_myListings.isEmpty)
          Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Text(
              tr('No harvest listings yet. Tap "New Listing" to post your first produce.'),
              style: TextStyle(color: Colors.grey, fontSize: 12),
            ),
          )
        else
          // Responsive, balanced grid (cards in a row share one height).
          ResponsiveCardGrid(
            equalHeight: true,
            children: _myListings.map((myCrop) {
          return Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Builder(builder: (context) {
                      final thumb = _listingImageProvider(myCrop['imageUrl'] as String?);
                      return Container(
                        width: 50,
                        height: 50,
                        margin: const EdgeInsets.only(right: 12),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(8),
                          color: const Color(0xFFECFDF5),
                          image: thumb != null
                              ? DecorationImage(
                                  image: thumb,
                                  fit: BoxFit.cover,
                                )
                              : null,
                        ),
                        child: thumb == null ? const Icon(LucideIcons.leaf, color: Color(0xFF059669)) : null,
                      );
                    }),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  tr(myCrop['name']),
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              _buildPriceTag(myCrop, compact: true),
                            ],
                          ),
                          const SizedBox(height: 6),
                          ((myCrop['stock'] as num?) ?? 0) <= 0
                              ? Text(tr('Sold out · hidden from Marketplace until stock is added or an order is cancelled'),
                                  style: const TextStyle(color: Color(0xFFDC2626), fontSize: 11, fontWeight: FontWeight.w600))
                              : Text(trf('Stock remaining: {0} kg', [myCrop['stock']]), style: const TextStyle(color: Colors.grey, fontSize: 11)),
                          const SizedBox(height: 6),
                          _buildFulfillmentChips(myCrop),
                           if (myCrop['isLimitedTime'] == true) ...[
                            const SizedBox(height: 4),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: myCrop['isExpired'] == true ? const Color(0xFFFEF2F2) : const Color(0xFFFFFBEB),
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(
                                    color: myCrop['isExpired'] == true ? const Color(0xFFFCA5A5) : const Color(0xFFFCD34D)),
                              ),
                              child: Text(
                                tr(myCrop['isExpired'] == true
                                    ? 'ENDED - hidden from Marketplace. Edit to repost.'
                                    : _listingEndsLabel(myCrop)),
                                style: TextStyle(
                                    color: myCrop['isExpired'] == true ? const Color(0xFFB91C1C) : const Color(0xFFB45309),
                                    fontSize: 9,
                                    fontWeight: FontWeight.bold),
                              ),
                            ),
                          ],
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              if (myCrop['tags'] != null && myCrop['tags'] is List)
                                ...((myCrop['tags'] as List).map((tag) => Container(
                                  margin: const EdgeInsets.only(right: 6),
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(color: const Color(0xFFE2E8F0), borderRadius: BorderRadius.circular(6)),
                                  child: Text(
                                    tr(tag.toString()),
                                    style: const TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Color(0xFF334155)),
                                  ),
                                )).toList())
                              else
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(color: const Color(0xFFF1F5F9), borderRadius: BorderRadius.circular(6)),
                                  child: Text(
                                    tr(myCrop['isOrganic'] == true ? '🌱 Certified Organic' : 'A-Grade Produce'),
                                    style: const TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Color(0xFF334155)),
                                  ),
                                ),
                            ],
                          )
                        ],
                      ),
                    ),
                  ],
                ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                const SizedBox(height: 12),
                const Divider(color: Color(0xFFF1F5F9)),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _showEditHarvestListingSheet(myCrop),
                        icon: const Icon(LucideIcons.edit2, size: 14, color: Color(0xFF0F172A)),
                        label: Text(tr('Edit Listing'), style: TextStyle(fontSize: 11, color: Color(0xFF0F172A), fontWeight: FontWeight.bold)),
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: Color(0xFFCBD5E1)),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          padding: const EdgeInsets.symmetric(vertical: 8),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _confirmDeleteListing(myCrop),
                        icon: const Icon(LucideIcons.trash2, size: 14, color: Colors.red),
                        label: Text(tr('Delete'), style: TextStyle(fontSize: 11, color: Colors.red, fontWeight: FontWeight.bold)),
                        style: OutlinedButton.styleFrom(
                          side: BorderSide(color: Colors.red.shade100),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          padding: const EdgeInsets.symmetric(vertical: 8),
                        ),
                      ),
                    ),
                  ],
                ),
                  ],
                ),
              ],
            ),
          );
            }).toList(),
          ),
      ],
      ),
    );
  }

  Widget _buildStatItem(String title, String value, Color bg, Color text) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(tr(title), style: TextStyle(fontSize: 11, color: text.withValues(alpha: 0.8), fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          Text(tr(value), style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: text)),
        ],
      ),
    );
  }

  Widget _buildBuyerRequestsSection({required bool isFarmerView}) {
    final myRequestsCount = _buyerRequests.where(_isMyRequest).length;

    final buyerDemandsCount = _buyerRequests.length - myRequestsCount;

    final rf = _requestFilter;
    final rq = _requestSearch.trim().toLowerCase();
    final requestGroups = _requestFilterGroups();
    final visibleRequests = _buyerRequests.where((req) {
      final isMine = _isMyRequest(req);
      if (_requestFilterIndex == 1 && isMine) return false;
      if (_requestFilterIndex == 2 && !isMine) return false;
      String text(Object? v) => (v ?? '').toString().toLowerCase();
      final tags = req['tags'] is List ? (req['tags'] as List).map((t) => t.toString().toLowerCase()).toList() : <String>[];
      if (rq.isNotEmpty &&
          !(text(req['title']).contains(rq) ||
              text(req['buyerName']).contains(rq) ||
              text(req['details']).contains(rq) ||
              text(req['category']).contains(rq) ||
              text(req['location']).contains(rq) ||
              tags.any((t) => t.contains(rq)))) {
        return false;
      }
      if (rf.of('category').isNotEmpty && !rf.of('category').any((c) => c.toLowerCase() == text(req['category']))) return false;
      if (rf.of('division').isNotEmpty && !rf.of('division').contains(matchSarawakDivision(req['location']?.toString()))) return false;
      if (rf.has('urgency', 'emergency') && req['isEmergency'] != true) return false;
      // Price filter = the buyer's max price; "Negotiable" (no max) only
      // shows when no price range is set.
      if (!rf.priceMatches((req['maxPrice'] as num?)?.toDouble())) return false;
      return true;
    }).toList();
    double reqNum(Object? v) => (v as num?)?.toDouble() ?? 0;
    DateTime reqCreated(Map r) => DateTime.tryParse(r['createdAt']?.toString() ?? '') ?? DateTime(2000);
    final List<Map<String, dynamic>> filteredRequests;
    switch (_requestSort) {
      case 'latest':
        filteredRequests = [...visibleRequests]..sort((a, b) => reqCreated(b).compareTo(reqCreated(a)));
      case 'rating':
        filteredRequests = [...visibleRequests]..sort((a, b) => reqNum(b['buyerRating']).compareTo(reqNum(a['buyerRating'])));
      case 'priceAsc':
        filteredRequests = [...visibleRequests]..sort((a, b) => reqNum(a['maxPrice']).compareTo(reqNum(b['maxPrice'])));
      case 'priceDesc':
        filteredRequests = [...visibleRequests]..sort((a, b) => reqNum(b['maxPrice']).compareTo(reqNum(a['maxPrice'])));
      default:
        // Relevance: urgent posts pinned to the top; each group keeps newest-first order.
        filteredRequests = [
          ...visibleRequests.where((req) => req['isEmergency'] == true),
          ...visibleRequests.where((req) => req['isEmergency'] != true),
        ];
    }

    return Container(
      color: const Color(0xFFF8FAFC),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _hideOnScroll(Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            color: const Color(0xFFEFF6FF),
            child: Row(
              children: [
                Icon(LucideIcons.info, size: 18, color: Color(0xFF2563EB)),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    tr('FARMERS LEDGER: Check active requirements posted directly by Sarawak high-volume distributors or post your own sourcing request.'),
                    style: TextStyle(fontSize: 11, color: Color(0xFF1E40AF), fontWeight: FontWeight.w500),
                  ),
                ),
              ],
            ),
          ),

          // Clean Segmented Navbar for switching between Request types
          Container(
            color: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              children: [
                Expanded(
                  child: Container(
                    height: 38,
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: InkWell(
                            onTap: () => setState(() => _requestFilterIndex = 0),
                            child: Container(
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: _requestFilterIndex == 0 ? Colors.white : Colors.transparent,
                                borderRadius: BorderRadius.circular(7),
                                boxShadow: _requestFilterIndex == 0
                                    ? [BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 4, offset: const Offset(0, 1))]
                                    : [],
                              ),
                              child: Text(
                                trf('All ({0})', [_buyerRequests.length]),
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: _requestFilterIndex == 0 ? const Color(0xFF0F172A) : const Color(0xFF64748B),
                                ),
                              ),
                            ),
                          ),
                        ),
                        Expanded(
                          child: InkWell(
                            onTap: () => setState(() => _requestFilterIndex = 1),
                            child: Container(
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: _requestFilterIndex == 1 ? Colors.white : Colors.transparent,
                                borderRadius: BorderRadius.circular(7),
                                boxShadow: _requestFilterIndex == 1
                                    ? [BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 4, offset: const Offset(0, 1))]
                                    : [],
                              ),
                              child: Text(
                                trf('Buyer Demands ({0})', [buyerDemandsCount]),
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: _requestFilterIndex == 1 ? const Color(0xFF059669) : const Color(0xFF64748B),
                                ),
                              ),
                            ),
                          ),
                        ),
                        Expanded(
                          child: InkWell(
                            onTap: () => setState(() => _requestFilterIndex = 2),
                            child: Container(
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: _requestFilterIndex == 2 ? Colors.white : Colors.transparent,
                                borderRadius: BorderRadius.circular(7),
                                boxShadow: _requestFilterIndex == 2
                                    ? [BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 4, offset: const Offset(0, 1))]
                                    : [],
                              ),
                              child: Text(
                                trf('My Requests ({0})', [myRequestsCount]),
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: _requestFilterIndex == 2 ? const Color(0xFF2563EB) : const Color(0xFF64748B),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Shopee-style search + Filter + sort, like the Marketplace.
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _searchField(
                        controller: _requestSearchController,
                        hint: 'Search requests, buyer, tags...',
                        onChanged: (val) => setState(() => _requestSearch = val),
                        onClear: () => setState(() {
                          _requestSearchController.clear();
                          _requestSearch = '';
                        }),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilterButton(
                      count: rf.count,
                      onTap: () async {
                        final result = await showFilterPanel(
                          context,
                          groups: requestGroups,
                          values: rf,
                          priceTitle: "Buyer's Max Price (RM / kg)",
                          priceShortcuts: const [(null, 5, 'Under RM 5'), (5, 20, 'RM 5 - 20'), (20, null, 'RM 20 & up')],
                        );
                        if (result != null) setState(() => _requestFilter = result);
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                SortBar(
                  value: _requestSort,
                  onChanged: (v) => setState(() => _requestSort = v),
                  options: const [('relevance', 'Relevance'), ('latest', 'Latest'), ('rating', 'Top Rated')],
                ),
                ActiveFilterChips(
                  chips: _activeChips(requestGroups, rf, (next) => setState(() => _requestFilter = next)),
                  onClearAll: () => setState(() => _requestFilter = const FilterValues()),
                  summary: rf.isEmpty && rq.isEmpty ? null : trf('{0} results', [filteredRequests.length]),
                ),
                const SizedBox(height: 6),
              ],
            ),
          ),

          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
            child: Row(
              children: [
                Text(
                  tr(_requestFilterIndex == 0
                      ? 'ALL PUBLISHED REQUESTS'
                      : _requestFilterIndex == 1
                          ? 'BUYER & DISTRIBUTOR DEMANDS'
                          : 'MY SOURCING REQUESTS'),
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Color(0xFF64748B), letterSpacing: 0.5),
                ),
                const Spacer(),
                ElevatedButton.icon(
                  onPressed: _showAddRequestSheet,
                  icon: const Icon(LucideIcons.plus, size: 12, color: Colors.white),
                  label: Text(tr('Post Request'), style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.white)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0F172A),
                    minimumSize: const Size(80, 28),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                    elevation: 0,
                  ),
                ),
              ],
            ),
          ),

          ],
          )),
          Expanded(
            child: _isLoadingRequests
                ? const Center(child: CircularProgressIndicator())
                : _requestsError != null
                ? _refreshableMessage(_refreshRequests, Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32.0),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(tr(_requestsError!), textAlign: TextAlign.center, style: const TextStyle(color: Colors.grey)),
                          const SizedBox(height: 8),
                          TextButton(onPressed: _loadRequests, child: Text(tr('Retry'))),
                        ],
                      ),
                    ),
                  ))
                : filteredRequests.isEmpty
                ? _refreshableMessage(_refreshRequests, Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32.0),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(LucideIcons.sliders, size: 36, color: Colors.grey[400]),
                          const SizedBox(height: 12),
                          Text(
                            tr(_requestFilterIndex == 2
                                ? 'No sourcing requests posted by you yet'
                                : 'No sourcing requests found in this view'),
                            style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.grey),
                          ),
                          if (_requestFilterIndex == 2) ...[
                            const SizedBox(height: 8),
                            ElevatedButton.icon(
                              onPressed: _showAddRequestSheet,
                              icon: const Icon(LucideIcons.plus, size: 14),
                              label: Text(tr('Post First Sourcing Request'), style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF059669),
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ))
                : _responsiveGridList(
                    itemCount: filteredRequests.length,
                    onRefresh: _refreshRequests,
                    itemBuilder: (context, index) {
                      final req = filteredRequests[index];
                      final isMine = _isMyRequest(req);
                      final reqTexts = [(req['title'] ?? '').toString(), (req['details'] ?? '').toString()];
                      final reqId = req['id'] == null ? null : 'req:${req['id']}';

                      return Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        // Details on top, buttons at the bottom (lines up in balanced rows).
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFEFF6FF),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        tr(req['category'] ?? 'Other'),
                                        style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: Color(0xFF1D4ED8)),
                                      ),
                                    ),
                                    if (req['isEmergency'] == true) ...[
                                      const SizedBox(width: 6),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFFEE2E2),
                                          borderRadius: BorderRadius.circular(6),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(LucideIcons.alertTriangle, size: 10, color: Color(0xFFDC2626)),
                                            SizedBox(width: 3),
                                            Text(
                                              tr('EMERGENCY'),
                                              style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: Color(0xFFDC2626)),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                                Text(
                                  tr(_requestPostedLabel(req)),
                                  style: const TextStyle(fontSize: 10, color: Color(0xFF94A3B8)),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            TranslatedText(
                              reqTexts,
                              0,
                              id: reqId,
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Color(0xFF0F172A)),
                            ),
                            if (!isMine) TranslateLink(reqTexts, id: reqId),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                const Icon(LucideIcons.clock, size: 12, color: Color(0xFFD97706)),
                                const SizedBox(width: 4),
                                Text(
                                  tr(_requestExpiresLabel(req)),
                                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFFD97706)),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                const Icon(LucideIcons.user, size: 12, color: Colors.grey),
                                const SizedBox(width: 4),
                                Text(tr(req['buyerName'] ?? 'Distributor'), style: const TextStyle(color: Colors.grey, fontSize: 11)),
                                if (req['buyerVerified'] == true) _verifiedTick(),
                                // Only posters who have actually been reviewed get a rating badge.
                                if (req['buyerRating'] case final num rating) ...[
                                const SizedBox(width: 6),
                                InkWell(
                                  onTap: () {
                                    openFeedbackDirectory(
                                      context,
                                      viewerEmail: widget.userEmail ?? '',
                                      userEmail: (req['buyerEmail'] ?? '').toString(),
                                      userName: (req['buyerName'] ?? 'Buyer').toString(),
                                    );
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFFEF3C7),
                                      borderRadius: BorderRadius.circular(4),
                                      border: Border.all(color: const Color(0xFFFDE68A)),
                                    ),
                                    child: Row(
                                      children: [
                                        const Icon(Icons.star, color: Colors.amber, size: 10),
                                        const SizedBox(width: 2),
                                        Text(
                                          trf('{0} ({1}) ↗', [rating.toStringAsFixed(1), req['buyerRatingCount'] ?? 0]),
                                          style: const TextStyle(color: Color(0xFF92400E), fontSize: 9, fontWeight: FontWeight.bold),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                ],
                                const SizedBox(width: 14),
                                const Icon(LucideIcons.mapPin, size: 12, color: Colors.grey),
                                const SizedBox(width: 4),
                                Text(tr(req['location'] ?? 'Sarawak'), style: const TextStyle(color: Colors.grey, fontSize: 11)),
                              ],
                            ),
                            if (_listingImageProvider(req['imageUrl'] as String?) case final sample?) ...[
                              const SizedBox(height: 12),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: Image(image: sample, height: 150, width: double.infinity, fit: BoxFit.cover),
                              ),
                            ],
                            const SizedBox(height: 12),
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF8FAFC),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: TranslatedText(
                                reqTexts,
                                1,
                                id: reqId,
                                style: const TextStyle(fontSize: 11.5, height: 1.4, color: Color(0xFF475569)),
                              ),
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(tr('QTY REQUESTED'), style: TextStyle(fontSize: 8, fontWeight: FontWeight.bold, color: Color(0xFF94A3B8))),
                                    const SizedBox(height: 2),
                                    Text(tr(req['quantity'] ?? 'Any'), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF1E293B))),
                                  ],
                                ),
                                const SizedBox(width: 32),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(tr('TARGET MAX PRICE'), style: TextStyle(fontSize: 8, fontWeight: FontWeight.bold, color: Color(0xFF94A3B8))),
                                    const SizedBox(height: 2),
                                    Text(tr(req['maxPrice'] == null ? 'Negotiable' : 'RM ${req['maxPrice']}/kg'), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFF059669))),
                                  ],
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            if (req['tags'] is List)
                              Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                children: (req['tags'] as List).map((tag) => Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFF1F5F9),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    tr(tag.toString()),
                                    style: const TextStyle(fontSize: 9, color: Color(0xFF64748B), fontWeight: FontWeight.w600),
                                  ),
                                )).toList(),
                              ),
                              ],
                            ),
                            Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                            const SizedBox(height: 14),
                            if (isMine)
                              Row(
                                children: [
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      onPressed: () => _showEditRequestSheet(req),
                                      icon: const Icon(LucideIcons.edit, size: 14, color: Color(0xFF0F172A)),
                                      label: Text(tr('Edit Request'), style: TextStyle(fontSize: 11, color: Color(0xFF0F172A), fontWeight: FontWeight.bold)),
                                      style: OutlinedButton.styleFrom(
                                        side: const BorderSide(color: Color(0xFFCBD5E1)),
                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      onPressed: () => _deleteRequest(req),
                                      icon: const Icon(LucideIcons.trash2, size: 14, color: Colors.red),
                                      label: Text(tr('Delete'), style: TextStyle(fontSize: 11, color: Colors.red, fontWeight: FontWeight.bold)),
                                      style: OutlinedButton.styleFrom(
                                        side: BorderSide(color: Colors.red.shade100),
                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                      ),
                                    ),
                                  ),
                                ],
                              )
                            else
                              SizedBox(
                                height: 38,
                                child: ElevatedButton.icon(
                                  onPressed: () {
                                    final buyerEmail = req['buyerEmail']?.toString() ?? '';
                                    if (buyerEmail.isEmpty) {
                                      showCenterNotice(context, 
                                        SnackBar(content: Text(tr('This buyer does not have an account to chat with yet.'))),
                                      );
                                      return;
                                    }
                                    _openChatWith(
                                      contactEmail: buyerEmail,
                                      contactName: req['buyerName']?.toString() ?? '',
                                      requestId: req['id']?.toString(),
                                      initialMessage: "Hi ${req['buyerName'] ?? 'Partner'}, I saw your active Sarawak Sourcing Request for '${req['title']}'. We have high-quality, fully sun-dried stocks available for logistics transit. Let's arrange dispatch!",
                                    );
                                  },
                                  icon: const Icon(LucideIcons.messageSquare, size: 14, color: Colors.white),
                                  label: Text(tr('Contact Buyer & Propose'), style: TextStyle(fontSize: 11, color: Colors.white, fontWeight: FontWeight.bold)),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFF059669),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                    elevation: 0,
                                  ),
                                ),
                              )
                              ],
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  /// Optional "sample photo" box for the request sheets: tap to pick a photo,
  /// tap again to replace it, or remove it with the x button.
  Widget _buildRequestImagePicker(String imageUrl, void Function(String) onChanged) {
    final image = _listingImageProvider(imageUrl);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          tr('Sample Photo (optional)'),
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Colors.grey),
        ),
        const SizedBox(height: 8),
        InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () async {
            final img = await _pickListingImage();
            if (img != null) onChanged(img.dataUrl);
          },
          child: Container(
            height: image != null ? 140 : null,
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFCBD5E1)),
              image: image != null ? DecorationImage(image: image, fit: BoxFit.cover) : null,
            ),
            child: image != null
                ? Align(
                    alignment: Alignment.topRight,
                    child: InkWell(
                      onTap: () => onChanged(''),
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
                        child: const Icon(LucideIcons.x, size: 14, color: Colors.white),
                      ),
                    ),
                  )
                : Column(
                    children: [
                      Icon(LucideIcons.camera, color: Color(0xFF059669), size: 24),
                      SizedBox(height: 6),
                      Text(
                        tr('Add a photo of the item you need'),
                        textAlign: TextAlign.center,
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Color(0xFF334155)),
                      ),
                      Text(
                        tr('Helps sellers see exactly what you want'),
                        style: TextStyle(fontSize: 9, color: Colors.grey),
                      ),
                    ],
                  ),
          ),
        ),
      ],
    );
  }

  void _showAddRequestSheet() {
    final titleController = TextEditingController();
    final quantityController = TextEditingController();
    final maxPriceController = TextEditingController();
    final detailsController = TextEditingController();
    final tagsController = TextEditingController();
    String selectedCategory = 'Vegetables';
    String selectedLocation = 'Kuching Division';
    int? selectedDurationHours;
    bool isPosting = false;
    String sampleImageUrl = '';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (bc) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return Container(
              padding: EdgeInsets.only(
                top: 16,
                left: 16,
                right: 16,
                bottom: MediaQuery.of(context).viewInsets.bottom + 24,
              ),
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.only(
                  topLeft: Radius.circular(24),
                  topRight: Radius.circular(24),
                ),
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 5,
                        decoration: BoxDecoration(
                          color: const Color(0xFFCBD5E1),
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          tr('POST SOURCING REQUEST'),
                          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Color(0xFF0F172A)),
                        ),
                        IconButton(
                          icon: const Icon(LucideIcons.x, size: 20),
                          onPressed: () => Navigator.pop(bc),
                        ),
                      ],
                    ),
                    const Divider(),
                    const SizedBox(height: 8),
                    TextField(
                      controller: titleController,
                      decoration: InputDecoration(
                        labelText: tr('Title / Produce or Supply Required'),
                        labelStyle: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                        hintText: tr('e.g. Need 300kg High-Yield Paddy Seedlings'),
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: selectedCategory,
                            decoration: InputDecoration(
                              labelText: tr('Category'),
                              labelStyle: TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                              border: OutlineInputBorder(),
                              contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                            ),
                            items: ['Vegetables', 'Fruits', 'Spices', 'Grains', 'Other']
                                .map((cat) => DropdownMenuItem(value: cat, child: Text(tr(cat), style: const TextStyle(fontSize: 12))))
                                .toList(),
                            onChanged: (val) {
                              if (val != null) setSheetState(() => selectedCategory = val);
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: selectedLocation,
                            decoration: InputDecoration(
                              labelText: tr('Sarawak Division'),
                              labelStyle: TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                              border: OutlineInputBorder(),
                              contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                            ),
                            items: [
                              'Kuching Division',
                              'Samarahan Division',
                              'Serian Division',
                              'Sri Aman Division',
                              'Betong Division',
                              'Sarikei Division',
                              'Sibu Division',
                              'Mukah Division',
                              'Kapit Division',
                              'Bintulu Division',
                              'Miri Division',
                              'Limbang Division'
                            ]
                                .map((div) => DropdownMenuItem(value: div, child: Text(tr(div.split(' ')[0]), style: const TextStyle(fontSize: 12))))
                                .toList(),
                            onChanged: (val) {
                              if (val != null) setSheetState(() => selectedLocation = val);
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: quantityController,
                            decoration: InputDecoration(
                              labelText: tr('Quantity Required'),
                              hintText: tr('e.g. 500kg'),
                              border: OutlineInputBorder(),
                              contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: maxPriceController,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            decoration: InputDecoration(
                              labelText: tr('Offer Target Max Price (RM/kg)'),
                              hintText: tr('e.g. 15.00'),
                              border: OutlineInputBorder(),
                              contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: detailsController,
                      maxLines: 2,
                      decoration: InputDecoration(
                        labelText: tr('Detailed Sourcing Requirements'),
                        hintText: tr('Describe organic terms, transport logs, moisture etc.'),
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: tagsController,
                      decoration: InputDecoration(
                        labelText: tr('Tags (comma separated)'),
                        hintText: tr('e.g. #seedlings, #pepper, #bulk'),
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      ),
                    ),
                    const SizedBox(height: 12),
                    _buildRequestImagePicker(
                      sampleImageUrl,
                      (url) => setSheetState(() => sampleImageUrl = url),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<int>(
                      initialValue: selectedDurationHours,
                      decoration: InputDecoration(
                        labelText: tr('Post Time Limit'),
                        hintText: tr('How long should this request stay live?'),
                        prefixIcon: Icon(LucideIcons.clock, size: 18),
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      ),
                      items: _requestTimeLimits.entries
                          .map((option) => DropdownMenuItem(
                                value: option.key,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (option.key == 1) ...[
                                      const Icon(LucideIcons.alertTriangle, size: 14, color: Colors.red),
                                      const SizedBox(width: 6),
                                    ],
                                    Text(
                                      tr(option.value),
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: option.key == 1 ? FontWeight.bold : FontWeight.normal,
                                        color: option.key == 1 ? Colors.red : null,
                                      ),
                                    ),
                                  ],
                                ),
                              ))
                          .toList(),
                      onChanged: (val) => setSheetState(() => selectedDurationHours = val),
                    ),
                    if (selectedDurationHours != null) ...[
                      const SizedBox(height: 6),
                      Text(
                        tr(selectedDurationHours == 1
                            ? 'Marked as EMERGENCY and removed from the board after 1 hour.'
                            : trf('Request will be removed from the board after {0}.', [_requestTimeLimits[selectedDurationHours]])),
                        style: TextStyle(
                          fontSize: 11,
                          color: selectedDurationHours == 1 ? Colors.red : const Color(0xFF64748B),
                        ),
                      ),
                    ],
                    const SizedBox(height: 18),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF0F172A),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      onPressed: isPosting
                          ? null
                          : () async {
                        final title = titleController.text.trim();
                        if (title.isEmpty) {
                          showCenterNotice(context, 
                            SnackBar(content: Text(tr('Please specify a title for the crop request.'))),
                          );
                          return;
                        }
                        if (selectedDurationHours == null) {
                          showCenterNotice(context, 
                            SnackBar(content: Text(tr('Please choose a time limit for the request.'))),
                          );
                          return;
                        }

                        setSheetState(() => isPosting = true);
                        final Map<String, dynamic> created;
                        try {
                          created = await ApiService.createRequest({
                            'title': title,
                            'category': selectedCategory,
                            'location': selectedLocation,
                            'quantity': quantityController.text.trim(),
                            'maxPrice': double.tryParse(maxPriceController.text.trim()),
                            'details': detailsController.text.trim(),
                            'tags': _parseRequestTags(tagsController.text, selectedCategory),
                            'imageUrl': sampleImageUrl,
                            'durationHours': selectedDurationHours,
                            'buyerName': _myName ?? 'User',
                            'buyerEmail': widget.userEmail ?? '',
                          });
                        } catch (e) {
                          setSheetState(() => isPosting = false);
                          if (!mounted) return;
                          showCenterNotice(this.context, 
                            SnackBar(content: Text(tr(e.toString())), backgroundColor: Colors.red),
                          );
                          return;
                        }
                        if (!mounted) return;

                        setState(() {
                          _buyerRequests.insert(0, created);
                        });

                        if (bc.mounted) Navigator.pop(bc);
                        showCenterNotice(this.context, 
                          SnackBar(
                            content: Text(tr('Sourcing request successfully broadcasted over Sarawak harvest network!')),
                            backgroundColor: Color(0xFF059669),
                          ),
                        );
                      },
                      child: isPosting
                          ? const SizedBox(
                              height: 18,
                              width: 18,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : Text(
                              tr('PUBLISH SOURCING REQUEST'),
                              style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                            ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _showEditRequestSheet(Map<String, dynamic> req) {
    final titleController = TextEditingController(text: req['title']);
    final quantityController = TextEditingController(text: req['quantity']);
    final maxPriceController = TextEditingController(text: req['maxPrice']?.toString() ?? '');
    final detailsController = TextEditingController(text: req['details']);
    final tagsController = TextEditingController(
      text: req['tags'] is List ? (req['tags'] as List).join(', ') : '',
    );
    String selectedCategory = req['category'] ?? 'Vegetables';
    String selectedLocation = req['location'] ?? 'Kuching Division';
    String sampleImageUrl = req['imageUrl']?.toString() ?? '';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (bc) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return Container(
              padding: EdgeInsets.only(
                top: 16,
                left: 16,
                right: 16,
                bottom: MediaQuery.of(context).viewInsets.bottom + 24,
              ),
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.only(
                  topLeft: Radius.circular(24),
                  topRight: Radius.circular(24),
                ),
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 5,
                        decoration: BoxDecoration(
                          color: const Color(0xFFCBD5E1),
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          tr('EDIT SOURCING REQUEST'),
                          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Color(0xFF0F172A)),
                        ),
                        IconButton(
                          icon: const Icon(LucideIcons.x, size: 20),
                          onPressed: () => Navigator.pop(bc),
                        ),
                      ],
                    ),
                    const Divider(),
                    const SizedBox(height: 8),
                    TextField(
                      controller: titleController,
                      decoration: InputDecoration(
                        labelText: tr('Title / Produce Required'),
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: ['Vegetables', 'Fruits', 'Spices', 'Grains', 'Other'].contains(selectedCategory)
                                ? selectedCategory
                                : 'Vegetables',
                            decoration: InputDecoration(
                              labelText: tr('Category'),
                              border: OutlineInputBorder(),
                              contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                            ),
                            items: ['Vegetables', 'Fruits', 'Spices', 'Grains', 'Other']
                                .map((cat) => DropdownMenuItem(value: cat, child: Text(tr(cat), style: const TextStyle(fontSize: 12))))
                                .toList(),
                            onChanged: (val) {
                              if (val != null) setSheetState(() => selectedCategory = val);
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: [
                              'Kuching Division',
                              'Samarahan Division',
                              'Serian Division',
                              'Sri Aman Division',
                              'Betong Division',
                              'Sarikei Division',
                              'Sibu Division',
                              'Mukah Division',
                              'Kapit Division',
                              'Bintulu Division',
                              'Miri Division',
                              'Limbang Division'
                            ].contains(selectedLocation)
                                ? selectedLocation
                                : 'Kuching Division',
                            decoration: InputDecoration(
                              labelText: tr('Sarawak Division'),
                              border: OutlineInputBorder(),
                              contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                            ),
                            items: [
                              'Kuching Division',
                              'Samarahan Division',
                              'Serian Division',
                              'Sri Aman Division',
                              'Betong Division',
                              'Sarikei Division',
                              'Sibu Division',
                              'Mukah Division',
                              'Kapit Division',
                              'Bintulu Division',
                              'Miri Division',
                              'Limbang Division'
                            ]
                                .map((div) => DropdownMenuItem(value: div, child: Text(tr(div.split(' ')[0]), style: const TextStyle(fontSize: 12))))
                                .toList(),
                            onChanged: (val) {
                              if (val != null) setSheetState(() => selectedLocation = val);
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: quantityController,
                            decoration: InputDecoration(
                              labelText: tr('Quantity Required'),
                              border: OutlineInputBorder(),
                              contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: maxPriceController,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            decoration: InputDecoration(
                              labelText: tr('Target Max Price (RM/kg)'),
                              border: OutlineInputBorder(),
                              contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: detailsController,
                      maxLines: 2,
                      decoration: InputDecoration(
                        labelText: tr('Detailed Requirements'),
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: tagsController,
                      decoration: InputDecoration(
                        labelText: tr('Tags (comma separated)'),
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      ),
                    ),
                    const SizedBox(height: 12),
                    _buildRequestImagePicker(
                      sampleImageUrl,
                      (url) => setSheetState(() => sampleImageUrl = url),
                    ),
                    const SizedBox(height: 18),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF059669),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      onPressed: () async {
                        final title = titleController.text.trim();
                        if (title.isEmpty) return;

                        final Map<String, dynamic> updated;
                        try {
                          updated = await ApiService.updateRequest(req['id'].toString(), {
                            'title': title,
                            'category': selectedCategory,
                            'location': selectedLocation,
                            'quantity': quantityController.text.trim(),
                            'maxPrice': double.tryParse(maxPriceController.text.trim()),
                            'details': detailsController.text.trim(),
                            'tags': _parseRequestTags(tagsController.text, selectedCategory),
                            'imageUrl': sampleImageUrl,
                            'buyerEmail': widget.userEmail ?? '',
                          });
                        } catch (e) {
                          if (!mounted) return;
                          showCenterNotice(this.context, 
                            SnackBar(content: Text(tr(e.toString())), backgroundColor: Colors.red),
                          );
                          return;
                        }
                        if (!mounted) return;

                        setState(() => req.addAll(updated));

                        if (bc.mounted) Navigator.pop(bc);
                        showCenterNotice(this.context, 
                          SnackBar(
                            content: Text(tr('Sourcing request updated successfully!')),
                            backgroundColor: Color(0xFF059669),
                          ),
                        );
                      },
                      child: Text(
                        tr('UPDATE SOURCING REQUEST'),
                        style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  /// "Ends in 5h", "Ends in 2 days" - time left on a limited-time listing.
  String _listingEndsLabel(Map<String, dynamic> crop) {
    final end = DateTime.tryParse(crop['expiresAt']?.toString() ?? '');
    if (end == null) {
      return trf('Limited Deal: {0} {1}', [crop['durationValue'] ?? 24, crop['durationUnit'] ?? tr("Hours")]);
    }
    final left = end.toLocal().difference(DateTime.now());
    if (left.isNegative) return 'Limited Deal: Ended';
    if (left.inHours < 1) return trf('Limited Deal: ends in {0}m', [left.inMinutes < 1 ? 1 : left.inMinutes]);
    if (left.inDays < 1) return trf('Limited Deal: ends in {0}h', [left.inHours]);
    return trf('Limited Deal: ends in {0} day{1}', [left.inDays, left.inDays == 1 ? '' : 's']);
  }

  String _rmText(num? value) {
    final v = (value ?? 0).toDouble();
    return v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);
  }

  /// Price shown on a listing card for each listing type.
  Widget _buildPriceTag(Map<String, dynamic> crop, {bool compact = false}) {
    final type = listingTypeOf(crop);
    if (type == 'free' || type == 'donation') {
      final donation = type == 'donation';
      return Container(
        padding: EdgeInsets.symmetric(horizontal: compact ? 6 : 8, vertical: compact ? 2 : 3),
        decoration: BoxDecoration(
          color: donation ? const Color(0xFFEDE9FE) : const Color(0xFFD1FAE5),
          borderRadius: BorderRadius.circular(compact ? 4 : 6),
          border: Border.all(color: donation ? const Color(0xFF8B5CF6) : const Color(0xFF10B981)),
        ),
        child: Text(
          tr(donation ? (compact ? 'DONATION' : 'DONATION (RM 0)') : (compact ? 'FREE' : 'FREE PRODUCE')),
          style: TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: compact ? 10 : 11,
            color: donation ? const Color(0xFF6D28D9) : const Color(0xFF047857),
          ),
        ),
      );
    }
    final price = Text(
      trf('RM {0}/kg', [_rmText(crop['price'] as num?)]),
      style: TextStyle(fontWeight: FontWeight.bold, fontSize: compact ? 14 : 16, color: const Color(0xFF059669)),
    );
    final original = (crop['originalPrice'] as num?)?.toDouble();
    final current = (crop['price'] as num?)?.toDouble() ?? 0;
    if (type != 'discount' || original == null || original <= current) return price;
    final off = ((1 - current / original) * 100).round();
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        price,
        const SizedBox(width: 6),
        Text(
          trf('RM {0}', [_rmText(original)]),
          style: TextStyle(
            fontSize: compact ? 10 : 11,
            color: Colors.grey,
            decoration: TextDecoration.lineThrough,
          ),
        ),
        const SizedBox(width: 4),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
          decoration: BoxDecoration(color: const Color(0xFFDC2626), borderRadius: BorderRadius.circular(4)),
          child: Text(trf('-{0}%', [off]),
              style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w800)),
        ),
      ],
    );
  }

  /// Listing type chips (Standard / Free / Donation / Lower Price) plus the
  /// matching price and stock fields, shared by the Add and Edit forms.
  Widget _buildListingTypeFields({
    required String listingType,
    required TextEditingController priceController,
    required TextEditingController originalPriceController,
    required TextEditingController stockController,
    required ValueChanged<String> onTypeChanged,
  }) {
    final bool zeroPrice = listingType == 'free' || listingType == 'donation';
    final stockField = TextField(
      controller: stockController,
      keyboardType: TextInputType.number,
      decoration: InputDecoration(
        labelText: tr('Stock (kg)'),
        hintText: tr('e.g. 500'),
        border: OutlineInputBorder(),
        isDense: true,
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(tr('Listing Type *'),
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF334155))),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: kListingTypeLabels.entries.map((e) {
            final selected = e.key == listingType;
            return ChoiceChip(
              label: Text(tr(e.value),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: selected ? Colors.white : const Color(0xFF334155),
                  )),
              selected: selected,
              showCheckmark: false,
              selectedColor: e.key == 'standard' ? const Color(0xFF0F172A) : const Color(0xFF059669),
              backgroundColor: const Color(0xFFF1F5F9),
              onSelected: (_) => onTypeChanged(e.key),
            );
          }).toList(),
        ),
        const SizedBox(height: 6),
        Text(
          tr(kListingTypeHints[listingType] ?? ''),
          style: TextStyle(
            fontSize: 11,
            color: listingType == 'standard' ? const Color(0xFF64748B) : const Color(0xFF047857),
          ),
        ),
        const SizedBox(height: 12),
        if (listingType == 'discount') ...[
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: originalPriceController,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: tr('Usual Price (RM/kg)'),
                    hintText: tr('e.g. 10.00'),
                    border: OutlineInputBorder(),
                    isDense: true,
                    prefixText: 'RM ',
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: priceController,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: tr('Lower Price (RM/kg)'),
                    hintText: tr('e.g. 6.00'),
                    border: OutlineInputBorder(),
                    isDense: true,
                    prefixText: 'RM ',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          stockField,
        ] else
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: priceController,
                  keyboardType: TextInputType.number,
                  enabled: !zeroPrice,
                  decoration: InputDecoration(
                    labelText: zeroPrice
                        ? trf('Price ({0})', [listingType == 'donation' ? tr('DONATION') : tr('FREE')])
                        : 'Price (RM/kg)',
                    hintText: zeroPrice ? '0.00' : 'e.g. 18.50',
                    border: const OutlineInputBorder(),
                    isDense: true,
                    prefixText: zeroPrice ? null : 'RM ',
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(child: stockField),
            ],
          ),
      ],
    );
  }

  void _showEditHarvestListingSheet(Map<String, dynamic> crop) {
    final nameController = TextEditingController(text: crop['name']);
    final priceController = TextEditingController(text: (crop['price'] ?? 0.0).toString());
    final stockController = TextEditingController(text: (crop['stock'] ?? 0).toString());
    
    String listingType = listingTypeOf(crop);
    bool isFree = listingType == 'free' || listingType == 'donation';
    bool isLimitedTime = crop['isLimitedTime'] == true || listingType != 'standard';
    final originalPriceController = TextEditingController(
        text: crop['originalPrice'] == null ? '' : crop['originalPrice'].toString());
    final durationController = TextEditingController(text: (crop['durationValue'] ?? 24).toString());
    String durationUnit = crop['durationUnit'] ?? 'Hours';
    bool offersSelfPickup = _offersSelfPickup(crop);
    bool offersDelivery = _offersDelivery(crop);
    final pickupAddressController = TextEditingController(text: (crop['pickupAddress'] ?? '').toString());
    double? pickupLat = (crop['pickupLat'] as num?)?.toDouble();
    double? pickupLng = (crop['pickupLng'] as num?)?.toDouble();
    String? deliveryVehicle = (crop['deliveryVehicle'] ?? '').toString().isEmpty ? null : crop['deliveryVehicle'].toString();
    const categoryOptions = ['Grains', 'Spices', 'Vegetables', 'Fruits', 'Other'];
    String selectedCategory = categoryOptions.contains(crop['category']) ? crop['category'] : 'Vegetables';
    String selectedDivision = matchSarawakDivision(crop['location']?.toString()) ??
        matchSarawakDivision(_myLoc) ??
        kSarawakDivisions.first;

    String initialTags = '';
    if (crop['tags'] is List) {
      initialTags = (crop['tags'] as List).join(' ');
    }
    final tagsController = TextEditingController(text: initialTags);
    
    String selectedImageUrl = crop['imageUrl'] ?? '';
    bool isCustomImageUploaded = selectedImageUrl.isNotEmpty;
    String pickedFileName = '';
    bool isSubmitting = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (BuildContext bc) {
        return StatefulBuilder(
          builder: (BuildContext context, setStateState) {
            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(context).viewInsets.bottom,
                top: 16,
                left: 16,
                right: 16,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          tr('Edit Harvest Produce'),
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                        ),
                        IconButton(
                          icon: const Icon(LucideIcons.x, size: 20),
                          onPressed: () => Navigator.pop(bc),
                        ),
                      ],
                    ),
                    const Divider(color: Color(0xFFE2E8F0)),
                    const SizedBox(height: 8),
                    TextField(
                      controller: nameController,
                      decoration: InputDecoration(
                        labelText: tr('Produce/Crop Name'),
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: selectedCategory,
                      decoration: InputDecoration(
                        labelText: tr('Category'),
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: categoryOptions
                          .map((cat) => DropdownMenuItem(value: cat, child: Text(tr(cat))))
                          .toList(),
                      onChanged: (val) {
                        if (val != null) setStateState(() => selectedCategory = val);
                      },
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: selectedDivision,
                      decoration: InputDecoration(
                        labelText: tr('Farm Location (Sarawak Division) *'),
                        helperText: tr('Buyers filter the Marketplace by this division'),
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: kSarawakDivisions
                          .map((div) => DropdownMenuItem(value: div, child: Text(tr(div))))
                          .toList(),
                      onChanged: (val) {
                        if (val != null) setStateState(() => selectedDivision = val);
                      },
                    ),
                    const SizedBox(height: 12),
                    _buildListingTypeFields(
                      listingType: listingType,
                      priceController: priceController,
                      originalPriceController: originalPriceController,
                      stockController: stockController,
                      onTypeChanged: (t) => setStateState(() {
                        listingType = t;
                        isFree = t == 'free' || t == 'donation';
                        if (isFree) {
                          priceController.text = '0.00';
                        } else if (priceController.text == '0.00' || priceController.text == '0' || priceController.text == '0.0') {
                          priceController.text = '';
                        }
                        // Surplus produce is always posted under Limited Time.
                        if (t != 'standard') isLimitedTime = true;
                      }),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: isLimitedTime ? const Color(0xFFFFFBEB) : const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: isLimitedTime ? const Color(0xFFFCD34D) : const Color(0xFFE2E8F0),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                LucideIcons.clock,
                                size: 16,
                                color: isLimitedTime ? const Color(0xFFD97706) : const Color(0xFF64748B),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  tr('Limited Time Sales / Post Duration'),
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12,
                                    color: isLimitedTime ? const Color(0xFF92400E) : const Color(0xFF334155),
                                  ),
                                ),
                              ),
                              Switch(
                                value: isLimitedTime,
                                activeThumbColor: const Color(0xFFD97706),
                                // Surplus produce must have a time limit.
                                onChanged: listingType != 'standard'
                                    ? null
                                    : (val) {
                                        setStateState(() {
                                          isLimitedTime = val;
                                        });
                                      },
                              ),
                            ],
                          ),
                          if (listingType != 'standard')
                            Padding(
                              padding: EdgeInsets.only(top: 2),
                              child: Text(
                                tr('Required for surplus produce: the listing leaves the Marketplace when the time ends.'),
                                style: TextStyle(fontSize: 10, color: Color(0xFF92400E)),
                              ),
                            ),
                          if (isLimitedTime) ...[
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(
                                  flex: 2,
                                  child: TextField(
                                    controller: durationController,
                                    keyboardType: TextInputType.number,
                                    decoration: InputDecoration(
                                      labelText: tr('Posting Duration'),
                                      hintText: tr('e.g. 24 or 3'),
                                      border: OutlineInputBorder(),
                                      isDense: true,
                                      contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  flex: 2,
                                  child: DropdownButtonFormField<String>(
                                    initialValue: durationUnit,
                                    decoration: InputDecoration(
                                      labelText: tr('Unit'),
                                      border: OutlineInputBorder(),
                                      isDense: true,
                                      contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                    ),
                                    items: [
                                      DropdownMenuItem(value: 'Hours', child: Text(tr('Hours'), style: TextStyle(fontSize: 12))),
                                      DropdownMenuItem(value: 'Days', child: Text(tr('Days'), style: TextStyle(fontSize: 12))),
                                    ],
                                    onChanged: (val) {
                                      if (val != null) {
                                        setStateState(() {
                                          durationUnit = val;
                                        });
                                      }
                                    },
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              trf('Item will highlight as a special deal for {0} {1}.', [durationController.text.trim(), durationUnit]),
                              style: const TextStyle(fontSize: 10, color: Color(0xFFB45309), fontWeight: FontWeight.w500),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    _buildFulfillmentSelector(
                      selfPickup: offersSelfPickup,
                      delivery: offersDelivery,
                      onChanged: (pickup, delivery) => setStateState(() {
                        offersSelfPickup = pickup;
                        offersDelivery = delivery;
                      }),
                    ),
                    if (offersSelfPickup || offersDelivery) ...[
                      const SizedBox(height: 12),
                      _buildPickupLocationField(
                        controller: pickupAddressController,
                        lat: pickupLat,
                        lng: pickupLng,
                        onChanged: (lat, lng) => setStateState(() {
                          pickupLat = lat;
                          pickupLng = lng;
                        }),
                        title: offersSelfPickup ? 'Pickup / farm location *' : 'Farm location *',
                        helper: offersDelivery
                            ? trf('Select it on the map: deliveries start here and the fee is based on the road distance.' '{0}', [offersSelfPickup ? tr(' Self-pickup buyers will see this address.') : ''])
                            : 'Buyers who choose self-pickup will see this address.',
                      ),
                    ],
                    if (offersDelivery) ...[
                      const SizedBox(height: 12),
                      _buildDeliveryVehiclePicker(
                        selected: deliveryVehicle,
                        onChanged: (id) => setStateState(() => deliveryVehicle = id),
                      ),
                    ],
                    const SizedBox(height: 16),
                    TextField(
                      controller: tagsController,
                      decoration: InputDecoration(
                        labelText: tr('Add tags (space-separated)'),
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      tr('Crop Display Image (Upload photo)'),
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Colors.grey),
                    ),
                    const SizedBox(height: 8),
                    InkWell(
                      onTap: () async {
                        final source = await _chooseImageSource();
                        if (source == null) return;
                        final img = await _pickListingImage(source: source);
                        if (img == null) return;
                        setStateState(() {
                          isCustomImageUploaded = true;
                          selectedImageUrl = img.dataUrl;
                          pickedFileName = img.name;
                        });
                      },
                      child: Container(
                        height: isCustomImageUploaded ? 140 : null,
                        padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFCBD5E1), style: BorderStyle.solid),
                          image: isCustomImageUploaded && selectedImageUrl.isNotEmpty
                              ? DecorationImage(image: _listingImageProvider(selectedImageUrl)!, fit: BoxFit.cover)
                              : null,
                        ),
                        child: isCustomImageUploaded
                            ? Align(
                                alignment: Alignment.bottomRight,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF059669),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    tr(pickedFileName.isNotEmpty ? trf('✓ {0} selected!', [pickedFileName]) : '✓ Current photo'),
                                    style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                                  ),
                                ),
                              )
                            : Column(
                                children: [
                                  const Icon(LucideIcons.camera, color: Color(0xFF059669), size: 28),
                                  const SizedBox(height: 8),
                                  Text(
                                    tr('Upload photo from phone camera or gallery'),
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 11,
                                      color: Color(0xFF334155),
                                    ),
                                  ),
                                  Text(
                                    tr('Tap to take a photo or choose one from your gallery'),
                                    style: TextStyle(fontSize: 9, color: Colors.grey),
                                  ),
                                ],
                              ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF059669),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      onPressed: isSubmitting
                          ? null
                          : () async {
                        if (nameController.text.trim().isEmpty) return;
                        if (!offersSelfPickup && !offersDelivery) {
                          showCenterNotice(context, 
                            SnackBar(
                              content: Text(tr('Choose at least one option: self-pickup or delivery.')),
                              backgroundColor: Colors.red,
                            ),
                          );
                          return;
                        }
                        if (offersDelivery && deliveryVehicle == null) {
                          showCenterNotice(context,
                            SnackBar(
                              content: Text(tr('Delivery needs your delivery vehicle. Choose the vehicle you deliver with.')),
                              backgroundColor: Colors.red,
                            ),
                          );
                          return;
                        }
                        if (offersDelivery && pickupLat == null) {
                          showCenterNotice(context,
                            SnackBar(
                              content: Text(tr('Delivery needs your farm location. Tap "Select on Map" so the delivery fee can be worked out.')),
                              backgroundColor: Colors.red,
                            ),
                          );
                          return;
                        }
                        if (offersSelfPickup && pickupAddressController.text.trim().isEmpty && pickupLat == null) {
                          showCenterNotice(context, 
                            SnackBar(
                              content: Text(tr('Self-pickup needs a pickup address. Type it in or select the location on the map.')),
                              backgroundColor: Colors.red,
                            ),
                          );
                          return;
                        }
                        final double price = isFree ? 0.0 : (double.tryParse(priceController.text) ?? crop['price']);
                        final int stock = int.tryParse(stockController.text) ?? crop['stock'];
                        final int durVal = int.tryParse(durationController.text) ?? 24;
                        final List<String> tags = tagsController.text
                            .split(' ')
                            .where((t) => t.trim().isNotEmpty)
                            .toList();
                        final String imageUrl = selectedImageUrl.isNotEmpty
                            ? selectedImageUrl
                            : (crop['imageUrl'] ?? '');
                        final String listingId = crop['id'].toString();

                        setStateState(() => isSubmitting = true);
                        try {
                          final response = await ApiService.updateListing(listingId, {
                            'name': nameController.text.trim(),
                            'category': selectedCategory,
                            'location': selectedDivision,
                            'price': price,
                            'stock': stock,
                            'tags': tags,
                            'imageUrl': imageUrl,
                            'isFree': isFree,
                            'listingType': listingType,
                            'originalPrice': listingType == 'discount' ? double.tryParse(originalPriceController.text.trim()) : null,
                            'isLimitedTime': isLimitedTime,
                            'durationValue': durVal,
                            'durationUnit': durationUnit,
                            'offersSelfPickup': offersSelfPickup,
                            'offersDelivery': offersDelivery,
                            'pickupAddress': offersSelfPickup || offersDelivery ? pickupAddressController.text.trim() : '',
                            'pickupLat': offersSelfPickup || offersDelivery ? pickupLat : null,
                            'pickupLng': offersSelfPickup || offersDelivery ? pickupLng : null,
                            'deliveryVehicle': offersDelivery ? deliveryVehicle : '',
                            'farmerEmail': widget.userEmail ?? '',
                          });

                          final listing = (response['listing'] as Map?)?.cast<String, dynamic>() ?? {};

                          if (!mounted) return;
                          setState(() {
                            final idx = _myListings.indexWhere((c) => c['id'] == crop['id']);
                            if (idx != -1) {
                              _myListings[idx] = listing;
                            }
                          });
                          _loadMarketplaceListings();
                          Navigator.pop(bc);
                          showCenterNotice(this.context, 
                            SnackBar(
                              content: Text(trf('"{0}" updated successfully!', [nameController.text])),
                              backgroundColor: const Color(0xFF059669),
                            ),
                          );
                        } catch (e) {
                          if (!mounted) return;
                          setStateState(() => isSubmitting = false);
                          showCenterNotice(this.context, 
                            SnackBar(
                              content: Text(tr(e is ApiException ? e.message : 'Failed to update listing. Please try again.')),
                              backgroundColor: Colors.red,
                            ),
                          );
                        }
                      },
                      child: isSubmitting
                          ? const SizedBox(
                              height: 18,
                              width: 18,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : Text(tr('Save Changes'), style: TextStyle(fontWeight: FontWeight.bold)),
                    ),
                    const SizedBox(height: 20),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _showAddHarvestListingSheet() {
    final nameController = TextEditingController();
    final priceController = TextEditingController();
    final stockController = TextEditingController();
    final tagsController = TextEditingController();
    final durationController = TextEditingController(text: '24');
    
    String listingType = 'standard';
    bool isFree = false;
    bool isLimitedTime = false;
    final originalPriceController = TextEditingController();
    String durationUnit = 'Hours';
    bool offersSelfPickup = true;
    bool offersDelivery = false;
    String? deliveryVehicle;
    final pickupAddressController = TextEditingController();
    double? pickupLat;
    double? pickupLng;
    String selectedCategory = 'Vegetables';
    String selectedDivision = matchSarawakDivision(_myLoc) ?? kSarawakDivisions.first;
    String selectedImageUrl = '';
    bool isCustomImageUploaded = false;
    String pickedFileName = '';
    bool isSubmitting = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (BuildContext bc) {
        return StatefulBuilder(
          builder: (BuildContext context, setStateState) {
            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(context).viewInsets.bottom,
                top: 16,
                left: 16,
                right: 16,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          tr('Post New Harvest Produce'),
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Color(0xFF0F172A)),
                        ),
                        IconButton(
                          icon: const Icon(LucideIcons.x, size: 20),
                          onPressed: () => Navigator.pop(bc),
                        ),
                      ],
                    ),
                    const Divider(color: Color(0xFFE2E8F0)),
                    const SizedBox(height: 8),
                    TextField(
                      controller: nameController,
                      decoration: InputDecoration(
                        labelText: tr('Produce/Crop Name'),
                        hintText: tr('e.g. Traditional Organic Bario Red Rice'),
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: selectedCategory,
                      decoration: InputDecoration(
                        labelText: tr('Category'),
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: const ['Grains', 'Spices', 'Vegetables', 'Fruits', 'Other']
                          .map((cat) => DropdownMenuItem(value: cat, child: Text(tr(cat))))
                          .toList(),
                      onChanged: (val) {
                        if (val != null) setStateState(() => selectedCategory = val);
                      },
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: selectedDivision,
                      decoration: InputDecoration(
                        labelText: tr('Farm Location (Sarawak Division) *'),
                        helperText: tr('Buyers filter the Marketplace by this division'),
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: kSarawakDivisions
                          .map((div) => DropdownMenuItem(value: div, child: Text(tr(div))))
                          .toList(),
                      onChanged: (val) {
                        if (val != null) setStateState(() => selectedDivision = val);
                      },
                    ),
                    const SizedBox(height: 12),
                    _buildListingTypeFields(
                      listingType: listingType,
                      priceController: priceController,
                      originalPriceController: originalPriceController,
                      stockController: stockController,
                      onTypeChanged: (t) => setStateState(() {
                        listingType = t;
                        isFree = t == 'free' || t == 'donation';
                        if (isFree) {
                          priceController.text = '0.00';
                        } else if (priceController.text == '0.00' || priceController.text == '0' || priceController.text == '0.0') {
                          priceController.text = '';
                        }
                        // Surplus produce is always posted under Limited Time.
                        if (t != 'standard') isLimitedTime = true;
                      }),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: isLimitedTime ? const Color(0xFFFFFBEB) : const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: isLimitedTime ? const Color(0xFFFCD34D) : const Color(0xFFE2E8F0),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                LucideIcons.clock,
                                size: 16,
                                color: isLimitedTime ? const Color(0xFFD97706) : const Color(0xFF64748B),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  tr('Limited Time Sales / Post Duration'),
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12,
                                    color: isLimitedTime ? const Color(0xFF92400E) : const Color(0xFF334155),
                                  ),
                                ),
                              ),
                              Switch(
                                value: isLimitedTime,
                                activeThumbColor: const Color(0xFFD97706),
                                // Surplus produce must have a time limit.
                                onChanged: listingType != 'standard'
                                    ? null
                                    : (val) {
                                        setStateState(() {
                                          isLimitedTime = val;
                                        });
                                      },
                              ),
                            ],
                          ),
                          if (listingType != 'standard')
                            Padding(
                              padding: EdgeInsets.only(top: 2),
                              child: Text(
                                tr('Required for surplus produce: the listing leaves the Marketplace when the time ends.'),
                                style: TextStyle(fontSize: 10, color: Color(0xFF92400E)),
                              ),
                            ),
                          if (isLimitedTime) ...[
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(
                                  flex: 2,
                                  child: TextField(
                                    controller: durationController,
                                    keyboardType: TextInputType.number,
                                    decoration: InputDecoration(
                                      labelText: tr('Posting Duration'),
                                      hintText: tr('e.g. 24 or 3'),
                                      border: OutlineInputBorder(),
                                      isDense: true,
                                      contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  flex: 2,
                                  child: DropdownButtonFormField<String>(
                                    initialValue: durationUnit,
                                    decoration: InputDecoration(
                                      labelText: tr('Unit'),
                                      border: OutlineInputBorder(),
                                      isDense: true,
                                      contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                    ),
                                    items: [
                                      DropdownMenuItem(value: 'Hours', child: Text(tr('Hours'), style: TextStyle(fontSize: 12))),
                                      DropdownMenuItem(value: 'Days', child: Text(tr('Days'), style: TextStyle(fontSize: 12))),
                                    ],
                                    onChanged: (val) {
                                      if (val != null) {
                                        setStateState(() {
                                          durationUnit = val;
                                        });
                                      }
                                    },
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              trf('Item will highlight as a special deal for {0} {1}.', [durationController.text.trim(), durationUnit]),
                              style: const TextStyle(fontSize: 10, color: Color(0xFFB45309), fontWeight: FontWeight.w500),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    _buildFulfillmentSelector(
                      selfPickup: offersSelfPickup,
                      delivery: offersDelivery,
                      onChanged: (pickup, delivery) => setStateState(() {
                        offersSelfPickup = pickup;
                        offersDelivery = delivery;
                      }),
                    ),
                    if (offersSelfPickup || offersDelivery) ...[
                      const SizedBox(height: 12),
                      _buildPickupLocationField(
                        controller: pickupAddressController,
                        lat: pickupLat,
                        lng: pickupLng,
                        onChanged: (lat, lng) => setStateState(() {
                          pickupLat = lat;
                          pickupLng = lng;
                        }),
                        title: offersSelfPickup ? 'Pickup / farm location *' : 'Farm location *',
                        helper: offersDelivery
                            ? trf('Select it on the map: deliveries start here and the fee is based on the road distance.' '{0}', [offersSelfPickup ? tr(' Self-pickup buyers will see this address.') : ''])
                            : 'Buyers who choose self-pickup will see this address.',
                      ),
                    ],
                    if (offersDelivery) ...[
                      const SizedBox(height: 12),
                      _buildDeliveryVehiclePicker(
                        selected: deliveryVehicle,
                        onChanged: (id) => setStateState(() => deliveryVehicle = id),
                      ),
                    ],
                    const SizedBox(height: 16),
                    TextField(
                      controller: tagsController,
                      decoration: InputDecoration(
                        labelText: tr('Add tags (space-separated)'),
                        hintText: tr('e.g. #organicharvest #localfood #bario'),
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      tr('Crop Display Image (Upload photo)'),
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Colors.grey),
                    ),
                    const SizedBox(height: 8),
                    InkWell(
                      onTap: () async {
                        final source = await _chooseImageSource();
                        if (source == null) return;
                        final img = await _pickListingImage(source: source);
                        if (img == null) return;
                        setStateState(() {
                          isCustomImageUploaded = true;
                          selectedImageUrl = img.dataUrl;
                          pickedFileName = img.name;
                        });
                      },
                      child: Container(
                        height: isCustomImageUploaded ? 140 : null,
                        padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFCBD5E1), style: BorderStyle.solid),
                          image: isCustomImageUploaded && selectedImageUrl.isNotEmpty
                              ? DecorationImage(image: _listingImageProvider(selectedImageUrl)!, fit: BoxFit.cover)
                              : null,
                        ),
                        child: isCustomImageUploaded
                            ? Align(
                                alignment: Alignment.bottomRight,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF059669),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    trf('✓ {0} selected!', [pickedFileName]),
                                    style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                                  ),
                                ),
                              )
                            : Column(
                                children: [
                                  const Icon(LucideIcons.camera, color: Color(0xFF059669), size: 28),
                                  const SizedBox(height: 8),
                                  Text(
                                    tr('Upload photo from phone camera or gallery'),
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 11,
                                      color: Color(0xFF334155),
                                    ),
                                  ),
                                  Text(
                                    tr('Tap to take a photo or choose one from your gallery'),
                                    style: TextStyle(fontSize: 9, color: Colors.grey),
                                  ),
                                ],
                              ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF059669),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      onPressed: isSubmitting
                          ? null
                          : () async {
                        if (nameController.text.trim().isEmpty) return;
                        if (!offersSelfPickup && !offersDelivery) {
                          showCenterNotice(context, 
                            SnackBar(
                              content: Text(tr('Choose at least one option: self-pickup or delivery.')),
                              backgroundColor: Colors.red,
                            ),
                          );
                          return;
                        }
                        if (offersDelivery && deliveryVehicle == null) {
                          showCenterNotice(context,
                            SnackBar(
                              content: Text(tr('Delivery needs your delivery vehicle. Choose the vehicle you deliver with.')),
                              backgroundColor: Colors.red,
                            ),
                          );
                          return;
                        }
                        if (offersDelivery && pickupLat == null) {
                          showCenterNotice(context,
                            SnackBar(
                              content: Text(tr('Delivery needs your farm location. Tap "Select on Map" so the delivery fee can be worked out.')),
                              backgroundColor: Colors.red,
                            ),
                          );
                          return;
                        }
                        if (offersSelfPickup && pickupAddressController.text.trim().isEmpty && pickupLat == null) {
                          showCenterNotice(context, 
                            SnackBar(
                              content: Text(tr('Self-pickup needs a pickup address. Type it in or select the location on the map.')),
                              backgroundColor: Colors.red,
                            ),
                          );
                          return;
                        }
                        final double price = isFree ? 0.0 : (double.tryParse(priceController.text) ?? 10.0);
                        final int stock = int.tryParse(stockController.text) ?? 200;
                        final int durVal = int.tryParse(durationController.text) ?? 24;
                        final List<String> tags = tagsController.text
                            .split(' ')
                            .where((t) => t.trim().isNotEmpty)
                            .toList();
                        final String imageUrl = selectedImageUrl.isNotEmpty
                            ? selectedImageUrl
                            : 'https://images.unsplash.com/photo-1596547609652-9cf5d8d76921?auto=format&fit=crop&w=400&q=80';
                        final String farmerEmail = widget.userEmail ?? '';
                        final String farmerName = _myName ?? 'My Farm (You)';

                        if (farmerEmail.isEmpty) {
                          showCenterNotice(context, 
                            SnackBar(
                              content: Text(tr('Could not identify your account. Please log in again.')),
                              backgroundColor: Colors.red,
                            ),
                          );
                          return;
                        }

                        setStateState(() => isSubmitting = true);
                        try {
                          final response = await ApiService.createListing({
                            'name': nameController.text.trim(),
                            'category': selectedCategory,
                            'location': selectedDivision,
                            'price': price,
                            'stock': stock,
                            'tags': tags,
                            'imageUrl': imageUrl,
                            'isFree': isFree,
                            'listingType': listingType,
                            'originalPrice': listingType == 'discount' ? double.tryParse(originalPriceController.text.trim()) : null,
                            'isLimitedTime': isLimitedTime,
                            'durationValue': durVal,
                            'durationUnit': durationUnit,
                            'offersSelfPickup': offersSelfPickup,
                            'offersDelivery': offersDelivery,
                            'pickupAddress': offersSelfPickup || offersDelivery ? pickupAddressController.text.trim() : '',
                            'pickupLat': offersSelfPickup || offersDelivery ? pickupLat : null,
                            'pickupLng': offersSelfPickup || offersDelivery ? pickupLng : null,
                            'deliveryVehicle': offersDelivery ? deliveryVehicle : '',
                            'farmerName': farmerName,
                            'farmerEmail': farmerEmail,
                          });

                          final listing = (response['listing'] as Map?)?.cast<String, dynamic>() ?? {};

                          if (!mounted) return;
                          setState(() {
                            _myListings.insert(0, listing);
                          });
                          _loadMarketplaceListings();
                          Navigator.pop(bc);
                          showCenterNotice(this.context, 
                            SnackBar(
                              content: Text(trf('{0} posted successfully!', [nameController.text])),
                              backgroundColor: const Color(0xFF059669),
                            ),
                          );
                        } catch (e) {
                          if (!mounted) return;
                          setStateState(() => isSubmitting = false);
                          showCenterNotice(this.context, 
                            SnackBar(
                              content: Text(tr(e is ApiException ? e.message : 'Failed to post listing. Please try again.')),
                              backgroundColor: Colors.red,
                            ),
                          );
                        }
                      },
                      child: isSubmitting
                          ? const SizedBox(
                              height: 18,
                              width: 18,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : Text(tr('Post New Produce'), style: TextStyle(fontWeight: FontWeight.bold)),
                    ),
                    const SizedBox(height: 20),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildOrderHistory() {
    return Column(
      children: [
        // Clean Segmented Navbar at top to easily switch between "My Contract" and "My Order"
        Container(
          color: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Container(
            height: 42,
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Expanded(
                  child: InkWell(
                    onTap: () => setState(() => _contractsSubTabNavIndex = 0),
                    child: Container(
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: _contractsSubTabNavIndex == 0 ? Colors.white : Colors.transparent,
                        borderRadius: BorderRadius.circular(9),
                        boxShadow: _contractsSubTabNavIndex == 0
                            ? [BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 4, offset: const Offset(0, 1))]
                            : [],
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            LucideIcons.fileCheck,
                            size: 15,
                            color: _contractsSubTabNavIndex == 0 ? const Color(0xFF059669) : const Color(0xFF64748B),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            trf('My Contract ({0})', [_myContracts.length]),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: _contractsSubTabNavIndex == 0 ? const Color(0xFF0F172A) : const Color(0xFF64748B),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: InkWell(
                    onTap: () => setState(() => _contractsSubTabNavIndex = 1),
                    child: Container(
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: _contractsSubTabNavIndex == 1 ? Colors.white : Colors.transparent,
                        borderRadius: BorderRadius.circular(9),
                        boxShadow: _contractsSubTabNavIndex == 1
                            ? [BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 4, offset: const Offset(0, 1))]
                            : [],
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            LucideIcons.shoppingBag,
                            size: 15,
                            color: _contractsSubTabNavIndex == 1 ? const Color(0xFF2563EB) : const Color(0xFF64748B),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            trf('My Order ({0})', [_myOrders.length]),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: _contractsSubTabNavIndex == 1 ? const Color(0xFF0F172A) : const Color(0xFF64748B),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),

        Expanded(
          child: _isLoadingOrders
              ? const Center(child: CircularProgressIndicator())
              : _ordersError != null
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(tr(_ordersError!), textAlign: TextAlign.center, style: const TextStyle(color: Colors.grey)),
                            const SizedBox(height: 8),
                            TextButton(onPressed: _loadOrders, child: Text(tr('Retry'))),
                          ],
                        ),
                      ),
                    )
                  : BackToTopButton(
                      controller: _ordersScroll,
                      resetKey: _contractsSubTabNavIndex,
                      child: _contractsSubTabNavIndex == 0
                          ? _buildSalesContractsView()
                          : _buildFarmerOrdersView(),
                    ),
        ),
      ],
    );
  }

  Widget _buildSalesContractsView() {
    // Contracts that finished every step (Arrived / Picked Up) move to History.
    // Cancelled contracts move to History too.
    final active = _myContracts.where((o) => !_isOrderClosed(o)).toList();
    final completed = _myContracts.where(_isOrderClosed).toList();

    if (_myContracts.isEmpty) {
      return RefreshIndicator(
        onRefresh: _loadOrders,
        child: ListView(
        controller: _ordersScroll,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16.0),
        children: [
          _buildEarningsCard(),
          const SizedBox(height: 48),
          const Icon(LucideIcons.fileCheck, size: 48, color: Color(0xFFCBD5E1)),
          const SizedBox(height: 12),
          Text(tr('No Sales Contracts Active'), textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Color(0xFF0F172A))),
          const SizedBox(height: 6),
          Text(tr('When a buyer accepts a deal you proposed in chat, or orders your listing, the order appears here.'), textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: Colors.grey)),
        ],
      ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadOrders,
      child: ListView(
      controller: _ordersScroll,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16.0),
      children: [
        _buildEarningsCard(),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: Text(
                tr('MY SALES & SUPPLY CONTRACTS'),
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.grey, letterSpacing: 1.1),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: const Color(0xFFECFDF5),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                trf('{0} Active', [active.length]),
                style: const TextStyle(fontSize: 10, color: Color(0xFF059669), fontWeight: FontWeight.bold),
              ),
            ),
            const SizedBox(width: 8),
            _buildOrderHistoryButton(completed.length, asSeller: true),
          ],
        ),
        const SizedBox(height: 12),
        if (active.isEmpty)
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Column(
              children: [
                const Icon(LucideIcons.checkCircle2, size: 36, color: Color(0xFF6EE7B7)),
                const SizedBox(height: 8),
                Text(tr('No active contracts'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Color(0xFF0F172A))),
                const SizedBox(height: 4),
                Text(
                  trf('All {0} of your contracts are completed or cancelled. Tap History to see them.', [completed.length]),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 11, color: Colors.grey),
                ),
              ],
            ),
          ),
        _cardGrid([for (final ord in active) _buildContractCard(ord)]),
      ],
    ),
    );
  }

  /// One sales contract card for "My Contract" and the contract History page.
  /// [update] replaces setState so rating / review taps also rebuild History.
  Widget _buildContractCard(Map<String, dynamic> ord, {void Function(VoidCallback fn)? update}) {
    final void Function(VoidCallback fn) refresh = update ?? setState;
    final isDelivered = _isOrderCompleted(ord);
    final isCancelled = _isOrderCancelled(ord);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                trf('CONTRACT #{0}', [ord['id']]),
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, fontFamily: 'monospace', color: Color(0xFF0F172A)),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: isCancelled
                      ? const Color(0xFFFEF2F2)
                      : isDelivered
                          ? const Color(0xFFECFDF5)
                          : const Color(0xFFFFFBEB),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  tr(ord['status']),
                  style: TextStyle(
                    color: isCancelled
                        ? const Color(0xFFDC2626)
                        : isDelivered
                            ? const Color(0xFF059669)
                            : const Color(0xFFD97706),
                    fontWeight: FontWeight.bold,
                    fontSize: 10,
                  ),
                ),
              ),
            ],
          ),
          const Divider(height: 24, color: Color(0xFFE2E8F0)),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr(ord['cropName']),
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Color(0xFF0F172A)),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      trf('Buyer: {0} • {1} {2}', [ord['buyer'] ?? 'Buyer', ord['quantity'], ord['unit'] ?? 'kg']),
                      style: const TextStyle(color: Color(0xFF2563EB), fontWeight: FontWeight.w600, fontSize: 11),
                    ),
                  ],
                ),
              ),
              Text(
                trf('RM {0}', [ord['price'].toStringAsFixed(2)]),
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: Color(0xFF059669)),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _buildContractDetails(ord),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(LucideIcons.mapPin, size: 14, color: Colors.grey),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  tr(ord['method'] != null ? ord['address'] : trf('Deliver to: {0}', [ord['address']])),
                  style: const TextStyle(color: Colors.grey, fontSize: 11),
                ),
              ),
            ],
          ),

          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _showInvoiceDialog(context, ord),
                  icon: const Icon(LucideIcons.fileText, size: 13, color: Color(0xFF0F172A)),
                  label: Text(
                    tr('View Trade Invoice'),
                    style: TextStyle(fontSize: 10, color: Color(0xFF0F172A), fontWeight: FontWeight.bold),
                    overflow: TextOverflow.ellipsis,
                  ),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: Color(0xFFCBD5E1)),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _showTransactionHistoryDialog(context, ord, isSeller: true),
                  icon: const Icon(LucideIcons.history, size: 13, color: Color(0xFF2563EB)),
                  label: Text(
                    tr('Transaction History'),
                    style: TextStyle(fontSize: 10, color: Color(0xFF2563EB), fontWeight: FontWeight.bold),
                    overflow: TextOverflow.ellipsis,
                  ),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: Color(0xFF93C5FD)),
                    backgroundColor: const Color(0xFFEFF6FF),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 14),
          // --- Fulfilment progress & photo proof (seller updates) ---
          if (isCancelled)
            _buildCancelledInfo(ord, isSeller: true)
          else
            _buildOrderProgress(ord, isSeller: true),

          if (isDelivered) ...[
            const SizedBox(height: 12),
            const Divider(color: Color(0xFFE2E8F0)),
            if (ord['buyerRating'] != null) ...[
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFF0FDF4),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFFDCFCE7)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(tr('⭐ Farm Rating for Buyer logged:'), style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF166534))),
                    const SizedBox(height: 2),
                    Row(
                      children: List.generate(ord['buyerRating'], (i) => const Icon(Icons.star, color: Colors.amber, size: 14)),
                    ),
                    const SizedBox(height: 4),
                    Text(trf('"{0}"', [ord['buyerFeedback']]), style: const TextStyle(fontSize: 10, fontStyle: FontStyle.italic, color: Colors.grey)),
                  ],
                ),
              )
            ] else ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFEEF2F6),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(tr('Give Rating and Feedback to Buyer'), style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),
                    Row(
                      children: List.generate(5, (index) {
                        final int currentRatingSelection = ord['tempRating'] ?? 5;
                        return GestureDetector(
                          onTap: () {
                            refresh(() {
                              ord['tempRating'] = index + 1;
                            });
                          },
                          child: Icon(
                            index < currentRatingSelection ? Icons.star : Icons.star_border,
                            color: Colors.amber,
                            size: 24,
                          ),
                        );
                      }),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      onChanged: (val) {
                        ord['tempFeedback'] = val;
                      },
                      style: const TextStyle(fontSize: 12),
                      decoration: InputDecoration(
                        hintText: tr('Type your custom feedback here...'),
                        hintStyle: TextStyle(fontSize: 11, color: Colors.grey),
                        filled: true,
                        fillColor: Colors.white,
                        contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        border: OutlineInputBorder(
                          borderSide: BorderSide(color: Color(0xFFCBD5E1)),
                          borderRadius: BorderRadius.all(Radius.circular(6)),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderSide: BorderSide(color: Color(0xFFE2E8F0)),
                          borderRadius: BorderRadius.all(Radius.circular(6)),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF0F172A),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                          elevation: 0,
                        ),
                        onPressed: ord['reviewSubmitting'] == true ? null : () => _submitOrderReview(ord, refresh),
                        child: Text(tr('Submit Review'), style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
                      ),
                    ),
                  ],
                ),
              )
            ]
          ]
        ],
      ),
    );
  }

  /// The contract's key terms at a glance: where it came from, the agreed
  /// price, the agreed date, how the buyer pays, and a quick chat button.
  Widget _buildContractDetails(Map<String, dynamic> ord) {
    final isPickup = _isPickupOrder(ord);
    final pricePerUnit = ord['pricePerUnit'] as double?;
    final pending = _isCheckoutPending(ord);
    final cash = _isCashOrder(ord);
    final sellerAmount = ord['sellerAmount'] as double? ?? 0;
    final paymentColor = !pending && (cash || ord['paymentStatus'] == 'paid')
        ? const Color(0xFF047857)
        : const Color(0xFFB45309);

    Widget item(IconData icon, String label, String value, {Color? color}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 2.5),
          child: Row(
            children: [
              Icon(icon, size: 13, color: const Color(0xFF94A3B8)),
              const SizedBox(width: 6),
              SizedBox(width: 92, child: Text(tr(label), style: const TextStyle(fontSize: 10.5, color: Color(0xFF64748B)))),
              Expanded(
                child: Text(
                  tr(value),
                  textAlign: TextAlign.right,
                  style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: color ?? const Color(0xFF0F172A)),
                ),
              ),
            ],
          ),
        );

    return Container(
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        children: [
          item(LucideIcons.fileSignature, 'Source', ord['source'] == 'marketplace' ? 'Marketplace order' : 'Chat deal'),
          if (pricePerUnit != null)
            item(LucideIcons.tag, 'Agreed price',
                'RM ${pricePerUnit.toStringAsFixed(2)} / ${ord['unit'] ?? 'kg'} × ${ord['quantity']}'),
          item(isPickup ? LucideIcons.store : LucideIcons.truck, isPickup ? 'Collection date' : 'Delivery date',
              (ord['scheduledDate'] ?? 'Not set').toString()),
          item(cash ? LucideIcons.banknote : LucideIcons.creditCard, 'Payment', _paymentLabel(ord), color: paymentColor),
          if (!cash && !pending && sellerAmount > 0)
            item(LucideIcons.wallet, 'You receive', 'RM ${sellerAmount.toStringAsFixed(2)}', color: const Color(0xFF047857)),
          item(LucideIcons.calendar, 'Created', (ord['date'] ?? '').toString()),
          if ((ord['buyerEmail'] ?? '').toString().isNotEmpty && !_isOrderCompleted(ord))
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                onPressed: () => _openChatWith(
                  contactEmail: ord['buyerEmail'].toString(),
                  contactName: (ord['buyer'] ?? '').toString(),
                ),
                icon: const Icon(LucideIcons.messageCircle, size: 13, color: Color(0xFF2563EB)),
                label: Text(tr('Chat with Buyer'), style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF2563EB))),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildFarmerOrdersView() {
    // Orders that finished every step (Arrived / Picked Up) move to History.
    // Cancelled orders move to History too.
    final active = _myOrders.where((o) => !_isOrderClosed(o)).toList();
    final completed = _myOrders.where(_isOrderClosed).toList();

    if (_myOrders.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(LucideIcons.shoppingBag, size: 48, color: Color(0xFFCBD5E1)),
              const SizedBox(height: 12),
              Text(tr('No Purchase Orders Yet'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Color(0xFF0F172A))),
              const SizedBox(height: 6),
              Text(tr('Crops and produce you buy from other farmers in the marketplace will be listed here.'), textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: Colors.grey)),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF059669),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  elevation: 0,
                ),
                onPressed: () {
                  setState(() {
                    _farmerSubsectionIndex = 1; // Switch to Browse Crops
                    _bottomNavIndex = 0; // Return to Crops tab
                  });
                },
                icon: const Icon(LucideIcons.search, size: 14),
                label: Text(tr('Browse Crops Marketplace'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
              )
            ],
          ),
        ),
      );
    }

    return ListView(
      controller: _ordersScroll,
      padding: const EdgeInsets.all(16.0),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                tr('MY PURCHASES FROM OTHER FARMS'),
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.grey, letterSpacing: 1.1),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: const Color(0xFFEFF6FF),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                trf('{0} Active', [active.length]),
                style: const TextStyle(fontSize: 10, color: Color(0xFF2563EB), fontWeight: FontWeight.bold),
              ),
            ),
            const SizedBox(width: 8),
            _buildOrderHistoryButton(completed.length),
          ],
        ),
        const SizedBox(height: 12),
        if (active.isEmpty)
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Column(
              children: [
                const Icon(LucideIcons.checkCircle2, size: 36, color: Color(0xFF6EE7B7)),
                const SizedBox(height: 8),
                Text(tr('No active orders'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Color(0xFF0F172A))),
                const SizedBox(height: 4),
                Text(
                  trf('All {0} of your orders are completed or cancelled. Tap History to see them.', [completed.length]),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 11, color: Colors.grey),
                ),
              ],
            ),
          ),
        _cardGrid([for (final ord in active) _buildPurchaseOrderCard(ord)]),
      ],
    );
  }

  Widget _buildOrderHistoryButton(int count, {bool asSeller = false}) {
    return OutlinedButton.icon(
      style: OutlinedButton.styleFrom(
        foregroundColor: const Color(0xFF0F172A),
        side: const BorderSide(color: Color(0xFFCBD5E1)),
        backgroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        minimumSize: const Size(0, 30),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
      onPressed: () => _openOrderHistory(asSeller: asSeller),
      icon: const Icon(LucideIcons.history, size: 13),
      label: Text(trf('History ({0})', [count]), style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
    );
  }

  /// Full page listing completed orders (every step done), newest completion
  /// first: the buyer's purchases ("My Order"), or with [asSeller] the
  /// owner's sales contracts ("My Contract"). [focusId] is an order that just
  /// completed: it is shown first with a prompt to rate the other side.
  void _openOrderHistory({required bool asSeller, String? focusId}) {
    if (_isHistoryOpen) return;
    _isHistoryOpen = true;
    if (focusId != null) _promptedReviewIds.add(focusId);

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => StatefulBuilder(
          builder: (pageContext, setPage) {
            final cancelled = (asSeller ? _myContracts : _myOrders).where(_isOrderCancelled).toList()
              ..sort((x, y) => ((y['cancelledAt'] as DateTime?) ?? DateTime(0)).compareTo((x['cancelledAt'] as DateTime?) ?? DateTime(0)));
            final completed = (asSeller ? _myContracts : _myOrders).where(_isOrderCompleted).toList()
              ..sort((x, y) {
                if (focusId != null) {
                  if (x['dbId']?.toString() == focusId) return -1;
                  if (y['dbId']?.toString() == focusId) return 1;
                }
                final dx = x['proofAt'] as DateTime?;
                final dy = y['proofAt'] as DateTime?;
                if (dx == null && dy == null) return 0;
                if (dx == null) return 1;
                if (dy == null) return -1;
                return dy.compareTo(dx);
              });
            final double totalAmount = completed.fold(0.0, (sum, o) => sum + ((o['price'] as num?) ?? 0).toDouble());
            final focused = focusId == null
                ? null
                : completed.cast<Map<String, dynamic>?>().firstWhere(
                      (o) => o!['dbId']?.toString() == focusId,
                      orElse: () => null,
                    );
            // The review this user writes: the buyer rates the seller, the owner rates the buyer.
            final bool askForReview = focused != null && focused[asSeller ? 'buyerRating' : 'sellerRating'] == null;

            return Scaffold(
              backgroundColor: const Color(0xFFF8FAFC),
              appBar: AppBar(
                backgroundColor: const Color(0xFFC4EFBD),
                surfaceTintColor: const Color(0xFFC4EFBD),
                foregroundColor: const Color(0xFF0F172A),
                title: Text(tr(asSeller ? 'Contract History' : 'Order History'),
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
              ),
              body: completed.isEmpty && cancelled.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(LucideIcons.history, size: 48, color: Color(0xFFCBD5E1)),
                            const SizedBox(height: 12),
                            Text(tr(asSeller ? 'No completed contracts yet' : 'No completed orders yet'),
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Color(0xFF0F172A))),
                            const SizedBox(height: 6),
                            Text(
                              trf('{0} move here once the buyer confirms receiving or picking them up.', [asSeller ? 'Contracts' : 'Orders']),
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontSize: 12, color: Colors.grey),
                            ),
                          ],
                        ),
                      ),
                    )
                  : BackToTopButton.builder(
                      builder: (historyScroll) => ListView(
                      controller: historyScroll,
                      padding: const EdgeInsets.all(16),
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                tr(asSeller ? 'COMPLETED CONTRACTS' : 'COMPLETED ORDERS'),
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.grey, letterSpacing: 1.1),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: const Color(0xFFECFDF5),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                trf('{0} Completed • RM {1} {2}', [completed.length, totalAmount.toStringAsFixed(2), asSeller ? 'earned' : 'spent']),
                                style: const TextStyle(fontSize: 10, color: Color(0xFF059669), fontWeight: FontWeight.bold),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        if (askForReview)
                          Container(
                            margin: const EdgeInsets.only(bottom: 12),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFFBEB),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: const Color(0xFFFDE68A)),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.star_rounded, color: Colors.amber, size: 28),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        trf('Order {0}: {1}', [focused['status'] == 'Picked Up' ? 'picked up' : 'received', focused['cropName']]),
                                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Color(0xFF92400E)),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        tr(asSeller
                                            ? trf('How was {0} as a buyer? Leave a rating and feedback below.', [focused['buyer'] ?? tr('the buyer')])
                                            : trf('How was your order from {0}? Leave a rating and feedback below.', [focused['farmer'] ?? tr('the seller')])),
                                        style: const TextStyle(fontSize: 10, color: Color(0xFFB45309)),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        _cardGrid(completed.map((ord) {
                          void update(VoidCallback fn) {
                            setState(fn);
                            setPage(() {});
                          }

                          return asSeller
                              ? _buildContractCard(ord, update: update)
                              : _buildPurchaseOrderCard(ord, update: update);
                        }).toList()),
                        if (cancelled.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Text(
                            trf('CANCELLED ({0})', [cancelled.length]),
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.grey, letterSpacing: 1.1),
                          ),
                          const SizedBox(height: 12),
                          _cardGrid(cancelled.map((ord) {
                            void update(VoidCallback fn) {
                              setState(fn);
                              setPage(() {});
                            }

                            return asSeller
                                ? _buildContractCard(ord, update: update)
                                : _buildPurchaseOrderCard(ord, update: update);
                          }).toList()),
                        ],
                      ],
                    ),
                    ),
            );
          },
        ),
      ),
    ).then((_) {
      _isHistoryOpen = false;
      if (mounted) {
        setState(() {});
        _loadOrders(); // catch up on anything that changed while History was open
      }
    });
  }

  /// One purchase card for "My Order" and the order History page. [update]
  /// replaces setState so rating / review taps also rebuild the History page.
  Widget _buildPurchaseOrderCard(Map<String, dynamic> ord, {void Function(VoidCallback fn)? update}) {
    final void Function(VoidCallback fn) refresh = update ?? setState;
    final isDelivered = _isOrderCompleted(ord);
    final isCancelled = _isOrderCancelled(ord);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                trf('ORDER #{0}', [ord['id']]),
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, fontFamily: 'monospace', color: Color(0xFF0F172A)),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: isCancelled
                      ? const Color(0xFFFEF2F2)
                      : isDelivered
                          ? const Color(0xFFECFDF5)
                          : const Color(0xFFFFFBEB),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  tr(ord['status']),
                  style: TextStyle(
                    color: isCancelled
                        ? const Color(0xFFDC2626)
                        : isDelivered
                            ? const Color(0xFF059669)
                            : const Color(0xFFD97706),
                    fontWeight: FontWeight.bold,
                    fontSize: 10,
                  ),
                ),
              ),
            ],
          ),
          const Divider(height: 24, color: Color(0xFFE2E8F0)),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr(ord['cropName']),
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Color(0xFF0F172A)),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      trf('Purchased from: {0} • {1} {2}', [ord['farmer'] ?? 'Other Farmer', ord['quantity'], ord['unit'] ?? 'kg']),
                      style: const TextStyle(color: Color(0xFF059669), fontWeight: FontWeight.w600, fontSize: 11),
                    ),
                  ],
                ),
              ),
              Text(
                trf('RM {0}', [ord['price'].toStringAsFixed(2)]),
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: Color(0xFF059669)),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(LucideIcons.mapPin, size: 14, color: Colors.grey),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  tr(ord['method'] != null ? ord['address'] : trf('Delivery Address: {0}', [ord['address']])),
                  style: const TextStyle(color: Colors.grey, fontSize: 11),
                ),
              ),
            ],
          ),

          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _showPurchaseInvoiceDialog(context, ord),
                  icon: const Icon(LucideIcons.fileText, size: 13, color: Color(0xFF0F172A)),
                  label: Text(
                    tr('View Purchase Invoice'),
                    style: TextStyle(fontSize: 10, color: Color(0xFF0F172A), fontWeight: FontWeight.bold),
                    overflow: TextOverflow.ellipsis,
                  ),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: Color(0xFFCBD5E1)),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _showTransactionHistoryDialog(context, ord, isSeller: false),
                  icon: const Icon(LucideIcons.history, size: 13, color: Color(0xFF2563EB)),
                  label: Text(
                    tr('Transaction History'),
                    style: TextStyle(fontSize: 10, color: Color(0xFF2563EB), fontWeight: FontWeight.bold),
                    overflow: TextOverflow.ellipsis,
                  ),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: Color(0xFF93C5FD)),
                    backgroundColor: const Color(0xFFEFF6FF),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 14),
          // --- Fulfilment progress & photo proof (read-only for buyer) ---
          if (isCancelled)
            _buildCancelledInfo(ord, isSeller: false, refresh: refresh)
          else
            _buildOrderProgress(ord, isSeller: false),
          // The buyer can still cancel until the seller packs the order.
          if (_canCancelOrder(ord)) ...[
            const SizedBox(height: 10),
            _buildCancelOrderButton(ord, refresh),
          ],

          if (isDelivered) ...[
            const SizedBox(height: 12),
            const Divider(color: Color(0xFFE2E8F0)),
            if (ord['sellerRating'] != null) ...[
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFF0FDF4),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFFDCFCE7)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(tr('⭐ Rating for Seller logged:'), style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF166534))),
                    const SizedBox(height: 2),
                    Row(
                      children: List.generate(ord['sellerRating'], (i) => const Icon(Icons.star, color: Colors.amber, size: 14)),
                    ),
                    const SizedBox(height: 4),
                    Text(trf('"{0}"', [ord['sellerFeedback']]), style: const TextStyle(fontSize: 10, fontStyle: FontStyle.italic, color: Colors.grey)),
                  ],
                ),
              )
            ] else ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFEEF2F6),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(tr('Give Rating and Feedback to Seller'), style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),
                    Row(
                      children: List.generate(5, (index) {
                        final int currentRatingSelection = ord['tempRating'] ?? 5;
                        return GestureDetector(
                          onTap: () {
                            refresh(() {
                              ord['tempRating'] = index + 1;
                            });
                          },
                          child: Icon(
                            index < currentRatingSelection ? Icons.star : Icons.star_border,
                            color: Colors.amber,
                            size: 24,
                          ),
                        );
                      }),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      onChanged: (val) {
                        ord['tempFeedback'] = val;
                      },
                      style: const TextStyle(fontSize: 12),
                      decoration: InputDecoration(
                        hintText: tr('Type your feedback about the seller here...'),
                        hintStyle: TextStyle(fontSize: 11, color: Colors.grey),
                        filled: true,
                        fillColor: Colors.white,
                        contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        border: OutlineInputBorder(
                          borderSide: BorderSide(color: Color(0xFFCBD5E1)),
                          borderRadius: BorderRadius.all(Radius.circular(6)),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderSide: BorderSide(color: Color(0xFFE2E8F0)),
                          borderRadius: BorderRadius.all(Radius.circular(6)),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF0F172A),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                          elevation: 0,
                        ),
                        onPressed: ord['reviewSubmitting'] == true ? null : () => _submitOrderReview(ord, refresh),
                        child: Text(tr('Submit Review'), style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
                      ),
                    ),
                  ],
                ),
              )
            ]
          ]
        ],
      ),
    );
  }

  void _showInvoiceDialog(BuildContext context, Map<String, dynamic> ord) {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        final double itemPrice = (ord['price'] as num).toDouble();
        final int qty = (ord['quantity'] as num).toInt();
        final double unitPrice = itemPrice / qty;
        final String farmerName = ord['farmer'] ?? 'Ethan (Your Farm)';
        final String buyerName = ord['buyer'] ?? 'Kuching Food Terminal';
        final String orderId = ord['id'] ?? 'SWK-0000';
        final String dateStr = ord['date'] ?? 'Today';

        return Dialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: Container(
            padding: const EdgeInsets.all(20),
            constraints: const BoxConstraints(maxWidth: 400),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          const Icon(LucideIcons.sprout, color: Color(0xFF059669), size: 20),
                          const SizedBox(width: 6),
                          Text(
                            tr('SwkHarvest'),
                            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Color(0xFF059669)),
                          ),
                        ],
                      ),
                      IconButton(
                        icon: const Icon(Icons.close, size: 18),
                        onPressed: () => Navigator.pop(context),
                      )
                    ],
                  ),
                  const Divider(color: Color(0xFFE2E8F0)),
                  const SizedBox(height: 10),
                  Center(
                    child: Text(
                      tr('OFFICIAL DIGITAL TRADE INVOICE'),
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF1E293B), letterSpacing: 0.8),
                    ),
                  ),
                  const SizedBox(height: 15),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(tr('INVOICE NO'), style: TextStyle(fontSize: 8, color: Colors.grey, fontWeight: FontWeight.bold)),
                          Text(tr(orderId), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11, fontFamily: 'monospace')),
                        ],
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(tr('DATE ISSUED'), style: TextStyle(fontSize: 8, color: Colors.grey, fontWeight: FontWeight.bold)),
                          Text(tr(dateStr), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11)),
                        ],
                      )
                    ],
                  ),
                  const SizedBox(height: 15),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(tr('SUPPLIER (SENDER)'), style: TextStyle(fontSize: 8, color: Color(0xFF059669), fontWeight: FontWeight.bold)),
                        const SizedBox(height: 2),
                        Text(tr(farmerName), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11)),
                        Text(tr('Registered Highlands'), style: TextStyle(fontSize: 9, color: Colors.grey)),
                        const Divider(height: 12),
                        Text(tr('RECIPIENT (BUYER)'), style: TextStyle(fontSize: 8, color: Color(0xFF1D4ED8), fontWeight: FontWeight.bold)),
                        const SizedBox(height: 2),
                        Text(tr(buyerName), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11)),
                        Text(tr(ord['address'] ?? 'Sarawak Agro Depot'), style: const TextStyle(fontSize: 9, color: Colors.grey)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 15),
                  Text(tr('ORDERED ITEMS'), style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Colors.grey)),
                  const SizedBox(height: 6),
                  Container(
                    decoration: BoxDecoration(
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Column(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                          color: const Color(0xFFF1F5F9),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(child: Text(tr('Crop Produce'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 9))),
                              Text(tr('Qty'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 9)),
                              SizedBox(width: 40, child: Text(tr('Rate'), textAlign: TextAlign.right, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 9))),
                              SizedBox(width: 60, child: Text(tr('Subtotal'), textAlign: TextAlign.right, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 9))),
                            ],
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(child: Text(tr(ord['cropName'] ?? ''), style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w500))),
                              Text(trf('{0}kg', [qty]), style: const TextStyle(fontSize: 10)),
                              SizedBox(width: 40, child: Text(trf('RM{0}', [unitPrice.toStringAsFixed(2)]), textAlign: TextAlign.right, style: const TextStyle(fontSize: 10))),
                              SizedBox(width: 60, child: Text(trf('RM{0}', [itemPrice.toStringAsFixed(2)]), textAlign: TextAlign.right, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold))),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 15),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(tr('GOVERNMENT TAX'), style: TextStyle(fontSize: 8, color: Colors.grey, fontWeight: FontWeight.bold)),
                          Text(tr('SST 0% Exempted'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 10, color: Color(0xFF059669))),
                        ],
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(tr('TOTAL AMOUNT DUE'), style: TextStyle(fontSize: 8, color: Colors.grey, fontWeight: FontWeight.bold)),
                          Text(trf('RM {0}', [itemPrice.toStringAsFixed(2)]), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Color(0xFF059669))),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 15),
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEFF6FF),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(LucideIcons.shieldCheck, size: 12, color: Color(0xFF1D4ED8)),
                        SizedBox(width: 4),
                        Text(
                          tr('Verified on Sarawak Agro Digital Trust Ledger'),
                          style: TextStyle(fontSize: 8.5, fontWeight: FontWeight.bold, color: Color(0xFF1E40AF)),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF059669),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                        elevation: 0,
                      ),
                      onPressed: () {
                        showCenterNotice(context, 
                          SnackBar(
                            content: Text(tr('📥 PDF Invoice downloaded successfully to device downloads!')),
                            backgroundColor: Color(0xFF059669),
                          ),
                        );
                      },
                      icon: const Icon(LucideIcons.download, size: 12),
                      label: Text(tr('Save Offline Invoice (PDF)'), style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  // ---------------------------------------------------------------------------
  // Order fulfilment status
  //   Delivery:    Preparing -> Ready to Deliver -> On the Way -> Arrived (seller, photo proof)
  //                -> Received (buyer confirms)
  //   Self-pickup: Preparing -> Ready for Pickup -> Picked Up (buyer, photo proof)
  // The seller moves the order forward from "My Contract". The buyer confirms
  // the last step from "My Order"; only then is the seller's payment released.
  // ---------------------------------------------------------------------------

  static const List<String> _deliveryFlow = ['Preparing', 'Ready to Deliver', 'On the Way', 'Arrived', 'Received'];
  // Steps that need a camera photo, and steps the buyer does.
  static const List<String> _photoSteps = ['Arrived', 'Picked Up'];
  static const List<String> _buyerSteps = ['Received', 'Picked Up'];
  // Cash orders end with the seller confirming the cash was collected.
  static const String _cashStep = 'Cash Collected';
  static const List<String> _pickupFlow = ['Preparing', 'Ready for Pickup', 'Picked Up'];

  /// Orders whose status is currently being saved (by database id).
  final Set<String> _updatingOrderIds = {};

  bool _isPickupOrder(Map<String, dynamic> ord) => ord['method'] == 'collection';

  bool _isCashOrder(Map<String, dynamic> ord) => ord['paymentOption'] == 'cash';

  List<String> _statusFlow(Map<String, dynamic> ord) {
    final flow = _isPickupOrder(ord) ? _pickupFlow : _deliveryFlow;
    return _isCashOrder(ord) ? [...flow, _cashStep] : flow;
  }

  // The order can move forward: paid online, or paid in cash at the hand-over.
  bool _canProgress(Map<String, dynamic> ord) =>
      !_isCheckoutPending(ord) && (ord['paymentStatus'] == 'paid' || _isCashOrder(ord));

  /// A deal order whose buyer hasn't chosen payment / delivery address yet.
  bool _isCheckoutPending(Map<String, dynamic> ord) => ord['checkoutStatus'] == 'pending';

  /// "Cash on Delivery", "Online (Stripe)", ... for the order cards.
  String _paymentLabel(Map<String, dynamic> ord) {
    if (_isCheckoutPending(ord)) return 'Waiting for buyer to choose';
    if (_isCashOrder(ord)) return _isPickupOrder(ord) ? 'Cash at Pickup' : 'Cash on Delivery';
    return ord['paymentStatus'] == 'paid' ? 'Online (Stripe) • Paid' : 'Online (Stripe) • Unpaid';
  }

  /// True once the order finished its last step: the buyer confirmed
  /// receiving / picking up the goods, and for cash orders the seller also
  /// confirmed collecting the cash.
  bool _isOrderCompleted(Map<String, dynamic> ord) =>
      ord['status'] == 'Delivered' || ord['status'] == _statusFlow(ord).last;

  // ---------------------------------------------------------------------------
  // Buyer cancellation
  //   The buyer can cancel while the order is still "Preparing" (before the
  //   seller packs it), choosing a reason the seller sees. An online payment
  //   is refunded in full through Stripe; marketplace stock goes back on sale.
  // ---------------------------------------------------------------------------

  /// Must match CANCEL_REASONS in backend/src/utils/orderCancel.js.
  static const List<String> _cancelReasons = [
    'Changed my mind',
    'Ordered by mistake',
    'Found a better price elsewhere',
    'Delivery or pickup time does not suit me',
    'Seller is taking too long',
    'Other',
  ];

  /// Orders whose cancellation / refund retry is being sent (by database id).
  final Set<String> _cancellingOrderIds = {};

  bool _isOrderCancelled(Map<String, dynamic> ord) => ord['status'] == 'Cancelled';

  /// Finished one way or another: completed, or cancelled. Shown in History.
  bool _isOrderClosed(Map<String, dynamic> ord) => _isOrderCompleted(ord) || _isOrderCancelled(ord);

  bool _canCancelOrder(Map<String, dynamic> ord) => ord['dbId'] != null && ord['status'] == 'Preparing';

  /// True when cancelling gives money back: the buyer already paid online.
  bool _willBeRefunded(Map<String, dynamic> ord) =>
      !_isCashOrder(ord) && ord['paymentStatus'] == 'paid' && ((ord['amountPaid'] as num?) ?? 0) > 0;

  /// Asks why the buyer is cancelling, explains the refund, then cancels.
  Future<void> _showCancelOrderDialog(Map<String, dynamic> ord, void Function(VoidCallback fn) refresh) async {
    String? reason;
    final noteController = TextEditingController();
    final refund = _willBeRefunded(ord);
    final amount = ((ord['amountPaid'] as num?) ?? 0).toDouble();
    final method = (ord['paymentMethod'] ?? '').toString();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialog) {
          final note = noteController.text.trim();
          final canSubmit = reason != null && (reason != 'Other' || note.isNotEmpty);
          return AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: Text(tr('Cancel this order?'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
            content: SizedBox(
              width: 400,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      trf('{0} • {1} {2} from {3}', [ord['cropName'], ord['quantity'], ord['unit'] ?? 'kg', ord['farmer'] ?? tr('the seller')]),
                      style: const TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                    const SizedBox(height: 12),
                    Text(tr('Why are you cancelling?'), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 4),
                    for (final r in _cancelReasons)
                      InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: () => setDialog(() => reason = r),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 2),
                          child: Row(
                            children: [
                              Icon(
                                reason == r ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                                size: 20,
                                color: reason == r ? const Color(0xFFDC2626) : Colors.grey,
                              ),
                              const SizedBox(width: 10),
                              Expanded(child: Text(tr(r), style: const TextStyle(fontSize: 13))),
                            ],
                          ),
                        ),
                      ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: noteController,
                      maxLength: 300,
                      maxLines: 3,
                      minLines: 2,
                      onChanged: (_) => setDialog(() {}),
                      style: const TextStyle(fontSize: 12),
                      decoration: InputDecoration(
                        hintText: tr(reason == 'Other' ? 'Tell the seller what happened (required)' : 'Anything else the seller should know? (optional)'),
                        hintStyle: const TextStyle(fontSize: 11, color: Colors.grey),
                        isDense: true,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: refund ? const Color(0xFFEFF6FF) : const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: refund ? const Color(0xFFBFDBFE) : const Color(0xFFE2E8F0)),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(refund ? LucideIcons.undo2 : LucideIcons.info, size: 16, color: refund ? const Color(0xFF2563EB) : Colors.grey),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              refund
                                  ? trf('RM {0} will be refunded in full to {1}. It usually appears within 5-10 business days.',
                                      [amount.toStringAsFixed(2), method.isEmpty ? tr('your original payment method') : method])
                                  : tr('You have not paid for this order yet, so nothing will be charged.'),
                              style: TextStyle(fontSize: 11, color: refund ? const Color(0xFF1E40AF) : const Color(0xFF475569)),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: Text(tr('Keep Order')),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFDC2626),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
                onPressed: canSubmit ? () => Navigator.pop(dialogContext, true) : null,
                child: Text(tr('Cancel Order'), style: const TextStyle(fontWeight: FontWeight.bold)),
              ),
            ],
          );
        },
      ),
    );

    final note = noteController.text.trim();
    noteController.dispose();
    if (confirmed != true || reason == null || !mounted) return;
    await _sendCancel(ord, refresh, reason: reason!, note: note);
  }

  /// Sends the cancellation (or, with no [reason], a refund retry).
  Future<void> _sendCancel(Map<String, dynamic> ord, void Function(VoidCallback fn) refresh, {String reason = '', String note = ''}) async {
    final dbId = ord['dbId']?.toString();
    final email = widget.userEmail?.toLowerCase().trim() ?? '';
    if (dbId == null || email.isEmpty || _cancellingOrderIds.contains(dbId)) return;

    refresh(() => _cancellingOrderIds.add(dbId));
    try {
      final updated = await ApiService.cancelOrder(orderId: dbId, email: email, reason: reason, note: note);
      if (!mounted) return;
      _applyOrderUpdate(updated);
      refresh(() {});
      if (updated.isEmpty) return;
      // Show what was cancelled and where the refund stands.
      _showCancellationSummary(_orderToCard(updated), isRetry: reason.isEmpty);
    } catch (e) {
      if (!mounted) return;
      showCenterNotice(context, SnackBar(content: Text(tr(e.toString())), backgroundColor: Colors.red));
      _loadOrders(); // e.g. the seller just packed it: show the latest state
    } finally {
      if (mounted) refresh(() => _cancellingOrderIds.remove(dbId));
    }
  }

  /// Red "Cancel Order" button on an order the buyer can still cancel.
  Widget _buildCancelOrderButton(Map<String, dynamic> ord, void Function(VoidCallback fn) refresh) {
    final busy = _cancellingOrderIds.contains(ord['dbId']?.toString());
    return SizedBox(
      width: double.infinity,
      child: OutlinedButton.icon(
        onPressed: busy ? null : () => _showCancelOrderDialog(ord, refresh),
        icon: busy
            ? const SizedBox(width: 13, height: 13, child: CircularProgressIndicator(strokeWidth: 2))
            : const Icon(LucideIcons.xCircle, size: 14, color: Color(0xFFDC2626)),
        label: Text(
          tr(busy ? 'Cancelling...' : 'Cancel Order'),
          style: const TextStyle(fontSize: 11, color: Color(0xFFDC2626), fontWeight: FontWeight.bold),
        ),
        style: OutlinedButton.styleFrom(
          side: const BorderSide(color: Color(0xFFFCA5A5)),
          backgroundColor: const Color(0xFFFEF2F2),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          padding: const EdgeInsets.symmetric(vertical: 9),
        ),
      ),
    );
  }

  /// [days] working days (Mon-Fri) after [from].
  DateTime _addBusinessDays(DateTime from, int days) {
    var d = from;
    var left = days;
    while (left > 0) {
      d = d.add(const Duration(days: 1));
      if (d.weekday != DateTime.saturday && d.weekday != DateTime.sunday) left--;
    }
    return d;
  }

  String _fmtDate(DateTime d) {
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${d.day} ${months[d.month - 1]} ${d.year}';
  }

  /// One dated step of a cancellation: a dot, a label, and when it happened
  /// (or what is still to come).
  Widget _cancelStep(IconData icon, Color color, String label, String value, {bool last = false}) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Column(
            children: [
              Icon(icon, size: 14, color: color),
              if (!last) Expanded(child: Container(width: 1.5, color: const Color(0xFFFECACA))),
            ],
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: last ? 0 : 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(tr(label), style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: color)),
                  Text(value, style: const TextStyle(fontSize: 10.5, color: Color(0xFF475569))),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Pops up right after cancelling (or retrying a refund): what was
  /// cancelled, and the refund timeline. Can jump to the order in History.
  void _showCancellationSummary(Map<String, dynamic> ord, {bool isRetry = false}) {
    final qty = ord['quantity'];
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            const Icon(LucideIcons.xCircle, color: Color(0xFFDC2626), size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text(tr(isRetry ? 'Refund Update' : 'Order Cancelled'),
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
            ),
          ],
        ),
        content: SizedBox(
          width: 400,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // What was cancelled.
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(trf('ORDER #{0}', [ord['id']]),
                          style: const TextStyle(fontSize: 10, fontFamily: 'monospace', fontWeight: FontWeight.bold, color: Colors.grey)),
                      const SizedBox(height: 4),
                      Text(trf('{0} • {1} {2}', [tr(ord['cropName'] ?? ''), qty, ord['unit'] ?? 'kg']),
                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
                      const SizedBox(height: 2),
                      Text(trf('Seller: {0}', [ord['farmer'] ?? tr('the seller')]), style: const TextStyle(fontSize: 11, color: Color(0xFF059669))),
                      const SizedBox(height: 2),
                      Text(trf('Order total: RM {0}', [((ord['price'] as num?) ?? 0).toDouble().toStringAsFixed(2)]),
                          style: const TextStyle(fontSize: 11, color: Color(0xFF475569))),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                _buildCancelledInfo(ord, isSeller: false),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(dialogContext);
              _openOrderHistory(asSeller: false);
            },
            child: Text(tr('View in History')),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF059669), foregroundColor: Colors.white, elevation: 0),
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(tr('OK')),
          ),
        ],
      ),
    );
  }

  /// Why and when the order was cancelled, and a dated timeline of the
  /// refund: requested, sent by Stripe, and when it should reach the buyer's
  /// account. The buyer gets a Retry Refund button if the refund failed.
  Widget _buildCancelledInfo(Map<String, dynamic> ord, {required bool isSeller, void Function(VoidCallback fn)? refresh}) {
    final at = ord['cancelledAt'] as DateTime?;
    final reason = (ord['cancelReason'] ?? '').toString();
    final note = (ord['cancelNote'] ?? '').toString();
    final refundStatus = (ord['refundStatus'] ?? 'none').toString();
    final refundAmount = ((ord['refundAmount'] as num?) ?? 0).toDouble();
    final paid = ((ord['amountPaid'] as num?) ?? 0).toDouble();
    final amount = (refundAmount > 0 ? refundAmount : paid).toStringAsFixed(2);
    final method = (ord['paymentMethod'] ?? '').toString();
    final paidAt = ord['paidAt'] as DateTime?;
    final requestedAt = (ord['refundRequestedAt'] as DateTime?) ?? at;
    final refundedAt = ord['refundedAt'] as DateTime?;
    final busy = _cancellingOrderIds.contains(ord['dbId']?.toString());
    final hasRefund = refundStatus != 'none';
    // Banks usually show a Stripe refund 5-10 working days after it is sent.
    final DateTime? expectedBy =
        refundStatus == 'failed' ? null : (refundedAt ?? requestedAt) == null ? null : _addBusinessDays(refundedAt ?? requestedAt!, 10);

    const red = Color(0xFFDC2626);
    const green = Color(0xFF059669);
    const blue = Color(0xFF2563EB);
    const amber = Color(0xFFD97706);
    const grey = Color(0xFF94A3B8);

    final sentTo = method.isEmpty ? tr('the original payment method') : method;
    final steps = <(IconData, Color, String, String)>[
      if (paidAt != null && hasRefund)
        (LucideIcons.creditCard, const Color(0xFF475569), 'Paid',
            '${_fmtDateTime(paidAt)} • RM ${paid.toStringAsFixed(2)}${method.isEmpty ? '' : ' • $method'}'),
      (LucideIcons.xCircle, red, 'Order cancelled', at == null ? '-' : _fmtDateTime(at)),
      if (hasRefund) ...[
        (LucideIcons.send, blue, 'Refund requested', requestedAt == null ? '-' : trf('{0} • RM {1}', [_fmtDateTime(requestedAt), amount])),
        switch (refundStatus) {
          'succeeded' => (LucideIcons.checkCircle2, green, isSeller ? 'Refunded to the buyer' : 'Refund sent to you',
              trf('{0} • RM {1} to {2}', [refundedAt == null ? '-' : _fmtDateTime(refundedAt), amount, sentTo])),
          'failed' => (LucideIcons.alertTriangle, amber, 'Refund not completed',
              tr(isSeller ? 'Waiting for the buyer to retry the refund' : 'Tap Retry Refund below, or contact SwkHarvest support')),
          _ => (LucideIcons.clock, blue, 'Refund processing', tr('Waiting for the bank to confirm')),
        },
        if (expectedBy != null && !isSeller)
          (LucideIcons.landmark, refundStatus == 'succeeded' ? green : grey, 'In your account by',
              trf('About {0} (5-10 working days, depending on your bank)', [_fmtDate(expectedBy)])),
      ],
    ];

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF2F2),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFFECACA)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(LucideIcons.xCircle, size: 16, color: Color(0xFFDC2626)),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  tr(isSeller ? 'Cancelled by the buyer' : 'You cancelled this order'),
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF991B1B)),
                ),
              ),
            ],
          ),
          if (reason.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(trf('Reason: {0}', [tr(reason)]), style: const TextStyle(fontSize: 11, color: Color(0xFF7F1D1D))),
          ],
          if (note.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text('"$note"', style: const TextStyle(fontSize: 11, fontStyle: FontStyle.italic, color: Color(0xFF7F1D1D))),
          ],
          const SizedBox(height: 10),
          for (var i = 0; i < steps.length; i++)
            _cancelStep(steps[i].$1, steps[i].$2, steps[i].$3, steps[i].$4, last: i == steps.length - 1),
          if (!hasRefund) ...[
            const SizedBox(height: 6),
            Text(tr('No payment was taken, nothing to refund'), style: const TextStyle(fontSize: 10.5, color: Color(0xFF64748B))),
          ],
          if (!isSeller && refundStatus == 'failed' && refresh != null) ...[
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: busy ? null : () => _sendCancel(ord, refresh),
                icon: const Icon(LucideIcons.refreshCw, size: 13),
                label: Text(tr(busy ? 'Retrying...' : 'Retry Refund'), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
              ),
            ),
          ],
        ],
      ),
    );
  }

  String _fmtDateTime(DateTime d) {
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
    final m = d.minute.toString().padLeft(2, '0');
    return '${d.day} ${months[d.month - 1]} ${d.year} • $h:$m ${d.hour < 12 ? 'AM' : 'PM'}';
  }

  /// When the order reached [status], from its status history (null if not yet).
  DateTime? _statusReachedAt(Map<String, dynamic> ord, String status) {
    for (final h in (ord['statusHistory'] as List? ?? const [])) {
      if (h is Map && h['status'] == status) return h['at'] as DateTime?;
    }
    return null;
  }

  // ---------------------------------------------------------------------------
  // Stripe payment
  //   The buyer pays on Stripe's hosted Checkout page (opened in the browser).
  //   The server marks the order paid once Stripe confirms it; the seller can
  //   only start fulfilling the order after that.
  // ---------------------------------------------------------------------------

  /// Orders whose Stripe payment page is being opened (by database id).
  final Set<String> _payingOrderIds = {};

  /// Applies a fresh copy of an order from the server to every list holding
  /// it, in place, so open pages and unsaved review drafts are kept.
  void _applyOrderUpdate(Map<String, dynamic> updated) {
    if (updated.isEmpty) return;
    final card = _orderToCard(updated);
    setState(() {
      for (final list in [_myOrders, _myContracts]) {
        for (final o in list) {
          if (o['dbId'] != null && o['dbId'] == card['dbId']) o.addAll(card);
        }
      }
    });
  }

  /// Opens Stripe Checkout for an order the user is buying, then waits for the
  /// payment to be confirmed.
  // Pays for an order by its database id (from a chat checkout card): loads
  // the latest orders first, so a just-confirmed checkout is included.
  Future<void> _payOrderById(String orderId) async {
    await _loadOrders();
    if (!mounted) return;
    final ord = _myOrders.where((o) => o['dbId']?.toString() == orderId).firstOrNull;
    if (ord == null) {
      showCenterNotice(context, SnackBar(content: Text(tr('Could not find this order. Open Orders > My Order to pay.')), backgroundColor: Colors.red));
      return;
    }
    if (ord['paymentStatus'] == 'paid') {
      showCenterNotice(context, SnackBar(content: Text(tr('This order is already paid.')), backgroundColor: const Color(0xFF059669)));
      return;
    }
    await _payForOrder(ord);
  }

  Future<void> _payForOrder(Map<String, dynamic> ord) async {
    final dbId = ord['dbId']?.toString();
    final email = widget.userEmail?.toLowerCase().trim() ?? '';
    if (dbId == null || email.isEmpty || ord['paymentStatus'] == 'paid') return;
    if (_payingOrderIds.contains(dbId)) return;

    setState(() => _payingOrderIds.add(dbId));
    String url;
    try {
      url = await ApiService.createCheckoutSession(orderId: dbId, email: email);
    } catch (e) {
      if (!mounted) return;
      setState(() => _payingOrderIds.remove(dbId));
      showCenterNotice(context, SnackBar(content: Text(tr(e.toString())), backgroundColor: Colors.red));
      // e.g. "already paid": refresh so the card shows it.
      try {
        _applyOrderUpdate(await ApiService.verifyPayment(orderId: dbId, email: email));
      } catch (_) {}
      return;
    }
    if (!mounted) return;
    setState(() => _payingOrderIds.remove(dbId));

    Future<bool> openPage() => launchUrl(
          Uri.parse(url),
          mode: kIsWeb ? LaunchMode.platformDefault : LaunchMode.externalApplication,
          webOnlyWindowName: '_blank',
        );

    if (!await openPage()) {
      if (!mounted) return;
      showCenterNotice(context, SnackBar(content: Text(tr('Could not open the Stripe payment page.')), backgroundColor: Colors.red));
      return;
    }
    if (!mounted) return;

    final paid = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _PaymentWaitDialog(
        amount: (ord['price'] as num? ?? 0).toDouble(),
        orderNo: (ord['id'] ?? '').toString(),
        onReopen: openPage,
        checkPaid: () async {
          final updated = await ApiService.verifyPayment(orderId: dbId, email: email);
          if (!mounted) return false;
          _applyOrderUpdate(updated);
          return updated['paymentStatus'] == 'paid';
        },
      ),
    );

    if (!mounted) return;
    showCenterNotice(
      context,
      SnackBar(
        content: Text(tr(paid == true
            ? 'Payment received! The seller can now prepare your order.'
            : 'Payment not completed yet. You can pay any time with Pay Now in My Order.')),
        backgroundColor: paid == true ? const Color(0xFF059669) : const Color(0xFFD97706),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Pay on delivery for the seller (in-app escrow)
  //   After the buyer pays, the seller's share (total minus the service fee)
  //   is HELD by SwkHarvest. It is RELEASED to the seller only when the goods
  //   arrive (delivery) or are picked up (self-pickup). This is an in-app
  //   record: no money is transferred to a bank.
  // ---------------------------------------------------------------------------

  /// 'unpaid', 'held' or 'released' for the seller's share of an order.
  String _sellerPaymentState(Map<String, dynamic> ord) {
    if (_isCashOrder(ord) && ord['paymentStatus'] != 'paid') return 'cash';
    if (ord['paymentStatus'] != 'paid') return 'unpaid';
    if (ord['sellerPayment'] == 'released' || _isOrderCompleted(ord)) return 'released';
    return 'held';
  }

  /// The seller's share of an order in RM (total minus the service fee).
  double _sellerAmountOf(Map<String, dynamic> ord) {
    final saved = (ord['sellerAmount'] as num? ?? 0).toDouble();
    if (saved > 0) return saved;
    final total = (ord['price'] as num? ?? 0).toDouble();
    final fee = (ord['platformFee'] as num? ?? ord['serviceFee'] as num? ?? 0).toDouble();
    return (total - fee).clamp(0, double.infinity).toDouble();
  }

  /// Seller's line on a paid contract: held until delivery, or released.
  Widget _buildSellerPaymentLine(Map<String, dynamic> ord) {
    final amount = _sellerAmountOf(ord);
    final fee = (ord['platformFee'] as num? ?? ord['serviceFee'] as num? ?? 0).toDouble();
    final feeNote = fee > 0 ? trf(' (after RM {0} SwkHarvest escrow fee)', [fee.toStringAsFixed(2)]) : '';
    final released = _sellerPaymentState(ord) == 'released';
    final releasedAt = ord['sellerPaymentReleasedAt'] as DateTime? ?? ord['proofAt'] as DateTime?;
    final color = released ? const Color(0xFF047857) : const Color(0xFFB45309);
    if (_isCashOrder(ord)) {
      return Row(
        children: [
          const Icon(LucideIcons.banknote, size: 13, color: Color(0xFF047857)),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              trf('RM {0} collected by you in cash' '{1}', [amount.toStringAsFixed(2), releasedAt != null ? ' • ${_fmtDateTime(releasedAt)}' : '']),
              style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: Color(0xFF047857)),
            ),
          ),
        ],
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(released ? LucideIcons.wallet : LucideIcons.lock, size: 13, color: color),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            tr(released
                ? trf('RM {0} released to you{1}' '{2}', [amount.toStringAsFixed(2), feeNote, releasedAt != null ? trf(' • {0}', [_fmtDateTime(releasedAt)]) : ''])
                : trf('RM {0}{1} is held until the buyer confirms ' '{2}.', [amount.toStringAsFixed(2), feeNote, _isPickupOrder(ord) ? tr('the pickup') : tr('receiving the order')])),
            style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: color),
          ),
        ),
      ],
    );
  }

  /// Earnings summary at the top of My Contract: money held for orders still
  /// on the way, and money already released after delivery.
  Widget _buildEarningsCard() {
    double held = 0, released = 0, cashDue = 0;
    int heldCount = 0, releasedCount = 0, cashCount = 0;
    for (final o in _myContracts) {
      switch (_sellerPaymentState(o)) {
        case 'cash':
          cashDue += (o['price'] as num? ?? 0).toDouble();
          cashCount++;
        case 'held':
          held += _sellerAmountOf(o);
          heldCount++;
        case 'released':
          released += _sellerAmountOf(o);
          releasedCount++;
      }
    }

    Widget figure(String label, double amount, int count, Color color, IconData icon) => Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(color: const Color(0xFFF8FAFC), borderRadius: BorderRadius.circular(8)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(icon, size: 11, color: color),
                    const SizedBox(width: 4),
                    Text(tr(label), style: const TextStyle(fontSize: 8, fontWeight: FontWeight.bold, color: Color(0xFF94A3B8))),
                  ],
                ),
                const SizedBox(height: 2),
                Text(trf('RM {0}', [amount.toStringAsFixed(2)]), style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: color)),
                Text(trf('{0} order{1}', [count, count == 1 ? '' : 's']), style: const TextStyle(fontSize: 9, color: Colors.grey)),
              ],
            ),
          ),
        );

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFA7F3D0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(LucideIcons.wallet, size: 18, color: Color(0xFF059669)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(tr('My Earnings'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF0F172A))),
              ),
              if (_ordersLoadedAt != null)
                Text(
                  trf('Updated {0}:' '{1}:' '{2}', [_ordersLoadedAt!.hour.toString().padLeft(2, '0'), _ordersLoadedAt!.minute.toString().padLeft(2, '0'), _ordersLoadedAt!.second.toString().padLeft(2, '0')]),
                  style: const TextStyle(fontSize: 9, color: Colors.grey),
                ),
              IconButton(
                tooltip: tr('Refresh'),
                visualDensity: VisualDensity.compact,
                icon: const Icon(LucideIcons.refreshCw, size: 15, color: Color(0xFF059669)),
                onPressed: _loadOrders,
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            tr('Online payments are held by SwkHarvest and released to you when the buyer confirms receiving or picking up the goods. ' 'Cash orders count once you confirm the cash was collected.'),
            style: TextStyle(fontSize: 10, color: Color(0xFF64748B)),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              figure('HELD UNTIL DELIVERY', held, heldCount, const Color(0xFFD97706), LucideIcons.lock),
              const SizedBox(width: 8),
              figure('RELEASED TO YOU', released, releasedCount, const Color(0xFF059669), LucideIcons.checkCircle2),
            ],
          ),
          if (cashCount > 0) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                const Icon(LucideIcons.banknote, size: 13, color: Color(0xFF2563EB)),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    trf('RM {0} to collect in cash • {1} order{2}', [cashDue.toStringAsFixed(2), cashCount, cashCount == 1 ? '' : 's']),
                    style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: Color(0xFF1D4ED8)),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  /// Payment state shown at the top of the order progress box: a Pay Now
  /// button for the buyer, "waiting for payment" for the seller, or the paid
  /// receipt line once Stripe has confirmed it.
  Widget _buildPaymentBanner(Map<String, dynamic> ord, {required bool isSeller}) {
    final amount = (ord['price'] as num? ?? 0).toDouble();

    if (_isCheckoutPending(ord)) {
      final isDelivery = !_isPickupOrder(ord);
      final otherEmail = ((isSeller ? ord['buyerEmail'] : ord['sellerEmail']) ?? '').toString();
      final otherName = ((isSeller ? ord['buyer'] : ord['farmer']) ?? '').toString();
      return Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: const Color(0xFFFFFBEB),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: const Color(0xFFFDE68A)),
        ),
        child: Row(
          children: [
            const Icon(LucideIcons.receipt, size: 16, color: Color(0xFFB45309)),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tr(isSeller ? "Waiting for buyer's checkout" : 'Choose payment in chat'),
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF92400E)),
                  ),
                  Text(
                    tr(isSeller
                        ? (isDelivery
                            ? 'The buyer still has to choose online / cash payment and send the delivery address in the chat.'
                            : 'The buyer still has to choose online / cash payment in the chat.')
                        : (isDelivery
                            ? 'Open the chat with the seller to choose online / cash payment and your delivery address.'
                            : 'Open the chat with the seller to choose online / cash payment.')),
                    style: const TextStyle(fontSize: 9.5, color: Color(0xFFB45309)),
                  ),
                ],
              ),
            ),
            if (otherEmail.isNotEmpty)
              TextButton.icon(
                style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                onPressed: () => _openChatWith(contactEmail: otherEmail, contactName: otherName),
                icon: const Icon(LucideIcons.messageCircle, size: 13, color: Color(0xFFB45309)),
                label: Text(tr('Chat'), style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFFB45309))),
              ),
          ],
        ),
      );
    }

    if (ord['paymentStatus'] == 'paid') {
      final method = (ord['paymentMethod'] ?? '').toString();
      final paidAt = ord['paidAt'] as DateTime?;
      final paidLine = Row(
        children: [
          const Icon(LucideIcons.badgeCheck, size: 14, color: Color(0xFF059669)),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              trf('Paid RM {0}' '{1}' '{2}', [((ord['amountPaid'] as num?) ?? amount).toStringAsFixed(2), method.isNotEmpty ? ' • $method' : '', paidAt != null ? ' • ${_fmtDateTime(paidAt)}' : '']),
              style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: Color(0xFF047857)),
            ),
          ),
        ],
      );
      if (!isSeller) {
        // Reassure the buyer that the money only moves once the goods arrive.
        if (_sellerPaymentState(ord) == 'released') return paidLine;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            paidLine,
            const SizedBox(height: 4),
            Row(
              children: [
                const Icon(LucideIcons.shieldCheck, size: 13, color: Color(0xFF2563EB)),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    trf('Your payment is held by SwkHarvest and released to the seller only after you confirm ' '{0}.', [_isPickupOrder(ord) ? 'the pickup' : 'receiving your order']),
                    style: const TextStyle(fontSize: 10, color: Color(0xFF1D4ED8)),
                  ),
                ),
              ],
            ),
          ],
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [paidLine, const SizedBox(height: 4), _buildSellerPaymentLine(ord)],
      );
    }

    if (_isCashOrder(ord)) {
      final where = _isPickupOrder(ord) ? 'at pickup' : 'on delivery';
      return Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: const Color(0xFFEFF6FF),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: const Color(0xFFBFDBFE)),
        ),
        child: Row(
          children: [
            const Icon(LucideIcons.banknote, size: 16, color: Color(0xFF2563EB)),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    trf('Cash {0}', [_isPickupOrder(ord) ? 'at pickup' : 'on delivery']),
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF1E40AF)),
                  ),
                  Text(
                    tr(isSeller
                        ? trf('Collect RM {0} in cash from the buyer {1}, then confirm it here.', [amount.toStringAsFixed(2), where])
                        : trf('Pay RM {0} in cash to the seller {1}.', [amount.toStringAsFixed(2), where])),
                    style: const TextStyle(fontSize: 9.5, color: Color(0xFF1D4ED8)),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    final isPaying = _payingOrderIds.contains(ord['dbId']?.toString());
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFBEB),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFFDE68A)),
      ),
      child: Row(
        children: [
          const Icon(LucideIcons.creditCard, size: 16, color: Color(0xFFB45309)),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tr(isSeller ? 'Waiting for buyer payment' : 'Payment pending'),
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF92400E)),
                ),
                Text(
                  tr(isSeller
                      ? trf('RM {0} • You can start preparing once it is paid.', [amount.toStringAsFixed(2)])
                      : trf('RM {0} • Pay securely with Stripe to start your order.', [amount.toStringAsFixed(2)])),
                  style: const TextStyle(fontSize: 9.5, color: Color(0xFFB45309)),
                ),
              ],
            ),
          ),
          if (!isSeller) ...[
            const SizedBox(width: 8),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF635BFF), // Stripe purple
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                minimumSize: const Size(0, 34),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                elevation: 0,
              ),
              onPressed: isPaying || ord['dbId'] == null ? null : () => _payForOrder(ord),
              icon: isPaying
                  ? const SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(LucideIcons.lock, size: 12),
              label: Text(tr('Pay Now'), style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
            ),
          ],
        ],
      ),
    );
  }

  /// Whether this side of the order does the next step. Self-pickup
  /// "Picked Up" is confirmed by the buyer; every other step by the seller.
  bool _isMyTurn(Map<String, dynamic> ord, {required bool isSeller}) {
    final flow = _statusFlow(ord);
    final index = flow.indexOf(ord['status']);
    if (index == -1 || index + 1 >= flow.length) return false;
    // Nothing happens before the buyer pays online (cash is paid at the hand-over).
    if (!_canProgress(ord)) return false;
    final buyersTurn = _buyerSteps.contains(flow[index + 1]);
    return buyersTurn ? !isSeller : isSeller;
  }

  /// Moves an order to its next step. The last step opens the camera so a
  /// photo is taken as proof: by the seller on delivery arrival, by the buyer
  /// on self-pickup.
  Future<void> _advanceOrderStatus(Map<String, dynamic> ord) async {
    final dbId = ord['dbId']?.toString();
    final email = widget.userEmail?.toLowerCase().trim() ?? '';
    if (dbId == null || email.isEmpty) return;

    final flow = _statusFlow(ord);
    final index = flow.indexOf(ord['status']);
    if (index == -1 || index + 1 >= flow.length) return;
    final next = flow[index + 1];
    final isFinal = index + 1 == flow.length - 1;
    final needsPhoto = _photoSteps.contains(next);

    // Confirming receipt releases the seller's payment, and confirming cash
    // closes the order, so ask first.
    final cash = _isCashOrder(ord);
    final amount = 'RM ${((ord['price'] as num?) ?? 0).toDouble().toStringAsFixed(2)}';
    final confirmText = switch (next) {
      'Received' => (
          'Confirm you received the order?',
          cash
              ? trf('Only confirm once you have the {0} and have paid {1} in cash to the seller. ' 'The seller will then confirm they collected the cash. This cannot be undone.', [ord['cropName'] ?? tr('produce'), amount])
              : trf('Only confirm once you have the {0} and checked it. ' 'Your payment will then be released to the seller. This cannot be undone.', [ord['cropName'] ?? tr('produce')]),
          cash ? 'Yes, received & paid' : 'Yes, I received it',
        ),
      'Picked Up' when cash => (
          'Confirm pickup and cash payment?',
          trf('Only confirm once you have collected the {0} and paid {1} in cash to the seller. ' 'Next you will take a photo as proof.', [ord['cropName'] ?? tr('produce'), amount]),
          'Yes, picked up & paid',
        ),
      _ when next == _cashStep => (
          'Confirm you collected the cash?',
          trf('Only confirm once the buyer has paid you {0} in cash. This completes the order and cannot be undone.', [amount]),
          'Yes, cash collected',
        ),
      _ => null,
    };
    if (confirmText != null) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(tr(confirmText.$1)),
          content: Text(tr(confirmText.$2)),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('Not yet'))),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF059669), foregroundColor: Colors.white),
              onPressed: () => Navigator.pop(c, true),
              child: Text(tr(confirmText.$3)),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }

    String? proofImage;
    if (needsPhoto) {
      final photo = await _pickListingImage(source: ImageSource.camera, maxWidth: 1024, imageQuality: 70);
      if (photo == null) return; // Camera cancelled: no proof, no status change.
      proofImage = photo.dataUrl;
    }

    setState(() => _updatingOrderIds.add(dbId));
    try {
      final updated = await ApiService.updateOrderStatus(
        orderId: dbId,
        email: email,
        status: next,
        proofImage: proofImage,
      );
      if (!mounted) return;
      setState(() {
        final card = _orderToCard(updated);
        for (final list in [_myContracts, _myOrders]) {
          final i = list.indexWhere((o) => o['dbId']?.toString() == dbId);
          if (i != -1) list[i] = card;
        }
        _updatingOrderIds.remove(dbId);
      });
      showCenterNotice(context, 
        SnackBar(
          content: Text(tr(next == _cashStep
              ? 'Cash payment confirmed. Order completed.'
              : next == 'Received' && cash
                  ? 'Thanks! Order confirmed as received. Waiting for the seller to confirm the cash.'
              : next == 'Received'
              ? 'Thanks! Order confirmed as received. Payment released to the seller.'
              : needsPhoto
                  ? trf('Proof photo saved. Order marked as {0}.', [next])
                  : trf('Order marked as {0}.', [next]))),
          backgroundColor: const Color(0xFF059669),
        ),
      );

      // The order is complete (buyer confirmed the pickup or that the
      // delivery was received): go straight to History to rate the other side.
      if (isFinal) {
        _rememberOrderStatuses();
        if (_myOrders.any((o) => o['dbId']?.toString() == dbId)) {
          _openOrderHistory(asSeller: false, focusId: dbId);
        } else if (_myContracts.any((o) => o['dbId']?.toString() == dbId)) {
          _openOrderHistory(asSeller: true, focusId: dbId);
        }
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _updatingOrderIds.remove(dbId));
      showCenterNotice(context, 
        SnackBar(content: Text(tr(e.toString())), backgroundColor: Colors.red),
      );
    }
  }

  /// Opens a proof photo full size.
  void _showProofImage(BuildContext context, String image, {String? caption}) {
    final provider = _listingImageProvider(image);
    if (provider == null) return;
    showDialog(
      context: context,
      builder: (c) => Dialog(
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            InteractiveViewer(child: Image(image: provider, fit: BoxFit.contain)),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
              child: Row(
                children: [
                  Expanded(child: Text(tr(caption ?? 'Proof photo'), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold))),
                  TextButton(onPressed: () => Navigator.pop(c), child: Text(tr('Close'))),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Status progress shown on order cards: the steps for this order's method,
  /// the proof photo once taken, and (for the seller) the next-step button.
  Widget _buildOrderProgress(Map<String, dynamic> ord, {required bool isSeller}) {
    final flow = _statusFlow(ord);
    final currentIndex = flow.indexOf(ord['status']);
    final completed = _isOrderCompleted(ord);
    final proof = ord['proofImage'] as String?;
    final proofProvider = _listingImageProvider(proof);
    final isUpdating = _updatingOrderIds.contains(ord['dbId']?.toString());
    final next = (currentIndex != -1 && currentIndex + 1 < flow.length) ? flow[currentIndex + 1] : null;
    final nextNeedsPhoto = next != null && _photoSteps.contains(next);
    final isPickup = _isPickupOrder(ord);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                tr(isPickup ? 'SELF-PICKUP PROGRESS' : 'DELIVERY PROGRESS'),
                style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF64748B), letterSpacing: 0.8),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: proofProvider != null ? const Color(0xFFD1FAE5) : const Color(0xFFFEE2E2),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  tr(proofProvider != null ? 'Photo proof attached' : 'No proof yet'),
                  style: TextStyle(
                    fontSize: 8,
                    fontWeight: FontWeight.bold,
                    color: proofProvider != null ? const Color(0xFF065F46) : const Color(0xFF991B1B),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _buildPaymentBanner(ord, isSeller: isSeller),
          const SizedBox(height: 10),
          // Step indicator
          Row(
            children: [
              for (var i = 0; i < flow.length; i++) ...[
                Expanded(
                  child: Column(
                    children: [
                      Container(
                        width: 22,
                        height: 22,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: i <= currentIndex ? const Color(0xFF059669) : Colors.white,
                          border: Border.all(color: i <= currentIndex ? const Color(0xFF059669) : const Color(0xFFCBD5E1)),
                        ),
                        child: Icon(
                          i < currentIndex || (i == currentIndex && completed)
                              ? Icons.check
                              : (i == 0
                                  ? LucideIcons.package
                                  : flow[i] == _cashStep
                                      ? LucideIcons.banknote
                                  : flow[i] == 'Received'
                                      ? LucideIcons.packageCheck
                                      : _photoSteps.contains(flow[i])
                                          ? LucideIcons.camera
                                          : (isPickup ? LucideIcons.store : LucideIcons.truck)),
                          size: 12,
                          color: i <= currentIndex ? Colors.white : const Color(0xFF94A3B8),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        tr(flow[i]),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 9,
                          fontWeight: i == currentIndex ? FontWeight.bold : FontWeight.w500,
                          color: i <= currentIndex ? const Color(0xFF0F172A) : const Color(0xFF94A3B8),
                        ),
                      ),
                    ],
                  ),
                ),
                if (i < flow.length - 1)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: SizedBox(
                      width: 18,
                      child: Divider(thickness: 2, color: i < currentIndex ? const Color(0xFF059669) : const Color(0xFFE2E8F0)),
                    ),
                  ),
              ],
            ],
          ),
          // Owner of a delivery order: where to deliver, with map & directions.
          if (isSeller && !isPickup && !completed) ...[
            const SizedBox(height: 10),
            if ((ord['deliveryAddress'] ?? '').toString().isNotEmpty)
              _buildPickupPointCard(
                title: tr('DELIVER TO'),
                address: ord['deliveryAddress'].toString(),
                lat: ord['deliveryLat'] as double?,
                lng: ord['deliveryLng'] as double?,
                note: trf('Buyer: {0}', [ord['buyer'] ?? tr('Buyer')]),
              )
            else
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFFBEB),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFFFDE68A)),
                ),
                child: Row(
                  children: [
                    const Icon(LucideIcons.mapPin, size: 14, color: Color(0xFFB45309)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        tr('No delivery address yet. Ask the buyer where to deliver.'),
                        style: TextStyle(fontSize: 10, color: Color(0xFF92400E)),
                      ),
                    ),
                    if ((ord['buyerEmail'] ?? '').toString().isNotEmpty)
                      TextButton.icon(
                        style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                        onPressed: () => _openChatWith(
                          contactEmail: ord['buyerEmail'].toString(),
                          contactName: (ord['buyer'] ?? '').toString(),
                          initialMessage: 'Hi, where should I deliver order #${ord['id']} (${ord['cropName']})?',
                        ),
                        icon: const Icon(LucideIcons.messageCircle, size: 13, color: Color(0xFFB45309)),
                        label: Text(tr('Chat'), style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFFB45309))),
                      ),
                  ],
                ),
              ),
          ],
          if (isPickup && !completed && (ord['pickupLocation'] ?? '').toString().isNotEmpty) ...[
            const SizedBox(height: 10),
            _buildPickupPointCard(
              address: ord['pickupLocation'].toString(),
              lat: ord['pickupLat'] as double?,
              lng: ord['pickupLng'] as double?,
            ),
          ],
          // Phone number of the other side, to call on arrival / at pickup.
          if (!completed) ...[
            const SizedBox(height: 10),
            _buildOrderContactCard(ord, isSeller: isSeller, isPickup: isPickup),
          ],
          if (proofProvider != null) ...[
            const SizedBox(height: 10),
            InkWell(
              onTap: () => _showProofImage(
                context,
                proof!,
                caption: trf('{0} proof • {1}', [isPickup ? tr('Pickup') : tr('Arrival'), ord['proofAt'] != null ? _fmtDateTime(ord['proofAt']) : '']),
              ),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image(image: proofProvider, width: 50, height: 50, fit: BoxFit.cover),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tr(isPickup ? 'Pickup proof photo' : 'Arrival proof photo'),
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.black87),
                        ),
                        Text(
                          trf('{0} • Tap to view', [ord['proofAt'] != null ? _fmtDateTime(ord['proofAt']) : '']),
                          style: const TextStyle(fontSize: 9, color: Colors.grey),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (next != null && _canProgress(ord)) ...[
            const SizedBox(height: 10),
            if (_isMyTurn(ord, isSeller: isSeller))
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0F172A),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                    elevation: 0,
                  ),
                  onPressed: isUpdating || ord['dbId'] == null ? null : () => _advanceOrderStatus(ord),
                  icon: isUpdating
                      ? const SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : Icon(
                          next == _cashStep
                              ? LucideIcons.banknote
                              : next == 'Received'
                              ? LucideIcons.packageCheck
                              : nextNeedsPhoto
                                  ? LucideIcons.camera
                                  : (isPickup ? LucideIcons.store : LucideIcons.truck),
                          size: 12),
                  label: Text(
                    tr(next == _cashStep
                        ? 'Confirm Cash Collected'
                        : next == 'Received'
                        ? (_isCashOrder(ord) ? 'Confirm Received & Cash Paid' : 'Confirm Order Received')
                        : !isSeller
                            ? 'I Have Picked Up (Take Photo Proof)'
                            : nextNeedsPhoto
                                ? trf('Mark as {0} (Take Photo Proof)', [next])
                                : trf('Mark as {0}', [next])),
                    style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold),
                  ),
                ),
              )
            else
              Text(
                tr(isSeller
                    ? ord['status'] == 'Arrived'
                        ? (_isCashOrder(ord)
                            ? 'Delivered. Collect the cash, then wait for the buyer to confirm they received the order and paid.'
                            : 'Delivered. Waiting for the buyer to confirm they received the order. Your payment is released once they confirm.')
                        : 'Waiting for the buyer to collect the order. The buyer takes a photo to confirm the pickup.'
                    : ['Received', 'Picked Up'].contains(ord['status'])
                        ? 'Waiting for the seller to confirm they collected your cash payment.'
                    : ord['status'] == 'On the Way'
                        ? 'Your order is on the way. The seller will take a photo as proof when it arrives.'
                        : ord['status'] == 'Ready to Deliver'
                            ? 'Your order is packed and will be sent out soon.'
                            : 'The seller is preparing your order.'),
                style: const TextStyle(fontSize: 10, color: Colors.grey),
              ),
            if (!isSeller && ord['status'] == 'Arrived') ...[
              const SizedBox(height: 6),
              Text(
                tr(_isCashOrder(ord)
                    ? trf('The seller says your order has arrived (see the photo above). Check the produce, pay the seller ' 'RM {0} in cash, then confirm.', [((ord['price'] as num?) ?? 0).toDouble().toStringAsFixed(2)])
                    : 'The seller says your order has arrived (see the photo above). Check the produce, then confirm. '
                        'Your payment stays held until you confirm.'),
                style: const TextStyle(fontSize: 10, color: Colors.grey),
              ),
            ],
            if (!isSeller && ord['status'] == 'Ready for Pickup') ...[
              const SizedBox(height: 6),
              Text(
                tr('Your order is ready. After you collect it, take a photo of the produce to confirm the pickup.'),
                style: TextStyle(fontSize: 10, color: Colors.grey),
              ),
            ],
          ],
        ],
      ),
    );
  }

  /// Collects everything the purchase invoice shows (dialog and PDF) for an
  /// order from "My Order", where the current user is the buyer.
  Map<String, dynamic> _purchaseInvoiceData(Map<String, dynamic> ord) {
    final num qty = ord['quantity'] as num? ?? 0;
    final double total = (ord['price'] as num? ?? 0).toDouble();
    final double fee = (ord['serviceFee'] as num? ?? 0).toDouble();
    final double subtotal = total - fee;
    final double rate = (ord['pricePerUnit'] as num?)?.toDouble() ?? (qty > 0 ? subtotal / qty : 0);
    final String orderNo = (ord['id'] ?? '').toString();
    final String method = ord['method'] == 'delivery'
        ? 'Delivery'
        : ord['method'] == 'collection'
            ? 'Self-collection'
            : 'Delivery';

    return {
      'invoiceNo': 'INV-${orderNo.replaceFirst(RegExp(r'^(ORD|SWK)-'), '')}',
      'orderNo': orderNo,
      'dateIssued': ord['date'] ?? 'Today',
      'status': (ord['status'] ?? 'Preparing').toString(),
      'sellerName': ord['farmer'] ?? 'Seller',
      'sellerEmail': ord['sellerEmail'],
      'buyerName': ord['buyer'] ?? _myName ?? 'You',
      'buyerEmail': ord['buyerEmail'] ?? widget.userEmail,
      'method': method,
      'payment': ord['paymentStatus'] == 'paid'
          ? 'PAID${ord['paidAt'] != null ? ' on ${_fmtDateTime(ord['paidAt'])}' : ''}'
              '${(ord['paymentMethod'] ?? '').toString().isNotEmpty ? ' • ${ord['paymentMethod']}' : ''} (Stripe)'
          : _isCashOrder(ord)
              ? 'CASH ${_isPickupOrder(ord) ? 'at pickup' : 'on delivery'} - not paid yet'
              : 'UNPAID - awaiting payment',
      // Marketplace orders store a free-text delivery address instead of a date.
      'fulfilment': ord['scheduledDate'] != null
          ? '$method on ${ord['scheduledDate']}'
          : ord['method'] == null
              ? 'Deliver to: ${ord['address'] ?? '-'}'
              : (ord['address'] ?? method),
      'item': ord['cropName'] ?? 'Produce',
      'qty': qty == qty.roundToDouble() ? qty.toInt().toString() : qty.toString(),
      'unit': ord['unit'] ?? 'kg',
      'rate': rate,
      'subtotal': subtotal,
      'fee': fee,
      'deliveryFare': ord['deliveryFare'],
      'total': total,
    };
  }

  // One-line summary of a delivery fare for the PDF invoice, e.g.
  // "Van RM 40.00 + 12.4 km (7 km × RM 1) RM 7.00 + Loading help RM 10.00".
  String _fareSummary(Map<String, dynamic> fare) {
    String rm(Object? n) => 'RM ${((n as num?) ?? 0).toDouble().toStringAsFixed(2)}';
    final extraKm = (fare['extraKm'] as num?)?.toInt() ?? 0;
    return [
      '${fare['vehicleLabel']} ${rm(fare['baseFare'])}',
      '${((fare['distanceKm'] as num?) ?? 0).toStringAsFixed(1)} km'
          '${extraKm > 0 ? ' ($extraKm km × RM 1) ${rm(fare['mileageFee'])}' : ' (within 5 km)'}',
      for (final sv in (fare['services'] as List? ?? [])) '${(sv as Map)['label']} ${rm(sv['price'])}',
    ].join(' + ');
  }

  void _showPurchaseInvoiceDialog(BuildContext context, Map<String, dynamic> ord) {
    final inv = _purchaseInvoiceData(ord);
    final double total = inv['total'];
    final double rate = inv['rate'];
    final double subtotal = inv['subtotal'];
    final double fee = inv['fee'];
    final bool isDelivered = _isOrderCompleted(ord);

    Widget label(String text, {Color color = Colors.grey}) =>
        Text(tr(text), style: TextStyle(fontSize: 8, color: color, fontWeight: FontWeight.bold));

    Widget detailRow(String title, String value) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: 90, child: Text(tr(title), style: const TextStyle(fontSize: 9, color: Colors.grey))),
              Expanded(child: Text(tr(value), style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: Color(0xFF0F172A)))),
            ],
          ),
        );

    showDialog(
      context: context,
      builder: (BuildContext dialogContext) {
        return Dialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: Container(
            padding: const EdgeInsets.all(20),
            constraints: const BoxConstraints(maxWidth: 400),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Icon(LucideIcons.sprout, color: Color(0xFF059669), size: 20),
                          SizedBox(width: 6),
                          Text(tr('SwkHarvest'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Color(0xFF059669))),
                        ],
                      ),
                      IconButton(
                        icon: const Icon(Icons.close, size: 18),
                        onPressed: () => Navigator.pop(dialogContext),
                      ),
                    ],
                  ),
                  const Divider(color: Color(0xFFE2E8F0)),
                  const SizedBox(height: 10),
                  Center(
                    child: Text(
                      tr('PURCHASE INVOICE'),
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF1E293B), letterSpacing: 0.8),
                    ),
                  ),
                  const SizedBox(height: 15),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          label('INVOICE NO'),
                          Text(tr(inv['invoiceNo']), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11, fontFamily: 'monospace')),
                          const SizedBox(height: 6),
                          label('ORDER REF'),
                          Text(trf('#{0}', [inv['orderNo']]), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11, fontFamily: 'monospace')),
                        ],
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          label('DATE ISSUED'),
                          Text(tr(inv['dateIssued']), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11)),
                          const SizedBox(height: 6),
                          label('ORDER STATUS'),
                          Container(
                            margin: const EdgeInsets.only(top: 2),
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: isDelivered ? const Color(0xFFECFDF5) : const Color(0xFFFFFBEB),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              tr(inv['status']),
                              style: TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.bold,
                                color: isDelivered ? const Color(0xFF059669) : const Color(0xFFD97706),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 15),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        label('PURCHASED FROM (SELLER)', color: const Color(0xFF059669)),
                        const SizedBox(height: 2),
                        Text(tr(inv['sellerName']), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11)),
                        if (inv['sellerEmail'] != null)
                          Text(tr(inv['sellerEmail']), style: const TextStyle(fontSize: 9, color: Colors.grey)),
                        const Divider(height: 12),
                        label('BILLED TO (YOU)', color: const Color(0xFF1D4ED8)),
                        const SizedBox(height: 2),
                        Text(tr(inv['buyerName']), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11)),
                        if (inv['buyerEmail'] != null)
                          Text(tr(inv['buyerEmail']), style: const TextStyle(fontSize: 9, color: Colors.grey)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  detailRow('Fulfilment', inv['fulfilment']),
                  detailRow('Payment', inv['payment']),
                  const SizedBox(height: 12),
                  label('PURCHASED ITEMS'),
                  const SizedBox(height: 6),
                  Container(
                    decoration: BoxDecoration(
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Column(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                          color: const Color(0xFFF1F5F9),
                          child: Row(
                            children: [
                              Expanded(child: Text(tr('Crop Produce'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 9))),
                              SizedBox(width: 50, child: Text(tr('Qty'), textAlign: TextAlign.right, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 9))),
                              SizedBox(width: 70, child: Text(tr('Rate'), textAlign: TextAlign.right, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 9))),
                              SizedBox(width: 70, child: Text(tr('Subtotal'), textAlign: TextAlign.right, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 9))),
                            ],
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                          child: Row(
                            children: [
                              Expanded(child: Text(tr(inv['item']), style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w500))),
                              SizedBox(width: 50, child: Text(trf('{0} {1}', [inv['qty'], inv['unit']]), textAlign: TextAlign.right, style: const TextStyle(fontSize: 10))),
                              SizedBox(
                                width: 70,
                                child: Text(trf('RM{0}/{1}', [rate.toStringAsFixed(2), inv['unit']]), textAlign: TextAlign.right, style: const TextStyle(fontSize: 10)),
                              ),
                              SizedBox(
                                width: 70,
                                child: Text(trf('RM{0}', [subtotal.toStringAsFixed(2)]), textAlign: TextAlign.right, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
                              ),
                            ],
                          ),
                        ),
                        if (fee > 0)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                            decoration: const BoxDecoration(border: Border(top: BorderSide(color: Color(0xFFE2E8F0)))),
                            child: Column(
                              children: [
                                Row(
                                  children: [
                                    Expanded(child: Text(tr('Logistics & Escrow Fee'), style: TextStyle(fontSize: 10))),
                                    Text(trf('RM{0}', [fee.toStringAsFixed(2)]), style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
                                  ],
                                ),
                                if (inv['deliveryFare'] is Map)
                                  _buildFareBreakdown((inv['deliveryFare'] as Map).cast<String, dynamic>(), fontSize: 9),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 15),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          label('GOVERNMENT TAX'),
                          Text(tr('SST 0% Exempted'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 10, color: Color(0xFF059669))),
                        ],
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          label('TOTAL PAYABLE'),
                          Text(trf('RM {0}', [total.toStringAsFixed(2)]), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Color(0xFF059669))),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF059669),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                        elevation: 0,
                      ),
                      onPressed: () async {
                        try {
                          await _exportPurchaseInvoicePdf(inv);
                        } catch (e) {
                          if (!dialogContext.mounted) return;
                          showCenterNotice(dialogContext, 
                            SnackBar(content: Text(trf('Could not create the PDF invoice: {0}', [e])), backgroundColor: Colors.red),
                          );
                        }
                      },
                      icon: const Icon(LucideIcons.download, size: 12),
                      label: Text(tr('Save Invoice (PDF)'), style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  /// Builds the purchase invoice as a PDF and opens the system print / save sheet.
  Future<void> _exportPurchaseInvoicePdf(Map<String, dynamic> inv) async {
    final double total = inv['total'];
    final double rate = inv['rate'];
    final double subtotal = inv['subtotal'];
    final double fee = inv['fee'];
    const green = PdfColor.fromInt(0xFF059669);
    const grey = PdfColor.fromInt(0xFF64748B);

    pw.Widget small(String text, {PdfColor color = grey}) =>
        pw.Text(text, style: pw.TextStyle(fontSize: 8, color: color, fontWeight: pw.FontWeight.bold));

    final doc = pw.Document();
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (_) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text('SwkHarvest', style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold, color: green)),
            pw.Text('Sarawak local produce sourcing platform', style: const pw.TextStyle(fontSize: 9, color: grey)),
            pw.Divider(),
            pw.SizedBox(height: 8),
            pw.Center(
              child: pw.Text('PURCHASE INVOICE', style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold, letterSpacing: 1)),
            ),
            pw.SizedBox(height: 16),
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    small('INVOICE NO'),
                    pw.Text(inv['invoiceNo'], style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
                    pw.SizedBox(height: 6),
                    small('ORDER REF'),
                    pw.Text('#${inv['orderNo']}', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
                  ],
                ),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    small('DATE ISSUED'),
                    pw.Text(inv['dateIssued'], style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
                    pw.SizedBox(height: 6),
                    small('ORDER STATUS'),
                    pw.Text(inv['status'], style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
                  ],
                ),
              ],
            ),
            pw.SizedBox(height: 16),
            pw.Container(
              padding: const pw.EdgeInsets.all(10),
              decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.grey300), borderRadius: pw.BorderRadius.circular(6)),
              child: pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Expanded(
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        small('PURCHASED FROM (SELLER)', color: green),
                        pw.Text(inv['sellerName'], style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
                        if (inv['sellerEmail'] != null) pw.Text(inv['sellerEmail'], style: const pw.TextStyle(fontSize: 9, color: grey)),
                      ],
                    ),
                  ),
                  pw.Expanded(
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        small('BILLED TO', color: PdfColors.blue800),
                        pw.Text(inv['buyerName'], style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
                        if (inv['buyerEmail'] != null) pw.Text(inv['buyerEmail'], style: const pw.TextStyle(fontSize: 9, color: grey)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            pw.SizedBox(height: 10),
            pw.Text('Fulfilment: ${inv['fulfilment']}', style: const pw.TextStyle(fontSize: 10)),
            pw.Text('Payment: ${inv['payment']}', style: const pw.TextStyle(fontSize: 10)),
            pw.SizedBox(height: 16),
            pw.TableHelper.fromTextArray(
              headers: ['Crop Produce', 'Qty', 'Rate', 'Subtotal'],
              data: [
                [
                  inv['item'],
                  '${inv['qty']} ${inv['unit']}',
                  'RM ${rate.toStringAsFixed(2)} / ${inv['unit']}',
                  'RM ${subtotal.toStringAsFixed(2)}',
                ],
                if (fee > 0)
                  [
                    inv['deliveryFare'] is Map
                        ? 'Logistics & Escrow Fee\n${_fareSummary((inv['deliveryFare'] as Map).cast<String, dynamic>())}'
                        : 'Logistics & Escrow Fee',
                    '',
                    '',
                    'RM ${fee.toStringAsFixed(2)}',
                  ],
              ],
              headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 10),
              headerDecoration: const pw.BoxDecoration(color: PdfColors.grey200),
              cellStyle: const pw.TextStyle(fontSize: 10),
              cellAlignments: {
                0: pw.Alignment.centerLeft,
                1: pw.Alignment.centerRight,
                2: pw.Alignment.centerRight,
                3: pw.Alignment.centerRight,
              },
            ),
            pw.SizedBox(height: 12),
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text('SST 0% Exempted', style: const pw.TextStyle(fontSize: 10, color: grey)),
                pw.Text(
                  'TOTAL PAYABLE: RM ${total.toStringAsFixed(2)}',
                  style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold, color: green),
                ),
              ],
            ),
            pw.Spacer(),
            pw.Divider(),
            pw.Text('Thank you for sourcing through SwkHarvest.', style: const pw.TextStyle(fontSize: 9, color: grey)),
          ],
        ),
      ),
    );

    await Printing.layoutPdf(
      name: '${inv['invoiceNo']}.pdf',
      onLayout: (_) async => doc.save(),
    );
  }

  void _showTransactionHistoryDialog(BuildContext context, Map<String, dynamic> ord, {bool isSeller = true}) {
    showDialog(
      context: context,
      builder: (BuildContext dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final double itemPrice = (ord['price'] as num).toDouble();
            final int qty = (ord['quantity'] as num).toInt();
            final String farmerName = ord['farmer'] ?? 'Ethan (Your Farm)';
            final String buyerName = ord['buyer'] ?? 'Kuching Food Terminal';
            final String orderId = ord['id'] ?? 'SWK-0000';
            final String dateStr = ord['date'] ?? 'Today';
            final bool isDelivered = _isOrderCompleted(ord);
            final bool isPaid = ord['paymentStatus'] == 'paid';
            final bool isCash = _isCashOrder(ord);
            final List<String> flow = _statusFlow(ord);
            final int currentIndex = flow.indexOf(ord['status']);
            final bool isPickup = _isPickupOrder(ord);
            final String? proof = ord['proofImage'] as String?;
            final ImageProvider? proofProvider = _listingImageProvider(proof);

            return Dialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              child: Container(
                padding: const EdgeInsets.all(20),
                constraints: const BoxConstraints(maxWidth: 420),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(6),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFEFF6FF),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: const Icon(LucideIcons.history, color: Color(0xFF2563EB), size: 18),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                tr('Transaction & Payment Tracking'),
                                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Color(0xFF0F172A)),
                              ),
                            ],
                          ),
                          IconButton(
                            icon: const Icon(Icons.close, size: 18),
                            onPressed: () => Navigator.pop(dialogContext),
                          )
                        ],
                      ),
                      const Divider(color: Color(0xFFE2E8F0)),
                      if (_isOrderCancelled(ord)) ...[
                        const SizedBox(height: 6),
                        _buildCancelledInfo(ord, isSeller: isSeller),
                        const SizedBox(height: 10),
                      ],
                      const SizedBox(height: 6),

                      // Order Summary Card
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child: Column(
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(trf('ORDER #{0}', [orderId]), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11, fontFamily: 'monospace', color: Color(0xFF64748B))),
                                Text(trf('RM {0}', [itemPrice.toStringAsFixed(2)]), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: Color(0xFF059669))),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Text(trf('{0} ({1}kg)', [ord['cropName'], qty]), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Color(0xFF0F172A))),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: isDelivered ? const Color(0xFFFEF3C7) : const Color(0xFFDBEAFE),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    tr(!isPaid
                                        ? (isCash ? trf('CASH {0}', [isPickup ? tr('AT PICKUP') : tr('ON DELIVERY')]) : 'AWAITING PAYMENT')
                                        : isDelivered
                                            ? 'COMPLETED'
                                            : 'PAID'),
                                    style: TextStyle(
                                      fontSize: 8,
                                      fontWeight: FontWeight.bold,
                                      color: isDelivered ? const Color(0xFF92400E) : const Color(0xFF1E40AF),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 14),

                      // Status Callout Box - Explaining the payment state
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: isDelivered ? const Color(0xFFFFFBEB) : const Color(0xFFEFF6FF),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: isDelivered ? const Color(0xFFFDE68A) : const Color(0xFFBFDBFE)),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              isDelivered ? LucideIcons.hourglass : LucideIcons.shieldCheck,
                              color: isDelivered ? const Color(0xFFD97706) : const Color(0xFF2563EB),
                              size: 20,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Text(
                                        tr(isCash
                                            ? (isPaid ? 'PAYMENT: PAID IN CASH' : trf('PAYMENT: CASH {0}', [isPickup ? tr('AT PICKUP') : tr('ON DELIVERY')]))
                                            : !isPaid
                                            ? 'PAYMENT: AWAITING BUYER PAYMENT'
                                            : isDelivered
                                                ? 'PAYMENT: RELEASED TO SELLER'
                                                : trf('PAYMENT: HELD UNTIL {0}', [isPickup ? tr('PICKUP') : tr('DELIVERY')])),
                                        style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 9,
                                          color: isDelivered ? const Color(0xFFB45309) : const Color(0xFF1D4ED8),
                                          letterSpacing: 0.3,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    tr(isCash
                                        ? (isPaid
                                            ? trf('Order completed! The buyer paid RM {0} in cash and both sides confirmed.', [itemPrice.toStringAsFixed(2)])
                                            : trf('The buyer pays RM {0} in cash {1}. ' 'The order completes when the buyer confirms receiving the goods and the seller confirms collecting the cash.', [itemPrice.toStringAsFixed(2), isPickup ? tr('at pickup') : tr('on delivery')]))
                                        : isDelivered && isPaid
                                        ? trf('Order completed! The seller\'s share of RM {0} has been released to them.', [_sellerAmountOf(ord).toStringAsFixed(2)])
                                        : !isPaid
                                            ? trf('RM {0} has not been paid yet. The buyer pays securely with Stripe; the order starts once payment is received.', [itemPrice.toStringAsFixed(2)])
                                            : trf('Payment of RM {0} is held by SwkHarvest. The seller receives their share only after the buyer confirms {1}.', [itemPrice.toStringAsFixed(2), isPickup ? tr('the pickup') : tr('receiving the order')])),
                                    style: const TextStyle(fontSize: 10, color: Color(0xFF334155), height: 1.35),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 16),
                      Text(tr('TRANSACTION LEDGER STEPS'), style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF64748B), letterSpacing: 0.5)),
                      const SizedBox(height: 10),

                      // Ledger timeline step 1
                      _buildTimelineItem(
                        title: isCash ? '1. Payment in Cash' : '1. Payment via Stripe',
                        subtitle: isCash
                            ? (isPaid
                                ? trf('RM {0} paid in cash', [((ord['amountPaid'] as num?) ?? itemPrice).toStringAsFixed(2)])
                                : trf('RM {0} to be paid in cash {1}', [itemPrice.toStringAsFixed(2), isPickup ? tr('at pickup') : tr('on delivery')]))
                            : isPaid
                            ? trf('RM {0} paid' '{1}', [((ord['amountPaid'] as num?) ?? itemPrice).toStringAsFixed(2), (ord['paymentMethod'] ?? '').toString().isNotEmpty ? trf(' with {0}', [ord['paymentMethod']]) : ''])
                            : (isSeller ? 'Waiting for the buyer to pay' : 'Pay with Stripe to start your order'),
                        time: isPaid && ord['paidAt'] != null ? _fmtDateTime(ord['paidAt']) : 'Pending',
                        statusText: isPaid ? 'PAID' : 'UNPAID',
                        statusColor: isPaid ? const Color(0xFF059669) : const Color(0xFFD97706),
                        statusBg: isPaid ? const Color(0xFFECFDF5) : const Color(0xFFFFFBEB),
                        icon: isPaid ? LucideIcons.checkCircle2 : LucideIcons.creditCard,
                      ),

                      // Fulfilment steps: one per status, with the time it was
                      // reached and the photo proof on the final step.
                      for (var i = 0; i < flow.length; i++)
                        Builder(builder: (_) {
                          final reachedAt = _statusReachedAt(ord, flow[i]);
                          final done = i < currentIndex || (i == currentIndex && isDelivered);
                          final active = i == currentIndex && !isDelivered;
                          final isFinalStep = i == flow.length - 1;
                          final isPhotoStep = _photoSteps.contains(flow[i]);
                          final subtitle = switch (flow[i]) {
                            'Preparing' => isSeller ? 'Seller is preparing the produce' : trf('Seller ({0}) is preparing your order', [farmerName]),
                            'Ready to Deliver' => 'Produce packed and ready to be sent out',
                            'On the Way' => trf('Seller is delivering to {0}', [ord['deliveryAddress'] ?? tr('the buyer')]),
                            'Ready for Pickup' => trf('Ready for collection at {0}', [(ord['pickupLocation'] ?? '').toString().isNotEmpty ? ord['pickupLocation'] : tr('the farm')]),
                            'Arrived' => trf('Arrived at {0} • seller takes a photo as proof', [ord['deliveryAddress'] ?? tr('the buyer')]),
                            'Cash Collected' => isSeller
                                ? trf('You confirm collecting the cash from {0}', [buyerName])
                                : trf('Seller ({0}) confirms collecting your cash', [farmerName]),
                            'Received' when isCash => isSeller
                                ? trf('Buyer ({0}) confirms receiving the order and paying cash', [buyerName])
                                : 'You confirm receiving the order and paying cash',
                            'Received' => isSeller
                                ? trf('Buyer ({0}) confirms receiving the order • payment released', [buyerName])
                                : 'You confirm receiving the order • payment released to the seller',
                            'Picked Up' => isSeller
                                ? trf('Buyer ({0}) confirms pickup{1} with a photo', [buyerName, isCash ? tr(' and paying cash') : ''])
                                : trf('You confirm the pickup{0} with a photo', [isCash ? tr(' and paying cash') : '']),
                            _ => '',
                          };
                          return _buildTimelineItem(
                            title: trf('{0}. {1}', [i + 2, flow[i]]),
                            subtitle: subtitle,
                            time: reachedAt != null
                                ? _fmtDateTime(reachedAt)
                                : (i == 0 ? dateStr : 'Pending'),
                            statusText: done ? 'COMPLETED' : (active ? 'IN PROGRESS' : 'PENDING'),
                            statusColor: done
                                ? const Color(0xFF059669)
                                : (active ? const Color(0xFF2563EB) : const Color(0xFF94A3B8)),
                            statusBg: done
                                ? const Color(0xFFECFDF5)
                                : (active ? const Color(0xFFEFF6FF) : const Color(0xFFF1F5F9)),
                            icon: done
                                ? LucideIcons.checkCircle2
                                : (isPhotoStep
                                    ? LucideIcons.camera
                                    : flow[i] == _cashStep
                                        ? LucideIcons.banknote
                                        : flow[i] == 'Received'
                                            ? LucideIcons.packageCheck
                                            : (i == 0 ? LucideIcons.package : (isPickup ? LucideIcons.store : LucideIcons.truck))),
                            isLast: isCash && isFinalStep,
                            extra: isPhotoStep && proofProvider != null
                                ? GestureDetector(
                                    onTap: () => _showProofImage(
                                      context,
                                      proof!,
                                      caption: trf('{0} proof • ' '{1}', [isPickup ? tr('Pickup') : tr('Arrival'), ord['proofAt'] != null ? _fmtDateTime(ord['proofAt']) : '']),
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsets.only(top: 6),
                                      child: Row(
                                        children: [
                                          ClipRRect(
                                            borderRadius: BorderRadius.circular(6),
                                            child: Image(image: proofProvider, width: 56, height: 56, fit: BoxFit.cover),
                                          ),
                                          const SizedBox(width: 8),
                                          Text(tr('Photo proof • tap to view'),
                                              style: TextStyle(fontSize: 9, color: Color(0xFF059669), fontWeight: FontWeight.bold)),
                                        ],
                                      ),
                                    ),
                                  )
                                : null,
                          );
                        }),

                      // Seller payment step: held after payment, released on arrival
                      // (cash orders are paid straight to the seller, so no escrow).
                      if (!isCash) Builder(builder: (_) {
                        final state = _sellerPaymentState(ord);
                        final share = _sellerAmountOf(ord);
                        final releasedAt = ord['sellerPaymentReleasedAt'] as DateTime? ?? ord['proofAt'] as DateTime?;
                        return _buildTimelineItem(
                          title: trf('{0}. Payment Released to Seller', [flow.length + 2]),
                          subtitle: switch (state) {
                            'released' => trf('RM {0} released to {1} ' 'after the {2}', [share.toStringAsFixed(2), isSeller ? tr('you') : tr('the seller'), isPickup ? tr('pickup') : tr('delivery')]),
                            'held' => trf('RM {0} held until the buyer confirms {1}', [share.toStringAsFixed(2), isPickup ? tr('the pickup') : tr('receiving the order')]),
                            _ => 'Starts after the buyer pays',
                          },
                          time: state == 'released' && releasedAt != null ? _fmtDateTime(releasedAt) : 'Pending',
                          statusText: switch (state) {
                            'released' => 'RELEASED',
                            'held' => 'HELD',
                            _ => 'PENDING',
                          },
                          statusColor: state == 'released' ? const Color(0xFF059669) : const Color(0xFFD97706),
                          statusBg: state == 'released' ? const Color(0xFFECFDF5) : const Color(0xFFFFFBEB),
                          icon: state == 'released' ? LucideIcons.checkCircle2 : LucideIcons.lock,
                          isLast: true,
                        );
                      }),


                      const SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF0F172A),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            elevation: 0,
                          ),
                          onPressed: () => Navigator.pop(dialogContext),
                          child: Text(tr('Close History'), style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildTimelineItem({
    required String title,
    required String subtitle,
    required String time,
    required String statusText,
    required Color statusColor,
    required Color statusBg,
    required IconData icon,
    bool isLast = false,
    Widget? extra,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Column(
          children: [
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: statusBg,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 14, color: statusColor),
            ),
            if (!isLast)
              Container(
                width: 2,
                height: extra != null ? 90 : 28,
                color: const Color(0xFFE2E8F0),
              ),
          ],
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(tr(title), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Color(0xFF0F172A))),
                      const SizedBox(height: 1),
                      Text(tr(subtitle), style: const TextStyle(fontSize: 9, color: Colors.grey)),
                      Text(tr(time), style: const TextStyle(fontSize: 9, color: Color(0xFF94A3B8))),
                      if (extra != null) extra,
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: statusBg,
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: statusColor.withValues(alpha: 0.3)),
                  ),
                  child: Text(
                    tr(statusText),
                    style: TextStyle(fontSize: 8, fontWeight: FontWeight.bold, color: statusColor),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildProfileScreen() {
    final bool isBusiness = (widget.accountType ?? 'personal') == 'business';
    final String userEmail = widget.userEmail ?? '';
    final String userName = (_myName ?? '').isNotEmpty ? _myName! : (userEmail.isNotEmpty ? userEmail : 'My Account');
    final String userLoc = _myLoc ?? 'Not set - tap to choose';
    final String phone = (_myAccount['phoneNumber'] ?? '').toString();
    final bool verified = _myAccount['verified'] == true;
    final String maskedId = (_myAccount['idNumberMasked'] ?? '').toString();
    final String idLabel = _myAccount['verificationType'] == 'ssm' ? 'SSM Reg.' : 'MyKad';
    final String status = (_myAccount['verificationStatus'] ?? (verified ? 'verified' : 'unverified')).toString();
    final String statusLabel = switch (status) {
      'verified' => 'Verified',
      'pending' when _myAccount['faceVerificationStatus'] == 'checking' => 'Checking your face...',
      'pending' => 'Waiting for admin review',
      'rejected' => 'Verification failed',
      _ => 'Not verified',
    };
    final String credentials = maskedId.isNotEmpty ? '$idLabel $maskedId · $statusLabel' : '-';
    final DateTime? since = DateTime.tryParse((_myAccount['memberSince'] ?? '').toString())?.toLocal();
    const months = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];
    final String memberSince = since == null ? '-' : '${since.day} ${months[since.month - 1]} ${since.year}';
    final addresses = _myAddresses;
    final Map<String, dynamic>? defaultAddress =
        addresses.isEmpty ? null : addresses.firstWhere((a) => a['isDefault'] == true, orElse: () => addresses.first);

    return ListView(
      padding: const EdgeInsets.all(24.0),
      children: [
        Center(
          child: Column(
            children: [
              // Tap to upload / change the profile photo shown in chats.
              GestureDetector(
                onTap: _changeProfilePhoto,
                child: Stack(
                  children: [
                    Builder(builder: (context) {
                      final photo = profilePhotoProvider(_myProfilePhoto);
                      return Container(
                        width: 100,
                        height: 100,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: photo != null
                              ? const Color(0xFFE2E8F0)
                              : avatarColorFor(widget.userEmail ?? userName),
                          border: Border.all(
                            color: isBusiness ? const Color(0xFF2563EB) : const Color(0xFF059669),
                            width: 3,
                          ),
                          image: photo != null ? DecorationImage(image: photo, fit: BoxFit.cover) : null,
                        ),
                        alignment: Alignment.center,
                        child: _isUploadingPhoto
                            ? const CircularProgressIndicator(color: Colors.white)
                            : photo == null
                                ? Text(
                                    tr(initialsOf(userName)),
                                    style: const TextStyle(fontSize: 32, fontWeight: FontWeight.bold, color: Colors.white),
                                  )
                                : null,
                      );
                    }),
                    Positioned(
                      right: 0,
                      bottom: 0,
                      child: Container(
                        padding: const EdgeInsets.all(7),
                        decoration: BoxDecoration(
                          color: const Color(0xFF059669),
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2),
                        ),
                        child: const Icon(LucideIcons.camera, size: 14, color: Colors.white),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              // Tap the name to edit it.
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: _editMyName,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          tr(userName),
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 20, color: Color(0xFF0F172A)),
                        ),
                      ),
                      const SizedBox(width: 6),
                      const Icon(LucideIcons.pencil, size: 15, color: Color(0xFF059669)),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(
                  color: isBusiness ? const Color(0xFFEFF6FF) : const Color(0xFFECFDF5),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: isBusiness ? const Color(0xFFBFDBFE) : const Color(0xFFA7F3D0),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      isBusiness ? LucideIcons.building2 : LucideIcons.sprout,
                      size: 13,
                      color: isBusiness ? const Color(0xFF1D4ED8) : const Color(0xFF059669),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      tr(isBusiness ? 'Business' : 'Personal'),
                      style: TextStyle(
                        color: isBusiness ? const Color(0xFF1D4ED8) : const Color(0xFF059669),
                        fontWeight: FontWeight.bold,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 32),
        Text(
          tr('ACCOUNT SPECIFICATIONS'),
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.grey, letterSpacing: 1.1),
        ),
        const SizedBox(height: 12),
        _buildProfileItem(LucideIcons.mail, 'Email Address', userEmail.isEmpty ? '-' : userEmail),
        _buildProfileItem(
          LucideIcons.phone,
          'Phone Number',
          phone.isEmpty ? 'Add your phone number' : phone,
          onTap: _editMyPhone,
        ),
        _buildProfileItem(LucideIcons.map, 'Home Division', userLoc, onTap: _editMyDivision),
        if (ChatTranslator.available)
          ValueListenableBuilder<String>(
            valueListenable: ChatTranslator.chatLanguage,
            builder: (context, code, _) => _buildProfileItem(
              LucideIcons.languages,
              'Chat language',
              trf('{0} · messages are translated on your phone', [ChatTranslator.choices[code] ?? code]),
              onTap: () => pickChatLanguage(context),
            ),
          ),
        _buildProfileItem(
          isBusiness ? LucideIcons.fileCheck : LucideIcons.shieldCheck,
          isBusiness ? 'Business Registration' : 'Identity',
          status == 'verified' ? credentials : trf('{0} · Tap to verify', [credentials]),
          onTap: _openVerification,
        ),
        if (_myAccount['isAdmin'] == true)
          _buildProfileItem(
            LucideIcons.clipboardCheck,
            'Admin: Review Verifications',
            'Approve or reject MyKad / SSM documents',
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminReviewScreen())),
          ),
        if (_myAccount['isAdmin'] == true)
          _buildProfileItem(
            LucideIcons.users,
            'Admin: Manage Accounts',
            'View, edit, suspend or delete accounts · audit history',
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminAccountsScreen())),
          ),
        _buildProfileItem(LucideIcons.calendar, 'Member Since', memberSince),
        _buildProfileItem(
          LucideIcons.mapPin,
          trf('My Addresses{0}', [addresses.isEmpty ? '' : trf(' ({0})', [addresses.length])]),
          defaultAddress == null
              ? 'Add a delivery address'
              : trf('Default: {0} - {1}', [defaultAddress['label'] ?? tr('Home'), defaultAddress['address']]),
          onTap: _openMyAddresses,
        ),
        const SizedBox(height: 12),
        InkWell(
          onTap: () async {
            await Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => FeedbackDirectoryScreen(
                  viewerEmail: widget.userEmail ?? '',
                  userEmail: widget.userEmail ?? '',
                  userName: userName,
                ),
              ),
            );
            _loadMyRating();
          },
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFF0FDF4),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFBBF7D0)),
            ),
            child: Row(
              children: [
                const Icon(Icons.star, color: Colors.amber, size: 20),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tr(_myRating == null
                            ? 'My Reviews & Feedback'
                            : trf('My Rating: {0} ★  ({1} review{2})', [_myRating!.toStringAsFixed(1), _myRatingCount, _myRatingCount == 1 ? '' : 's'])),
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF166534)),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        tr(_myRating == null
                            ? 'No reviews yet. Trade partners rate you after a completed order.'
                            : 'See reviews you received and gave'),
                        style: const TextStyle(fontSize: 10, color: Color(0xFF15803D)),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.arrow_forward_ios, size: 14, color: Colors.green.shade700),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        _buildProfileItem(
          LucideIcons.lifeBuoy,
          'Help & Support',
          'FAQ and chat with SwkHarvest Support',
          onTap: _openSupport,
        ),
        const SizedBox(height: 12),
        ElevatedButton.icon(
          onPressed: _handleLogout,
          icon: const Icon(LucideIcons.logOut, size: 16, color: Colors.white),
          label: Text(tr('Sign Out'), style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white)),
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.red.shade600,
            padding: const EdgeInsets.symmetric(vertical: 14),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            elevation: 0,
          ),
        ),
      ],
    );
  }

  /// Help & Support (Profile): common questions, and a button that opens an
  /// in-app chat with the SwkHarvest support account (an admin).
  void _openSupport() {
    const faqs = [
      (
        'How do I pay for an order?',
        'Marketplace orders: pay online (card / FPX) at checkout. Chat deals: after the buyer accepts, choose online payment or cash on delivery / pickup in the chat.'
      ),
      (
        'Is my online payment safe?',
        'Yes. SwkHarvest holds the money and only releases it to the seller after you confirm receiving or picking up the goods.'
      ),
      (
        'Why do I need to verify my account?',
        'Verification (MyKad or SSM) keeps the marketplace safe. You need it to post listings and requests, and to make deals.'
      ),
      (
        'How do I make a deal in chat?',
        'Open a chat with the seller or buyer and send a deal proposal. When the other side accepts, the order appears in Orders.'
      ),
      (
        'I have a problem with an order. What should I do?',
        'First chat with the other side from the order card. If it is still not solved, chat with SwkHarvest Support below.'
      ),
    ];
    final isAdmin = _myAccount['isAdmin'] == true;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (sheetContext) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(sheetContext).size.height * 0.85),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
            children: [
              Row(
                children: [
                  const Icon(LucideIcons.lifeBuoy, color: Color(0xFF059669), size: 22),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(tr('Help & Support'),
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
                  ),
                  IconButton(onPressed: () => Navigator.pop(sheetContext), icon: const Icon(Icons.close, size: 20)),
                ],
              ),
              const SizedBox(height: 4),
              Text(tr('FREQUENTLY ASKED QUESTIONS'),
                  style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.grey, letterSpacing: 1.1)),
              const SizedBox(height: 6),
              for (final (q, a) in faqs)
                Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Theme(
                    data: Theme.of(sheetContext).copyWith(dividerColor: Colors.transparent),
                    child: ExpansionTile(
                      tilePadding: const EdgeInsets.symmetric(horizontal: 12),
                      childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                      expandedAlignment: Alignment.centerLeft,
                      title: Text(tr(q), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
                      children: [Text(tr(a), style: const TextStyle(fontSize: 11.5, color: Color(0xFF475569), height: 1.4))],
                    ),
                  ),
                ),
              const SizedBox(height: 8),
              if (isAdmin)
                Text(
                  tr('You are the support account: users who tap "Chat with Support" will message you in Messages.'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 11, color: Colors.grey),
                )
              else ...[
                Text(tr('Still need help?'),
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
                const SizedBox(height: 8),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF059669),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    elevation: 0,
                  ),
                  onPressed: () async {
                    Navigator.pop(sheetContext);
                    try {
                      final support = await ApiService.getSupportContact();
                      if (!mounted) return;
                      if (support.email.isEmpty) throw Exception('Support is not available right now');
                      _openChatWith(contactEmail: support.email, contactName: tr('SwkHarvest Support'), support: true);
                    } catch (e) {
                      if (!mounted) return;
                      showCenterNotice(
                        context,
                        SnackBar(content: Text(tr(e.toString().replaceFirst('Exception: ', ''))), backgroundColor: Colors.red),
                      );
                    }
                  },
                  icon: const Icon(LucideIcons.headphones, size: 16),
                  label: Text(tr('Chat with Support'), style: const TextStyle(fontWeight: FontWeight.bold)),
                ),
                const SizedBox(height: 6),
                Text(
                  tr('Our team replies in Messages, usually within 1 working day.'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 10.5, color: Colors.grey),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildProfileItem(IconData icon, String title, String value, {VoidCallback? onTap}) {
    final card = Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        children: [
          Icon(icon, color: const Color(0xFF059669), size: 18),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tr(title),
                  style: const TextStyle(fontSize: 10, color: Colors.grey, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 2),
                Text(
                  tr(value),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                ),
              ],
            ),
          ),
          if (onTap != null) const Icon(LucideIcons.chevronRight, size: 16, color: Color(0xFF94A3B8)),
        ],
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: onTap == null
          ? card
          : InkWell(borderRadius: BorderRadius.circular(12), onTap: onTap, child: card),
    );
  }

  /// Small green "Verified" mark shown after a seller's / poster's name
  /// (requirements Part D 5.6).
  Widget _verifiedTick() => Padding(
        padding: EdgeInsets.only(left: 4),
        child: Tooltip(
          message: tr('Verified with MyKad / SSM'),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(LucideIcons.badgeCheck, size: 13, color: Color(0xFF059669)),
              SizedBox(width: 2),
              Text(tr('Verified'), style: TextStyle(color: Color(0xFF059669), fontSize: 10, fontWeight: FontWeight.bold)),
            ],
          ),
        ),
      );

  /// Profile > Verification: status, and rescan when not verified.
  Future<void> _openVerification() async {
    if (_myAccount.isEmpty) return;
    final updated = await Navigator.push<Map<String, dynamic>>(
      context,
      MaterialPageRoute(builder: (_) => VerificationScreen(account: _myAccount)),
    );
    if (updated != null && updated.isNotEmpty && mounted) setState(() => _myAccount = updated);
  }

  Future<void> _handleLogout() async {
    // Stop pushes first: removing this device needs the login token.
    await PushService.stop();
    await Session.end(); // forget "Keep me logged in"
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (context) => const LoginScreen()),
      (Route<dynamic> route) => false,
    );
  }
}

/// Shown while the buyer pays on the Stripe page: checks the payment every few
/// seconds and closes with `true` once it is confirmed, or `false` if the
/// buyer chooses to pay later.
class _PaymentWaitDialog extends StatefulWidget {
  const _PaymentWaitDialog({
    required this.amount,
    required this.orderNo,
    required this.checkPaid,
    required this.onReopen,
  });

  final double amount;
  final String orderNo;
  final Future<bool> Function() checkPaid;
  final Future<bool> Function() onReopen;

  @override
  State<_PaymentWaitDialog> createState() => _PaymentWaitDialogState();
}

class _PaymentWaitDialogState extends State<_PaymentWaitDialog> {
  static const _title = 'Complete your payment';
  static const _waitingText = 'Waiting for payment...';
  static const _notYetText = 'Not paid yet - still waiting...';
  static const _checkLabel = "I've paid - check now";
  static const _laterLabel = 'Pay later';
  static const _reopenLabel = 'Open payment page again';

  Timer? _timer;
  bool _checking = false;
  bool _notYet = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 4), (_) => _check());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _check({bool manual = false}) async {
    if (_checking) return;
    setState(() => _checking = true);
    bool paid = false;
    try {
      paid = await widget.checkPaid();
    } catch (_) {
      // Network hiccup: try again on the next tick.
    }
    if (!mounted) return;
    if (paid) {
      Navigator.pop(context, true);
      return;
    }
    setState(() {
      _checking = false;
      if (manual) _notYet = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Container(
        constraints: const BoxConstraints(maxWidth: 360),
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Icon(LucideIcons.creditCard, size: 36, color: Color(0xFF635BFF)),
            const SizedBox(height: 10),
            Text(
              tr(_title),
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Color(0xFF0F172A)),
            ),
            const SizedBox(height: 6),
            Text(
              trf('Pay RM {0} for order #{1} on the Stripe page that just opened. ' 'This screen updates automatically once the payment goes through.', [widget.amount.toStringAsFixed(2), widget.orderNo]),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12, color: Color(0xFF475569), height: 1.4),
            ),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF635BFF))),
                const SizedBox(width: 8),
                Text(
                  tr(_notYet ? _notYetText : _waitingText),
                  style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                ),
              ],
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF059669),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                elevation: 0,
              ),
              onPressed: _checking ? null : () => _check(manual: true),
              child: Text(tr(_checkLabel), style: const TextStyle(fontWeight: FontWeight.bold)),
            ),
            const SizedBox(height: 6),
            TextButton(
              onPressed: () => widget.onReopen(),
              child: Text(tr(_reopenLabel), style: const TextStyle(fontSize: 12)),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(tr(_laterLabel), style: const TextStyle(fontSize: 12, color: Colors.grey)),
            ),
          ],
        ),
      ),
    );
  }
}

/// Wraps a scrolling list (that uses [controller]) with a small round
/// "Back to top" button in the bottom-right corner. The button appears after
/// scrolling down about a screen and scrolls smoothly back up when tapped.
/// Change [resetKey] when the list is swapped for another (e.g. a new tab) to
/// hide the button again, since the new list starts at the top.
/// [BackToTopButton.builder] creates (and disposes) the controller itself.
class BackToTopButton extends StatefulWidget {
  const BackToTopButton({super.key, required ScrollController this.controller, required Widget this.child, this.resetKey})
      : builder = null;

  const BackToTopButton.builder({super.key, required Widget Function(ScrollController controller) this.builder, this.resetKey})
      : controller = null,
        child = null;

  final ScrollController? controller;
  final Widget? child;
  final Widget Function(ScrollController controller)? builder;
  final Object? resetKey;

  @override
  State<BackToTopButton> createState() => _BackToTopButtonState();
}

class _BackToTopButtonState extends State<BackToTopButton> {
  bool _show = false;
  ScrollController? _own; // only for BackToTopButton.builder

  ScrollController get _controller => widget.controller ?? (_own ??= ScrollController());

  @override
  void dispose() {
    _own?.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(BackToTopButton old) {
    super.didUpdateWidget(old);
    if (old.resetKey != widget.resetKey) _show = false;
  }

  bool _onScroll(ScrollUpdateNotification n) {
    // Only the list itself, not horizontal strips or lists nested inside it.
    if (n.depth == 0 && n.metrics.axis == Axis.vertical) {
      final show = n.metrics.pixels > 600;
      if (show != _show) setState(() => _show = show);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        NotificationListener<ScrollUpdateNotification>(
          onNotification: _onScroll,
          child: widget.child ?? widget.builder!(_controller),
        ),
        Positioned(
          right: 16,
          bottom: 16,
          child: AnimatedScale(
            scale: _show ? 1 : 0,
            duration: const Duration(milliseconds: 180),
            child: FloatingActionButton.small(
              heroTag: null,
              tooltip: tr('Back to top'),
              backgroundColor: const Color(0xFF059669),
              foregroundColor: Colors.white,
              onPressed: () {
                if (!_controller.hasClients) return;
                _controller.animateTo(0, duration: const Duration(milliseconds: 400), curve: Curves.easeOutCubic);
              },
              child: const Icon(LucideIcons.arrowUp, size: 20),
            ),
          ),
        ),
      ],
    );
  }
}
