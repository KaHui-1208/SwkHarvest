import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:url_launcher/url_launcher.dart';
import 'chat_screen.dart';
import 'location_picker_screen.dart';
import 'login_screen.dart';
import 'notification_screen.dart';
import 'services/api_service.dart';
import 'user_profile_screen.dart';
import 'widgets/center_notice.dart';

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
  int _bottomNavIndex = 0; // 0: Crops, 1: Orders, 2: Messages
  bool _showNotifications = false;

  // Section tabs for Farmers
  int _farmerSubsectionIndex = 0; // 0: My Harvest Listings, 1: Browse Crops, 2: Sourcing Requests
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

  // Buyer search and filter parameters for Marketplace Browse Crops
  String _searchQuery = '';
  String _selectedCategory = 'All';
  String _selectedLocation = 'All Locations';
  String _selectedTag = 'All';
  String _selectedRatingSort = 'Default'; // 'Default', 'highest', 'lowest'

  // Sourcing requests (buyer demands) loaded from the backend database;
  // expired requests are filtered out by the server.
  List<Map<String, dynamic>> _buyerRequests = [];
  bool _isLoadingRequests = true;
  String? _requestsError;

  final List<Map<String, dynamic>> _notifications = [
    {
      'id': 'fn-1',
      'title': 'Sourcing Interest Confirmed',
      'message': 'Kuching Food Terminal has expressed interest in your Bario Red Rice list.',
      'time': 'Just now',
      'isRead': false,
      'type': 'order'
    },
    {
      'id': 'fn-2',
      'title': 'Market demand is high',
      'message': 'Miri distributors are actively purchasing pesticide-free local tubers. Check current rates!',
      'time': '2 hours ago',
      'isRead': false,
      'type': 'info'
    },
    {
      'id': 'fn-4',
      'title': 'Governor Link Hub Secure',
      'message': 'Your MyKAD verification link is active with Sarawak Digital Identity ledger.',
      'time': '1 day ago',
      'isRead': true,
      'type': 'success'
    },
    {
      'id': 'fn-5',
      'title': 'Portal Account Verified',
      'message': 'Welcome to Sarawak Direct Harvest. Secure trading controls initialized.',
      'time': '2 days ago',
      'isRead': true,
      'type': 'success'
    }
  ];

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
        const SnackBar(content: Text('Profile photo updated'), backgroundColor: Color(0xFF059669)),
      );
    } catch (e) {
      if (!mounted) return;
      showCenterNotice(context, 
        SnackBar(content: Text(e.toString()), backgroundColor: Colors.red),
      );
    } finally {
      if (mounted) setState(() => _isUploadingPhoto = false);
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadMyListings();
    _loadMyProfilePhoto();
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
        const SnackBar(content: Text('⚠️ Please write some feedback before submitting.')),
      );
      return;
    }
    final dbId = ord['dbId']?.toString();
    final email = widget.userEmail?.toLowerCase().trim() ?? '';
    if (dbId == null || email.isEmpty) {
      showCenterNotice(context, 
        const SnackBar(content: Text('This order cannot be reviewed.'), backgroundColor: Colors.red),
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
        const SnackBar(content: Text('⭐ Rating & feedback saved. Thank you!'), backgroundColor: Color(0xFF059669)),
      );
    } catch (e) {
      if (!mounted) return;
      refresh(() => ord.remove('reviewSubmitting'));
      showCenterNotice(context, 
        SnackBar(content: Text(e.toString()), backgroundColor: Colors.red),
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
    if (state == AppLifecycleState.resumed && mounted && _bottomNavIndex == 1 && !_isHistoryOpen) {
      _loadOrders();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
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
          ? 'Deliver to: ${o['deliveryAddress']}'
          : (o['pickupLocation'] ?? '').toString().isNotEmpty
              ? 'Self-pickup at: ${o['pickupLocation']}'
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
      'paidAt': DateTime.tryParse(o['paidAt']?.toString() ?? '')?.toLocal(),
      'amountPaid': (o['amountPaid'] as num? ?? 0).toDouble(),
      'paymentMethod': (o['paymentMethod'] ?? '').toString(),
      // In-app escrow of the seller's share: held after payment, released
      // when the buyer confirms receiving / picking up the goods.
      'sellerPayment': (o['sellerPayment'] ?? 'none').toString(),
      'sellerAmount': (o['sellerAmount'] as num? ?? 0).toDouble(),
      'sellerPaymentReleasedAt': DateTime.tryParse(o['sellerPaymentReleasedAt']?.toString() ?? '')?.toLocal(),
      // Reviews: sellerRating = the buyer's rating of the seller, buyerRating =
      // the seller's rating of the buyer.
      'sellerRating': (o['sellerRating'] as num?)?.toInt(),
      'sellerFeedback': o['sellerFeedback'] ?? '',
      'buyerRating': (o['buyerRating'] as num?)?.toInt(),
      'buyerFeedback': o['buyerFeedback'] ?? '',
      'proofAt': DateTime.tryParse(o['proofAt']?.toString() ?? '')?.toLocal(),
      'sellerEmail': o['sellerEmail'],
      'buyerEmail': o['buyerEmail'],
      'scheduledDate': date == null ? null : fmt(date),
    };
  }

  // Loads every live sourcing request from the backend database.
  Future<void> _loadRequests() async {
    setState(() {
      _isLoadingRequests = true;
      _requestsError = null;
    });

    try {
      final requests = await ApiService.getRequests();
      if (!mounted) return;
      setState(() {
        _buyerRequests = requests;
        _isLoadingRequests = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _requestsError = e.toString();
        _isLoadingRequests = false;
      });
    }
  }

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
    if (diff.inHours < 1) return '${diff.inMinutes}m ago';
    if (diff.inDays < 1) return '${diff.inHours}h ago';
    return diff.inDays == 1 ? 'Yesterday' : '${diff.inDays} days ago';
  }

  /// "Expires in 5 days", "Expires in 3h" - time left before the request's
  /// time limit runs out.
  String _requestExpiresLabel(Map<String, dynamic> req) {
    final expires = DateTime.tryParse(req['expiresAt']?.toString() ?? '');
    if (expires == null) return '';
    final left = expires.toLocal().difference(DateTime.now());
    if (left.isNegative) return 'Expired';
    if (left.inHours < 1) return 'Expires in ${left.inMinutes}m';
    if (left.inDays < 1) return 'Expires in ${left.inHours}h';
    return left.inDays == 1 ? 'Expires in 1 day' : 'Expires in ${left.inDays} days';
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
        const SnackBar(content: Text('Sourcing request deleted.')),
      );
    } catch (e) {
      if (!mounted) return;
      showCenterNotice(context, 
        SnackBar(content: Text(e.toString()), backgroundColor: Colors.red),
      );
    }
  }

  // Loads this farmer's harvest listings from the backend database.
  Future<void> _loadMyListings() async {
    final email = widget.userEmail;
    if (email == null || email.isEmpty) {
      setState(() => _isLoadingMyListings = false);
      return;
    }

    setState(() {
      _isLoadingMyListings = true;
      _myListingsError = null;
    });

    try {
      final listings = await ApiService.getMyListings(email);
      if (!mounted) return;
      setState(() {
        _myListings = listings;
        _isLoadingMyListings = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _myListingsError = e.toString();
        _isLoadingMyListings = false;
      });
    }
  }

  // Loads every farmer's published listings (Browse Crops marketplace) from
  // the backend database — the current farmer's own posts are included.
  Future<void> _loadMarketplaceListings() async {
    setState(() {
      _isLoadingMarketplace = true;
      _marketplaceError = null;
    });

    try {
      final listings = await ApiService.getAllListings();
      if (!mounted) return;
      setState(() {
        _marketplaceListings = listings;
        _isLoadingMarketplace = false;
      });
    } catch (e) {
      if (!mounted) return;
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
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 16, 16, 4),
              child: Text('Crop Display Image', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
            ),
            ListTile(
              leading: const Icon(LucideIcons.camera, color: Color(0xFF059669)),
              title: const Text('Take Photo'),
              subtitle: const Text('Use the camera', style: TextStyle(fontSize: 11)),
              onTap: () => Navigator.pop(c, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(LucideIcons.image, color: Color(0xFF059669)),
              title: const Text('Choose from Gallery'),
              subtitle: const Text('Pick a photo already on your device', style: TextStyle(fontSize: 11)),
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
            const SnackBar(
              content: Text('Image is too large. Please choose one under 7 MB.'),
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
            content: Text('Could not open the photo picker: $e'),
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
  ImageProvider? _listingImageProvider(String? value) {
    if (value == null || value.isEmpty) return null;
    if (value.startsWith('data:')) {
      final comma = value.indexOf(',');
      final base64Part = comma != -1 ? value.substring(comma + 1) : value;
      try {
        return MemoryImage(base64Decode(base64Part));
      } catch (_) {
        return null;
      }
    }
    return NetworkImage(value);
  }

  /// Confirms with the farmer, then deletes a harvest listing from the
  /// backend database and removes it from the on-screen list.
  Future<void> _confirmDeleteListing(Map<String, dynamic> crop) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: const Text('Delete Listing?', style: TextStyle(fontWeight: FontWeight.bold)),
        content: Text('This will permanently remove "${crop['name']}" from your harvest listings.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel', style: TextStyle(color: Color(0xFF64748B))),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete', style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    final id = crop['id']?.toString();
    final email = widget.userEmail;
    if (id == null || email == null || email.isEmpty) {
      showCenterNotice(context, 
        const SnackBar(
          content: Text('Could not identify this listing. Please refresh and try again.'),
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
          content: Text('"${crop['name']}" listing deleted.'),
          backgroundColor: Colors.red,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      showCenterNotice(context, 
        SnackBar(
          content: Text(e is ApiException ? e.message : 'Failed to delete listing. Please try again.'),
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
              'SwkHarvest',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                color: const Color(0xFF0F172A),
                fontSize: 18,
              ),
            ),
          ],
        ),
        actions: [
          Stack(
            alignment: Alignment.center,
            children: [
              IconButton(
                icon: const Icon(LucideIcons.bell, size: 18, color: Colors.grey),
                onPressed: () {
                  setState(() {
                    _showNotifications = !_showNotifications;
                  });
                },
                tooltip: 'Notifications',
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
                      _notifications.where((n) => n['isRead'] == false).length.toString(),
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
          IconButton(
            icon: const Icon(LucideIcons.logOut, size: 18, color: Colors.grey),
            onPressed: _handleLogout,
            tooltip: 'Sign Out',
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
        items: const [
          BottomNavigationBarItem(
            icon: Icon(LucideIcons.sprout),
            label: 'Marketplace',
          ),
          BottomNavigationBarItem(
            icon: Icon(LucideIcons.shoppingBag),
            label: 'Orders',
          ),
          BottomNavigationBarItem(
            icon: Icon(LucideIcons.messageSquare),
            label: 'Messages',
          ),
          BottomNavigationBarItem(
            icon: Icon(LucideIcons.user),
            label: 'Profile',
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
                          currentUserName: widget.userName,
                        )
                      : _buildProfileScreen(),
          if (_showNotifications) ...[
            GestureDetector(
              onTap: () => setState(() => _showNotifications = false),
              child: Container(
                color: Colors.black.withOpacity(0.35),
              ),
            ),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: NotificationScreen(
                notifications: _notifications,
                onMarkAllRead: () {
                  setState(() {
                    for (var n in _notifications) {
                      n['isRead'] = true;
                    }
                  });
                },
                onMarkAsRead: (id) {
                  setState(() {
                    final idx = _notifications.indexWhere((n) => n['id'] == id);
                    if (idx != -1) {
                      _notifications[idx]['isRead'] = true;
                    }
                  });
                },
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

  Widget _buildFarmerMyCrops() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          color: Colors.white,
          child: Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: () => setState(() => _farmerSubsectionIndex = 0),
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
                      'My Listings',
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
                          'Browse Crops',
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
                  onTap: () => setState(() => _farmerSubsectionIndex = 2),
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
                          'Requests',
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
                            '${_buyerRequests.length}',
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
        ),
        Expanded(
          child: _farmerSubsectionIndex == 0
              ? _buildFarmerCropsList()
              : _farmerSubsectionIndex == 1
                  ? _buildMarketplaceBrowseCrops()
                  : _buildBuyerRequestsSection(isFarmerView: true),
        ),
      ],
    );
  }

  Widget _buildMarketplaceBrowseCrops() {
    final List<String> allTags = ['All'];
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

    final List<String> divisions = [
      'All Locations',
      'Kuching',
      'Samarahan',
      'Serian',
      'Sri Aman',
      'Betong',
      'Sarikei',
      'Sibu',
      'Mukah',
      'Kapit',
      'Bintulu',
      'Miri',
      'Limbang'
    ];

    final List<String> categories = ['All', 'Grains', 'Spices', 'Vegetables', 'Fruits', 'Other'];

    final filteredCrops = _marketplaceListings.where((crop) {
      final mq = _searchQuery.toLowerCase();
      final pTags = crop['tags'] is List ? (crop['tags'] as List).map((t) => t.toString().toLowerCase()).toList() : <String>[];
      
      final matchesSearch = mq.isEmpty ||
          crop['name'].toString().toLowerCase().contains(mq) ||
          crop['farmer'].toString().toLowerCase().contains(mq) ||
          pTags.any((t) => t.contains(mq));

      final matchesCategory = _selectedCategory == 'All' ||
          (crop['category'] != null && crop['category'].toString().toLowerCase() == _selectedCategory.toLowerCase());

      final matchesLocation = _selectedLocation == 'All Locations' ||
          (crop['location'] != null && crop['location'].toString().toLowerCase().contains(_selectedLocation.toLowerCase()));

      final matchesTag = _selectedTag == 'All' ||
          pTags.any((t) => t == _selectedTag.toLowerCase());

      final double cropRating = (crop['rating'] as num?)?.toDouble() ?? 0.0;
      bool matchesRating = true;
      if (_selectedRatingSort == '4.9+') {
        matchesRating = cropRating >= 4.9;
      } else if (_selectedRatingSort == '4.5+') {
        matchesRating = cropRating >= 4.5;
      } else if (_selectedRatingSort == '4.0+') {
        matchesRating = cropRating >= 4.0;
      } else if (_selectedRatingSort == '<3.0') {
        matchesRating = cropRating < 3.0;
      }

      return matchesSearch && matchesCategory && matchesLocation && matchesTag && matchesRating;
    }).toList();

    if (_selectedRatingSort == 'highest' || _selectedRatingSort == '4.9+' || _selectedRatingSort == '4.5+' || _selectedRatingSort == '4.0+') {
      filteredCrops.sort((a, b) {
        final double rA = (a['rating'] as num?)?.toDouble() ?? 0.0;
        final double rB = (b['rating'] as num?)?.toDouble() ?? 0.0;
        return rB.compareTo(rA);
      });
    } else if (_selectedRatingSort == 'lowest' || _selectedRatingSort == '<3.0') {
      filteredCrops.sort((a, b) {
        final double rA = (a['rating'] as num?)?.toDouble() ?? 0.0;
        final double rB = (b['rating'] as num?)?.toDouble() ?? 0.0;
        return rA.compareTo(rB);
      });
    }

    return Column(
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
            children: const [
              Text(
                'Sarawak Agro Marketplace',
                style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
              ),
              SizedBox(height: 4),
              Text(
                'Browse & source crops across Sarawak divisions, check market rates, and connect with fellow growers.',
                style: TextStyle(color: Colors.white70, fontSize: 11),
              ),
            ],
          ),
        ),

        Container(
          color: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      onChanged: (val) => setState(() => _searchQuery = val),
                      decoration: InputDecoration(
                        prefixIcon: const Icon(LucideIcons.search, size: 18, color: Color(0xFF64748B)),
                        suffixIcon: _searchQuery.isNotEmpty
                            ? IconButton(
                                icon: const Icon(LucideIcons.x, size: 16),
                                onPressed: () => setState(() {
                                  _searchQuery = '';
                                }),
                              )
                            : null,
                        hintText: 'Search crop names, farmer, tags...',
                        hintStyle: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
                        filled: true,
                        fillColor: const Color(0xFFF8FAFC),
                        contentPadding: const EdgeInsets.symmetric(vertical: 8),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: const BorderSide(color: Color(0xFF34D399)),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    height: 42,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    decoration: BoxDecoration(
                      color: _selectedRatingSort != 'Default' ? const Color(0xFFFEF3C7) : const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: _selectedRatingSort != 'Default' ? const Color(0xFFFDE68A) : const Color(0xFFE2E8F0),
                      ),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: _selectedRatingSort,
                        icon: const Icon(LucideIcons.chevronDown, size: 14, color: Color(0xFFD97706)),
                        isDense: true,
                        style: TextStyle(
                          fontSize: 11,
                          color: _selectedRatingSort != 'Default' ? const Color(0xFF92400E) : const Color(0xFF334155),
                          fontWeight: FontWeight.bold,
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: 'Default',
                            child: Row(
                              children: [
                                Icon(Icons.star_outline, size: 14, color: Color(0xFF64748B)),
                                SizedBox(width: 4),
                                Text('All Ratings'),
                              ],
                            ),
                          ),
                          DropdownMenuItem(
                            value: '4.9+',
                            child: Row(
                              children: [
                                Icon(Icons.star, size: 14, color: Colors.amber),
                                SizedBox(width: 4),
                                Text('4.9+ ★'),
                              ],
                            ),
                          ),
                          DropdownMenuItem(
                            value: '4.5+',
                            child: Row(
                              children: [
                                Icon(Icons.star, size: 14, color: Colors.amber),
                                SizedBox(width: 4),
                                Text('4.5+ ★'),
                              ],
                            ),
                          ),
                          DropdownMenuItem(
                            value: '4.0+',
                            child: Row(
                              children: [
                                Icon(Icons.star, size: 14, color: Colors.amber),
                                SizedBox(width: 4),
                                Text('4.0+ ★'),
                              ],
                            ),
                          ),
                          DropdownMenuItem(
                            value: '<3.0',
                            child: Row(
                              children: [
                                Icon(Icons.star_half, size: 14, color: Colors.amber),
                                SizedBox(width: 4),
                                Text('< 3.0 ★'),
                              ],
                            ),
                          ),
                          DropdownMenuItem(
                            value: 'highest',
                            child: Row(
                              children: [
                                Icon(Icons.star, size: 14, color: Colors.amber),
                                SizedBox(width: 4),
                                Text('Highest ★'),
                              ],
                            ),
                          ),
                          DropdownMenuItem(
                            value: 'lowest',
                            child: Row(
                              children: [
                                Icon(Icons.star_half, size: 14, color: Colors.amber),
                                SizedBox(width: 4),
                                Text('Lowest ★'),
                              ],
                            ),
                          ),
                        ],
                        onChanged: (val) {
                          if (val != null) setState(() => _selectedRatingSort = val);
                        },
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              SizedBox(
                height: 32,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: categories.map((cat) {
                    final isSelected = _selectedCategory == cat;
                    return Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: Text(
                          cat,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: isSelected ? Colors.white : const Color(0xFF475569),
                          ),
                        ),
                        selected: isSelected,
                        onSelected: (val) {
                          if (val) setState(() => _selectedCategory = cat);
                        },
                        selectedColor: const Color(0xFF059669),
                        backgroundColor: const Color(0xFFF1F5F9),
                        side: BorderSide.none,
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 8),

              Row(
                children: [
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          value: _selectedLocation,
                          icon: const Icon(LucideIcons.filter, size: 14, color: Color(0xFF64748B)),
                          isExpanded: true,
                          style: const TextStyle(fontSize: 12, color: Color(0xFF334155), fontWeight: FontWeight.w600),
                          items: divisions.map((div) {
                            return DropdownMenuItem<String>(
                              value: div,
                              child: Text(div == 'All Locations' ? 'All Divisions' : '$div Division'),
                            );
                          }).toList(),
                          onChanged: (val) {
                            if (val != null) setState(() => _selectedLocation = val);
                          },
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          value: _selectedTag,
                          icon: const Icon(LucideIcons.tag, size: 14, color: Color(0xFF64748B)),
                          isExpanded: true,
                          style: const TextStyle(fontSize: 12, color: Color(0xFF334155), fontWeight: FontWeight.w600),
                          items: allTags.map((tag) {
                            return DropdownMenuItem<String>(
                              value: tag,
                              child: Text(tag == 'All' ? 'All Tags' : tag),
                            );
                          }).toList(),
                          onChanged: (val) {
                            if (val != null) setState(() => _selectedTag = val);
                          },
                        ),
                      ),
                    ),
                  ),
                ],
              ),

              if (_searchQuery.isNotEmpty || _selectedCategory != 'All' || _selectedLocation != 'All Locations' || _selectedTag != 'All' || _selectedRatingSort != 'Default') ...[
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Filtering matched ${filteredCrops.length} crops${_selectedRatingSort != "Default" ? " (Sorted by Rating)" : ""}',
                      style: const TextStyle(fontSize: 11, color: Color(0xFF64748B), fontWeight: FontWeight.w500),
                    ),
                    TextButton.icon(
                      style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(50, 20)),
                      icon: const Icon(LucideIcons.x, size: 12, color: Colors.red),
                      label: const Text('Reset', style: TextStyle(fontSize: 11, color: Colors.red, fontWeight: FontWeight.bold)),
                      onPressed: () {
                        setState(() {
                          _searchQuery = '';
                          _selectedCategory = 'All';
                          _selectedLocation = 'All Locations';
                          _selectedTag = 'All';
                          _selectedRatingSort = 'Default';
                        });
                      },
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),

        Expanded(
          child: _isLoadingMarketplace
              ? const Center(child: CircularProgressIndicator(color: Color(0xFF059669)))
              : _marketplaceError != null
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(32.0),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(LucideIcons.wifiOff, size: 36, color: Color(0xFF94A3B8)),
                            const SizedBox(height: 16),
                            const Text(
                              'Could not load the marketplace',
                              style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF475569)),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              _marketplaceError!,
                              style: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 16),
                            OutlinedButton(
                              onPressed: _loadMarketplaceListings,
                              child: const Text('Retry'),
                            ),
                          ],
                        ),
                      ),
                    )
                  : filteredCrops.isEmpty
              ? Center(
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
                        const Text(
                          'No crops match filters',
                          style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF475569)),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Try adjusting search or removing location limits.',
                          style: TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  itemCount: filteredCrops.length,
                  itemBuilder: (context, index) {
                    return _buildMarketplaceCropCard(filteredCrops[index]);
                  },
                ),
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
                    title,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: dimmed ? const Color(0xFF94A3B8) : const Color(0xFF0F172A),
                    ),
                  ),
                  Text(subtitle, style: const TextStyle(fontSize: 9, color: Colors.grey)),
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
              Text(label, style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: Color(0xFF1E40AF))),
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
            title,
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Color(0xFF334155)),
          ),
          const SizedBox(height: 2),
          Text(
            helper,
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
                  label: Text(hasPin ? 'Change on Map' : 'Select on Map', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                ),
              ),
              if (hasPin) ...[
                const SizedBox(width: 8),
                TextButton(
                  onPressed: () => onChanged(null, null),
                  child: const Text('Remove pin', style: TextStyle(fontSize: 11, color: Colors.red)),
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
                    Text(title, style: const TextStyle(fontSize: 8, fontWeight: FontWeight.bold, color: Color(0xFF1D4ED8))),
                    const SizedBox(height: 2),
                    Text(address, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF1E3A8A), height: 1.35)),
                    if (note != null) ...[
                      const SizedBox(height: 4),
                      Text(note, style: const TextStyle(fontSize: 10, color: Color(0xFF1E40AF), height: 1.35)),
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
                label: const Text('Get directions (Google Maps)',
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
          const Padding(
            padding: EdgeInsets.fromLTRB(12, 4, 12, 0),
            child: Text(
              'How can buyers receive this produce?',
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
            title: const Text('Self-pickup', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
            subtitle: const Text('Buyer collects from your farm', style: TextStyle(fontSize: 10)),
            secondary: const Icon(LucideIcons.store, size: 18, color: Color(0xFF64748B)),
          ),
          CheckboxListTile(
            dense: true,
            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
            controlAffinity: ListTileControlAffinity.leading,
            activeColor: const Color(0xFF059669),
            value: delivery,
            onChanged: (v) => onChanged(selfPickup, v ?? false),
            title: const Text('Delivery by seller', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
            subtitle: const Text('You deliver to the buyer', style: TextStyle(fontSize: 10)),
            secondary: const Icon(LucideIcons.truck, size: 18, color: Color(0xFF64748B)),
          ),
          if (noneSelected)
            const Padding(
              padding: EdgeInsets.fromLTRB(12, 0, 12, 6),
              child: Text(
                'Select at least one option.',
                style: TextStyle(fontSize: 10, color: Colors.red, fontWeight: FontWeight.w600),
              ),
            ),
        ],
      ),
    );
  }

  // Opens the in-app chat with another user.
  void _openChatWith({
    required String contactEmail,
    required String contactName,
    String? initialMessage,
    String? requestId,
  }) {
    final me = widget.userEmail ?? '';
    if (me.isEmpty) {
      showCenterNotice(context, 
        const SnackBar(content: Text('Please log in to send messages.'), backgroundColor: Colors.red),
      );
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => ChatConversationScreen(
          currentUserEmail: me,
          currentUserName: widget.userName ?? me,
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
        const SnackBar(content: Text('This seller cannot be contacted.')),
      );
      return;
    }
    _openChatWith(
      contactEmail: farmerEmail,
      contactName: crop['farmer']?.toString() ?? '',
      initialMessage: "Hi ${crop['farmer'] ?? ''}, I saw your marketplace listing for ${crop['name']}. Is it still available?",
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
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Builder(builder: (context) {
                  final thumb = _listingImageProvider(crop['imageUrl'] as String?);
                  return Container(
                    width: 55,
                    height: 55,
                    decoration: BoxDecoration(
                      color: const Color(0xFFECFDF5),
                      borderRadius: BorderRadius.circular(12),
                      image: thumb != null
                          ? DecorationImage(
                              image: thumb,
                              fit: BoxFit.cover,
                            )
                          : null,
                    ),
                    child: thumb == null
                        ? const Center(
                            child: Icon(LucideIcons.leaf, color: Color(0xFF059669), size: 24),
                          )
                        : null,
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
                            child: Text(
                              crop['name'],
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
                              child: const Text(
                                'YOUR POST',
                                style: TextStyle(color: Color(0xFF1D4ED8), fontSize: 9, fontWeight: FontWeight.bold),
                              ),
                            ),
                          if (crop['tags'] != null && crop['tags'] is List)
                            ...((crop['tags'] as List).take(2).map((tag) => Container(
                              margin: const EdgeInsets.only(left: 4),
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: const Color(0xFFD1FAE5),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(tag.toString(), style: const TextStyle(color: Color(0xFF065F46), fontSize: 9, fontWeight: FontWeight.bold)),
                            )).toList())
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          const Icon(LucideIcons.user, size: 12, color: Colors.grey),
                          const SizedBox(width: 4),
                          Text(
                            isOwn ? '${crop['farmer'] ?? 'Farmer'} (You)' : (crop['farmer'] ?? 'Farmer'),
                            style: const TextStyle(color: Colors.grey, fontSize: 11),
                          ),
                          const SizedBox(width: 6),
                          InkWell(
                            onTap: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (context) => FeedbackDirectoryScreen(
                                    isFarmer: true,
                                    currentUserName: 'Ethan',
                                    targetUserName: crop['farmer'] ?? 'Ethan',
                                  ),
                                ),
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
                                children: [
                                  Icon(
                                    crop['rating'] is num ? Icons.star : Icons.star_border,
                                    color: crop['rating'] is num ? Colors.amber : const Color(0xFF94A3B8),
                                    size: 10,
                                  ),
                                  const SizedBox(width: 2),
                                  Text(
                                    crop['rating'] is num ? '${crop['rating']} ↗' : 'No ratings yet',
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
                          const SizedBox(width: 12),
                          const Icon(LucideIcons.mapPin, size: 12, color: Colors.grey),
                          const SizedBox(width: 4),
                          Text(crop['location'].split(' ')[0], style: const TextStyle(color: Colors.grey, fontSize: 11)),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          crop['category'] ?? 'Produce',
                          style: const TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Color(0xFF475569)),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          if (crop['isFree'] == true || (crop['price'] as num?) == 0)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: const Color(0xFFD1FAE5),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(color: const Color(0xFF10B981)),
                              ),
                              child: const Text('FREE PRODUCE', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 11, color: Color(0xFF047857))),
                            )
                          else
                          Text(
                            'RM ${crop['price']}/kg',
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Color(0xFF059669)),
                          ),
                          const SizedBox(width: 12),
                          Text('• ${crop['stock']}kg in reserve', style: const TextStyle(color: Colors.grey, fontSize: 11)),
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
                                'Limited Deal: ${crop['durationValue'] ?? 24} ${crop['durationUnit'] ?? "Hours"}',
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
          const Divider(height: 1, color: Color(0xFFE2E8F0)),
          // Own posts are view-only: no ordering from or messaging yourself.
          if (isOwn)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
              child: Row(
                children: [
                  const Icon(LucideIcons.eye, size: 14, color: Color(0xFF64748B)),
                  const SizedBox(width: 6),
                  const Expanded(
                    child: Text(
                      'This is your listing — view only',
                      style: TextStyle(fontSize: 11, color: Color(0xFF64748B), fontWeight: FontWeight.w600),
                    ),
                  ),
                  TextButton(
                    onPressed: () => setState(() => _farmerSubsectionIndex = 0),
                    child: const Text(
                      'Manage in My Listings',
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
                    onPressed: () {
                      _showOrderPlacementSheet(context, crop);
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF059669),
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    child: const Text('Source / Order Crop', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 1,
                  child: OutlinedButton(
                    onPressed: () => _openListingChat(crop),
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
              const Text('Your delivery vehicle *', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Color(0xFF334155))),
              const Text(
                'You deliver the order yourself. The base fare covers the first 5 km, then RM 1/km. '
                'You receive the delivery fee (minus a small SwkHarvest escrow fee on online payments).',
                style: TextStyle(fontSize: 10, color: Colors.grey),
              ),
              const SizedBox(height: 8),
              if (snap.hasError)
                Text(snap.error.toString(), style: const TextStyle(fontSize: 10, color: Colors.red))
              else if (vehicles.isEmpty)
                const Center(child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)))
              else
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final v in vehicles)
                      ChoiceChip(
                        label: Text('${v['label']} · RM ${(v['baseFare'] as num).toStringAsFixed(0)}', style: const TextStyle(fontSize: 11)),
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
      return Text(optionsError, style: const TextStyle(fontSize: 11, color: Colors.red));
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
        const Text('SELLER DELIVERS WITH', style: label),
        const SizedBox(height: 4),
        Builder(builder: (_) {
          final v = vehicles.cast<Map<String, dynamic>?>().firstWhere((x) => x!['id'] == vehicle, orElse: () => null);
          return Row(
            children: [
              Icon(LucideIcons.truck, size: 14, color: v == null ? Colors.red : const Color(0xFF059669)),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  v == null
                      ? 'The seller has not set a delivery vehicle yet, so delivery cannot be priced.'
                      : '${v['label']} · base fare RM ${(v['baseFare'] as num).toStringAsFixed(2)} for the first 5 km, then RM 1/km',
                  style: TextStyle(fontSize: 11, color: v == null ? Colors.red : const Color(0xFF334155)),
                ),
              ),
            ],
          );
        }),
        if (extraServices.isNotEmpty) ...[
          const SizedBox(height: 10),
          const Text('ADDITIONAL SERVICES', style: label),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final sv in extraServices)
                FilterChip(
                  label: Text('${sv['label']} · +RM ${(sv['price'] as num).toStringAsFixed(0)}', style: const TextStyle(fontSize: 11)),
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
      ['${fare['vehicleLabel'] ?? 'Vehicle'} base fare (first 5 km)', rm(fare['baseFare'])],
      [
        'Distance ${km.toStringAsFixed(1)} km${estimated ? ' (est.)' : ''}'
            '${extraKm > 0 ? ' · $extraKm km × RM 1' : ' · within 5 km'}',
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
                Expanded(child: Text('• ${r[0]}', style: style)),
                Text(r[1], style: style),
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
                        const Text(
                          'SECURE SOURCING CHECKOUT',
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
                                  crop['name'],
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF0F172A)),
                                ),
                                Text(
                                  'Supplier: ${crop['farmer']} • RM ${crop['price']}/kg',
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
                              labelText: 'Sourcing Quantity (kg)',
                              border: const OutlineInputBorder(),
                              isDense: true,
                              errorText: stockLeft <= 0
                                  ? 'Out of stock'
                                  : qty > stockLeft
                                      ? 'Only ${fmtKg(stockLeft)} kg left'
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
                                const Text('STOCK LEFT', style: TextStyle(fontSize: 8, fontWeight: FontWeight.bold, color: Color(0xFF64748B))),
                                const SizedBox(height: 1),
                                Text(
                                  '${fmtKg(stockLeft)} kg',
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
                                  const Text('Tap to order all', style: TextStyle(fontSize: 8, color: Colors.grey)),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    const Text(
                      'HOW DO YOU WANT TO RECEIVE IT?',
                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF64748B), letterSpacing: 0.5),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: _buildCheckoutMethodOption(
                            icon: LucideIcons.truck,
                            title: 'Delivery',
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
                            title: 'Self-pickup',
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
                          });
                          if (pinMoved) refreshQuote();
                        },
                        title: 'Delivery address *',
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

                    const Text(
                      'HOW DO YOU WANT TO PAY?',
                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF64748B), letterSpacing: 0.5),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: _buildCheckoutMethodOption(
                            icon: LucideIcons.creditCard,
                            title: 'Pay Online',
                            subtitle: 'Card / FPX via Stripe, now',
                            selected: paymentOption == 'online',
                            enabled: !isPlacing,
                            onTap: () => setSheetState(() => paymentOption = 'online'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _buildCheckoutMethodOption(
                            icon: LucideIcons.banknote,
                            title: 'Cash',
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
                        'Prepare RM ${totalPrice.toStringAsFixed(2)} in cash. When you get the produce, you confirm '
                        'you received it and paid, then the seller confirms they collected the cash.',
                        style: const TextStyle(fontSize: 10, color: Color(0xFF64748B)),
                      ),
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
                              const Text('Subtotal:', style: TextStyle(fontSize: 11, color: Color(0xFF065F46))),
                              Text('RM ${rawPrice.toStringAsFixed(2)}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF065F46))),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text('Logistics & Escrow Fee:', style: TextStyle(fontSize: 11, color: Color(0xFF065F46))),
                              Text(
                                !isDelivery
                                    ? 'RM 0.00'
                                    : quoting
                                        ? 'Calculating...'
                                        : quote == null
                                            ? '—'
                                            : 'RM ${serviceFee.toStringAsFixed(2)}',
                                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF065F46)),
                              ),
                            ],
                          ),
                          if (!isDelivery)
                            const Align(
                              alignment: Alignment.centerLeft,
                              child: Text('No fee for self-pickup', style: TextStyle(fontSize: 9, color: Color(0xFF047857))),
                            )
                          else if (quoteError != null)
                            Align(
                              alignment: Alignment.centerLeft,
                              child: Text(quoteError!, style: const TextStyle(fontSize: 10, color: Colors.red)),
                            )
                          else if (quote == null && !quoting)
                            Align(
                              alignment: Alignment.centerLeft,
                              child: Text(
                                vehicle == null
                                    ? 'The seller has not set a delivery vehicle yet'
                                    : 'Select your delivery location on the map to see the fee',
                                style: const TextStyle(fontSize: 9, color: Color(0xFF047857)),
                              ),
                            )
                          else if (quote != null && !quoting)
                            _buildFareBreakdown(quote!),
                          const Divider(color: Color(0xFFA7F3D0)),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text('Total Contract Amount:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF065F46))),
                              Text('RM ${totalPrice.toStringAsFixed(2)}', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Color(0xFF047857))),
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
                            content: Text(stockLeft <= 0
                                ? '${crop['name']} is out of stock.'
                                : 'Only ${fmtKg(stockLeft)} kg of ${crop['name']} is left. Please lower the quantity.'),
                            backgroundColor: Colors.red,
                          ));
                          return;
                        }
                        if (method == 'delivery' && addressController.text.trim().isEmpty && deliveryLat == null) {
                          showCenterNotice(this.context, 
                            const SnackBar(
                              content: Text('Please type a delivery address or select it on the map.'),
                              backgroundColor: Colors.red,
                            ),
                          );
                          return;
                        }
                        final email = widget.userEmail?.toLowerCase().trim() ?? '';
                        if (email.isEmpty) {
                          showCenterNotice(context, 
                            const SnackBar(content: Text('Please log in again to place an order.'), backgroundColor: Colors.red),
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
                            buyerName: widget.userName,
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
                            paymentOption: paymentOption,
                          );
                        } catch (e) {
                          if (bc.mounted) setSheetState(() => isPlacing = false);
                          if (!mounted) return;
                          showCenterNotice(this.context, 
                            SnackBar(content: Text(e.toString()), backgroundColor: Colors.red),
                          );
                          return;
                        }
                        if (!mounted) return;

                        final card = _orderToCard(saved);
                        final newOrderId = card['id'];
                        setState(() {
                          _myOrders.insert(0, card);

                          _notifications.insert(0, {
                            'id': 'fn-order-${DateTime.now().millisecondsSinceEpoch}',
                            'title': '📦 Sourcing Order Placed',
                            'message': 'Order #$newOrderId placed for ${qty.toInt()}kg of ${crop['name']}. Contract active.',
                            'time': 'Just now',
                            'isRead': false,
                            'type': 'order'
                          });
                        });
                        if (bc.mounted) Navigator.pop(bc);
                        // Stock went down, so refresh the marketplace.
                        _loadMarketplaceListings();
                        if (paymentOption == 'cash') {
                          showCenterNotice(this.context,
                            SnackBar(
                              content: Text('Order #$newOrderId placed. Pay RM ${totalPrice.toStringAsFixed(2)} in cash '
                                  '${method == 'delivery' ? 'on delivery' : 'at pickup'}.'),
                              backgroundColor: const Color(0xFF059669),
                            ),
                          );
                          return;
                        }
                        showCenterNotice(this.context,
                          SnackBar(
                            content: Text('Order #$newOrderId placed. Opening Stripe to pay...'),
                            backgroundColor: const Color(0xFF059669),
                          ),
                        );
                        // Take the buyer straight to the Stripe payment page.
                        _payForOrder(card);
                      },
                      child: Text(
                        paymentOption == 'cash' ? 'Confirm Order (Pay Cash)' : 'Confirm Order & Pay with Stripe',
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
    return ListView(
      padding: const EdgeInsets.all(16.0),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'MY ACTIVE HARVEST LISTINGS',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.grey, letterSpacing: 1.1),
            ),
            ElevatedButton.icon(
              onPressed: _showAddHarvestListingSheet,
              icon: const Icon(LucideIcons.plus, size: 14, color: Colors.white),
              label: const Text('New Listing', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.white)),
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
              'Could not load your listings: $_myListingsError',
              style: const TextStyle(color: Colors.red, fontSize: 12),
            ),
          )
        else if (_myListings.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Text(
              'No harvest listings yet. Tap "New Listing" to post your first produce.',
              style: TextStyle(color: Colors.grey, fontSize: 12),
            ),
          )
        else
          ..._myListings.map((myCrop) {
          return Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Column(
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
                                  myCrop['name'],
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (myCrop['isFree'] == true || (myCrop['price'] as num?) == 0)
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFD1FAE5),
                                    borderRadius: BorderRadius.circular(4),
                                    border: Border.all(color: const Color(0xFF10B981)),
                                  ),
                                  child: const Text('FREE', style: TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF047857), fontSize: 10)),
                                )
                              else
                              Text('RM ${myCrop['price']}/kg', style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF059669))),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text('Stock remaining: ${myCrop['stock']} kg (Drying / Storage silos)', style: const TextStyle(color: Colors.grey, fontSize: 11)),
                          const SizedBox(height: 6),
                          _buildFulfillmentChips(myCrop),
                           if (myCrop['isLimitedTime'] == true) ...[
                            const SizedBox(height: 4),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFFFBEB),
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(color: const Color(0xFFFCD34D)),
                              ),
                              child: Text(
                                'Limited Deal: ${myCrop['durationValue'] ?? 24} ${myCrop['durationUnit'] ?? "Hours"}',
                                style: const TextStyle(color: Color(0xFFB45309), fontSize: 9, fontWeight: FontWeight.bold),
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
                                    tag.toString(),
                                    style: const TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Color(0xFF334155)),
                                  ),
                                )).toList())
                              else
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(color: const Color(0xFFF1F5F9), borderRadius: BorderRadius.circular(6)),
                                  child: Text(
                                    myCrop['isOrganic'] == true ? '🌱 Certified Organic' : 'A-Grade Produce',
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
                const SizedBox(height: 12),
                const Divider(color: Color(0xFFF1F5F9)),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _showEditHarvestListingSheet(myCrop),
                        icon: const Icon(LucideIcons.edit2, size: 14, color: Color(0xFF0F172A)),
                        label: const Text('Edit Listing', style: TextStyle(fontSize: 11, color: Color(0xFF0F172A), fontWeight: FontWeight.bold)),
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
                        label: const Text('Delete', style: TextStyle(fontSize: 11, color: Colors.red, fontWeight: FontWeight.bold)),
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
          );
        }),
        const SizedBox(height: 20),
        const Text(
          'GROWER METRICS',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.grey, letterSpacing: 1.1),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _buildStatItem('Orders', '12 Active', const Color(0xFFECFDF5), const Color(0xFF059669)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _buildStatItem('Procured Revenue', 'RM 8,325', const Color(0xFFFEF3C7), const Color(0xFFD97706)),
            ),
          ],
        )
      ],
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
          Text(title, style: TextStyle(fontSize: 11, color: text.withOpacity(0.8), fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          Text(value, style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: text)),
        ],
      ),
    );
  }

  Widget _buildBuyerRequestsSection({required bool isFarmerView}) {
    final myRequestsCount = _buyerRequests.where(_isMyRequest).length;

    final buyerDemandsCount = _buyerRequests.length - myRequestsCount;

    final visibleRequests = _buyerRequests.where((req) {
      final isMine = _isMyRequest(req);
      if (_requestFilterIndex == 1) return !isMine;
      if (_requestFilterIndex == 2) return isMine;
      return true;
    });
    // Emergency posts are pinned to the top; each group keeps newest-first order.
    final filteredRequests = [
      ...visibleRequests.where((req) => req['isEmergency'] == true),
      ...visibleRequests.where((req) => req['isEmergency'] != true),
    ];

    return Container(
      color: const Color(0xFFF8FAFC),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            color: const Color(0xFFEFF6FF),
            child: Row(
              children: const [
                Icon(LucideIcons.info, size: 18, color: Color(0xFF2563EB)),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'FARMERS LEDGER: Check active requirements posted directly by Sarawak high-volume distributors or post your own sourcing request.',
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
                                    ? [BoxShadow(color: Colors.black.withOpacity(0.06), blurRadius: 4, offset: const Offset(0, 1))]
                                    : [],
                              ),
                              child: Text(
                                'All (${_buyerRequests.length})',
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
                                    ? [BoxShadow(color: Colors.black.withOpacity(0.06), blurRadius: 4, offset: const Offset(0, 1))]
                                    : [],
                              ),
                              child: Text(
                                'Buyer Demands ($buyerDemandsCount)',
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
                                    ? [BoxShadow(color: Colors.black.withOpacity(0.06), blurRadius: 4, offset: const Offset(0, 1))]
                                    : [],
                              ),
                              child: Text(
                                'My Requests ($myRequestsCount)',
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

          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
            child: Row(
              children: [
                Text(
                  _requestFilterIndex == 0
                      ? 'ALL PUBLISHED REQUESTS'
                      : _requestFilterIndex == 1
                          ? 'BUYER & DISTRIBUTOR DEMANDS'
                          : 'MY SOURCING REQUESTS',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Color(0xFF64748B), letterSpacing: 0.5),
                ),
                const Spacer(),
                ElevatedButton.icon(
                  onPressed: _showAddRequestSheet,
                  icon: const Icon(LucideIcons.plus, size: 12, color: Colors.white),
                  label: const Text('Post Request', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.white)),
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

          Expanded(
            child: _isLoadingRequests
                ? const Center(child: CircularProgressIndicator())
                : _requestsError != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32.0),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(_requestsError!, textAlign: TextAlign.center, style: const TextStyle(color: Colors.grey)),
                          const SizedBox(height: 8),
                          TextButton(onPressed: _loadRequests, child: const Text('Retry')),
                        ],
                      ),
                    ),
                  )
                : filteredRequests.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32.0),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(LucideIcons.sliders, size: 36, color: Colors.grey[400]),
                          const SizedBox(height: 12),
                          Text(
                            _requestFilterIndex == 2
                                ? 'No sourcing requests posted by you yet'
                                : 'No sourcing requests found in this view',
                            style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.grey),
                          ),
                          if (_requestFilterIndex == 2) ...[
                            const SizedBox(height: 8),
                            ElevatedButton.icon(
                              onPressed: _showAddRequestSheet,
                              icon: const Icon(LucideIcons.plus, size: 14),
                              label: const Text('Post First Sourcing Request', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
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
                  )
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    itemCount: filteredRequests.length,
                    itemBuilder: (context, index) {
                      final req = filteredRequests[index];
                      final isMine = _isMyRequest(req);

                      return Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child: Column(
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
                                        req['category'] ?? 'Other',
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
                                        child: const Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(LucideIcons.alertTriangle, size: 10, color: Color(0xFFDC2626)),
                                            SizedBox(width: 3),
                                            Text(
                                              'EMERGENCY',
                                              style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: Color(0xFFDC2626)),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                                Text(
                                  _requestPostedLabel(req),
                                  style: const TextStyle(fontSize: 10, color: Color(0xFF94A3B8)),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Text(
                              req['title'] ?? '',
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Color(0xFF0F172A)),
                            ),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                const Icon(LucideIcons.clock, size: 12, color: Color(0xFFD97706)),
                                const SizedBox(width: 4),
                                Text(
                                  _requestExpiresLabel(req),
                                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFFD97706)),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                const Icon(LucideIcons.user, size: 12, color: Colors.grey),
                                const SizedBox(width: 4),
                                Text(req['buyerName'] ?? 'Distributor', style: const TextStyle(color: Colors.grey, fontSize: 11)),
                                // Only posters who have actually been reviewed get a rating badge.
                                if (req['buyerRating'] case final num rating) ...[
                                const SizedBox(width: 6),
                                InkWell(
                                  onTap: () {
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (context) => FeedbackDirectoryScreen(
                                          isFarmer: true,
                                          currentUserName: 'Ethan',
                                          targetUserName: req['buyerName'] ?? 'Kuching Food Terminal',
                                        ),
                                      ),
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
                                          '${rating.toStringAsFixed(1)} (${req['buyerRatingCount'] ?? 0}) ↗',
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
                                Text(req['location'] ?? 'Sarawak', style: const TextStyle(color: Colors.grey, fontSize: 11)),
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
                              child: Text(
                                req['details'] ?? '',
                                style: const TextStyle(fontSize: 11.5, height: 1.4, color: Color(0xFF475569)),
                              ),
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text('QTY REQUESTED', style: TextStyle(fontSize: 8, fontWeight: FontWeight.bold, color: Color(0xFF94A3B8))),
                                    const SizedBox(height: 2),
                                    Text(req['quantity'] ?? 'Any', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF1E293B))),
                                  ],
                                ),
                                const SizedBox(width: 32),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text('TARGET MAX PRICE', style: TextStyle(fontSize: 8, fontWeight: FontWeight.bold, color: Color(0xFF94A3B8))),
                                    const SizedBox(height: 2),
                                    Text(req['maxPrice'] == null ? 'Negotiable' : 'RM ${req['maxPrice']}/kg', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFF059669))),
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
                                    tag.toString(),
                                    style: const TextStyle(fontSize: 9, color: Color(0xFF64748B), fontWeight: FontWeight.w600),
                                  ),
                                )).toList(),
                              ),
                            const SizedBox(height: 14),
                            if (isMine)
                              Row(
                                children: [
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      onPressed: () => _showEditRequestSheet(req),
                                      icon: const Icon(LucideIcons.edit, size: 14, color: Color(0xFF0F172A)),
                                      label: const Text('Edit Request', style: TextStyle(fontSize: 11, color: Color(0xFF0F172A), fontWeight: FontWeight.bold)),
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
                                      label: const Text('Delete', style: TextStyle(fontSize: 11, color: Colors.red, fontWeight: FontWeight.bold)),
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
                                        const SnackBar(content: Text('This buyer does not have an account to chat with yet.')),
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
                                  label: const Text('Contact Buyer & Propose', style: TextStyle(fontSize: 11, color: Colors.white, fontWeight: FontWeight.bold)),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFF059669),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                    elevation: 0,
                                  ),
                                ),
                              )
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
        const Text(
          'Sample Photo (optional)',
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
                : const Column(
                    children: [
                      Icon(LucideIcons.camera, color: Color(0xFF059669), size: 24),
                      SizedBox(height: 6),
                      Text(
                        'Add a photo of the item you need',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Color(0xFF334155)),
                      ),
                      Text(
                        'Helps sellers see exactly what you want',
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
                        const Text(
                          'POST SOURCING REQUEST',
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
                      decoration: const InputDecoration(
                        labelText: 'Title / Produce or Supply Required',
                        labelStyle: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                        hintText: 'e.g. Need 300kg High-Yield Paddy Seedlings',
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            value: selectedCategory,
                            decoration: const InputDecoration(
                              labelText: 'Category',
                              labelStyle: TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                              border: OutlineInputBorder(),
                              contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                            ),
                            items: ['Vegetables', 'Fruits', 'Spices', 'Grains', 'Other']
                                .map((cat) => DropdownMenuItem(value: cat, child: Text(cat, style: const TextStyle(fontSize: 12))))
                                .toList(),
                            onChanged: (val) {
                              if (val != null) setSheetState(() => selectedCategory = val);
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            value: selectedLocation,
                            decoration: const InputDecoration(
                              labelText: 'Sarawak Division',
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
                                .map((div) => DropdownMenuItem(value: div, child: Text(div.split(' ')[0], style: const TextStyle(fontSize: 12))))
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
                            decoration: const InputDecoration(
                              labelText: 'Quantity Required',
                              hintText: 'e.g. 500kg',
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
                            decoration: const InputDecoration(
                              labelText: 'Offer Target Max Price (RM/kg)',
                              hintText: 'e.g. 15.00',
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
                      decoration: const InputDecoration(
                        labelText: 'Detailed Sourcing Requirements',
                        hintText: 'Describe organic terms, transport logs, moisture etc.',
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: tagsController,
                      decoration: const InputDecoration(
                        labelText: 'Tags (comma separated)',
                        hintText: 'e.g. #seedlings, #pepper, #bulk',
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
                      decoration: const InputDecoration(
                        labelText: 'Post Time Limit',
                        hintText: 'How long should this request stay live?',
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
                                      option.value,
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
                        selectedDurationHours == 1
                            ? 'Marked as EMERGENCY and removed from the board after 1 hour.'
                            : 'Request will be removed from the board after ${_requestTimeLimits[selectedDurationHours]}.',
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
                            const SnackBar(content: Text('Please specify a title for the crop request.')),
                          );
                          return;
                        }
                        if (selectedDurationHours == null) {
                          showCenterNotice(context, 
                            const SnackBar(content: Text('Please choose a time limit for the request.')),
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
                            'buyerName': widget.userName ?? 'User',
                            'buyerEmail': widget.userEmail ?? '',
                          });
                        } catch (e) {
                          setSheetState(() => isPosting = false);
                          if (!mounted) return;
                          showCenterNotice(this.context, 
                            SnackBar(content: Text(e.toString()), backgroundColor: Colors.red),
                          );
                          return;
                        }
                        if (!mounted) return;

                        setState(() {
                          _buyerRequests.insert(0, created);

                          _notifications.insert(0, {
                            'id': 'fn-req-${DateTime.now().millisecondsSinceEpoch}',
                            'title': 'Sourcing Request Live',
                            'message': 'Successfully broadcasted sourcing request for $title.',
                            'time': 'Just now',
                            'isRead': false,
                            'type': 'info'
                          });
                        });

                        if (bc.mounted) Navigator.pop(bc);
                        showCenterNotice(this.context, 
                          const SnackBar(
                            content: Text('Sourcing request successfully broadcasted over Sarawak harvest network!'),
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
                          : const Text(
                              'PUBLISH SOURCING REQUEST',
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
                        const Text(
                          'EDIT SOURCING REQUEST',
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
                      decoration: const InputDecoration(
                        labelText: 'Title / Produce Required',
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            value: ['Vegetables', 'Fruits', 'Spices', 'Grains', 'Other'].contains(selectedCategory)
                                ? selectedCategory
                                : 'Vegetables',
                            decoration: const InputDecoration(
                              labelText: 'Category',
                              border: OutlineInputBorder(),
                              contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                            ),
                            items: ['Vegetables', 'Fruits', 'Spices', 'Grains', 'Other']
                                .map((cat) => DropdownMenuItem(value: cat, child: Text(cat, style: const TextStyle(fontSize: 12))))
                                .toList(),
                            onChanged: (val) {
                              if (val != null) setSheetState(() => selectedCategory = val);
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            value: [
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
                            decoration: const InputDecoration(
                              labelText: 'Sarawak Division',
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
                                .map((div) => DropdownMenuItem(value: div, child: Text(div.split(' ')[0], style: const TextStyle(fontSize: 12))))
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
                            decoration: const InputDecoration(
                              labelText: 'Quantity Required',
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
                            decoration: const InputDecoration(
                              labelText: 'Target Max Price (RM/kg)',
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
                      decoration: const InputDecoration(
                        labelText: 'Detailed Requirements',
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: tagsController,
                      decoration: const InputDecoration(
                        labelText: 'Tags (comma separated)',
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
                            SnackBar(content: Text(e.toString()), backgroundColor: Colors.red),
                          );
                          return;
                        }
                        if (!mounted) return;

                        setState(() => req.addAll(updated));

                        if (bc.mounted) Navigator.pop(bc);
                        showCenterNotice(this.context, 
                          const SnackBar(
                            content: Text('Sourcing request updated successfully!'),
                            backgroundColor: Color(0xFF059669),
                          ),
                        );
                      },
                      child: const Text(
                        'UPDATE SOURCING REQUEST',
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

  void _showEditHarvestListingSheet(Map<String, dynamic> crop) {
    final nameController = TextEditingController(text: crop['name']);
    final priceController = TextEditingController(text: (crop['price'] ?? 0.0).toString());
    final stockController = TextEditingController(text: (crop['stock'] ?? 0).toString());
    
    bool isFree = crop['isFree'] == true || (crop['price'] as num?) == 0;
    bool isLimitedTime = crop['isLimitedTime'] == true;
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
                        const Text(
                          'Edit Harvest Produce',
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
                      decoration: const InputDecoration(
                        labelText: 'Produce/Crop Name',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      value: selectedCategory,
                      decoration: const InputDecoration(
                        labelText: 'Category',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: categoryOptions
                          .map((cat) => DropdownMenuItem(value: cat, child: Text(cat)))
                          .toList(),
                      onChanged: (val) {
                        if (val != null) setStateState(() => selectedCategory = val);
                      },
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: priceController,
                            keyboardType: TextInputType.number,
                            enabled: !isFree,
                            decoration: InputDecoration(
                              labelText: isFree ? 'Price (FREE)' : 'Price (RM/kg)',
                              border: const OutlineInputBorder(),
                              isDense: true,
                              prefixText: isFree ? null : 'RM ',
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextField(
                            controller: stockController,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Stock (kg)',
                              border: OutlineInputBorder(),
                              isDense: true,
                            ),
                          ),
                        ),
                      ],
                    ),
                                        const SizedBox(height: 8),
                    Row(
                      children: [
                        SizedBox(
                          height: 24,
                          width: 24,
                          child: Checkbox(
                            value: isFree,
                            activeColor: const Color(0xFF059669),
                            onChanged: (val) {
                              setStateState(() {
                                isFree = val ?? false;
                                if (isFree) {
                                  priceController.text = '0.00';
                                } else if (priceController.text == '0.00' || priceController.text == '0') {
                                  priceController.text = '10.00';
                                }
                              });
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        GestureDetector(
                          onTap: () {
                            setStateState(() {
                              isFree = !isFree;
                              if (isFree) {
                                priceController.text = '0.00';
                              } else if (priceController.text == '0.00' || priceController.text == '0') {
                                priceController.text = '10.00';
                              }
                            });
                          },
                          child: const Text(
                            'Set as FREE Produce (RM 0.00)',
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF059669)),
                          ),
                        ),
                      ],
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
                                  'Limited Time Sales / Post Duration',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12,
                                    color: isLimitedTime ? const Color(0xFF92400E) : const Color(0xFF334155),
                                  ),
                                ),
                              ),
                              Switch(
                                value: isLimitedTime,
                                activeColor: const Color(0xFFD97706),
                                onChanged: (val) {
                                  setStateState(() {
                                    isLimitedTime = val;
                                  });
                                },
                              ),
                            ],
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
                                    decoration: const InputDecoration(
                                      labelText: 'Posting Duration',
                                      hintText: 'e.g. 24 or 3',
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
                                    value: durationUnit,
                                    decoration: const InputDecoration(
                                      labelText: 'Unit',
                                      border: OutlineInputBorder(),
                                      isDense: true,
                                      contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                    ),
                                    items: const [
                                      DropdownMenuItem(value: 'Hours', child: Text('Hours', style: TextStyle(fontSize: 12))),
                                      DropdownMenuItem(value: 'Days', child: Text('Days', style: TextStyle(fontSize: 12))),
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
                              'Item will highlight as a special deal for ${durationController.text.trim()} ${durationUnit}.',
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
                            ? 'Select it on the map: deliveries start here and the fee is based on the road distance.'
                                '${offersSelfPickup ? ' Self-pickup buyers will see this address.' : ''}'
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
                      decoration: const InputDecoration(
                        labelText: 'Add tags (space-separated)',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Crop Display Image (Upload photo)',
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
                                    pickedFileName.isNotEmpty ? '✓ $pickedFileName selected!' : '✓ Current photo',
                                    style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                                  ),
                                ),
                              )
                            : Column(
                                children: [
                                  const Icon(LucideIcons.camera, color: Color(0xFF059669), size: 28),
                                  const SizedBox(height: 8),
                                  const Text(
                                    'Upload photo from phone camera or gallery',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 11,
                                      color: Color(0xFF334155),
                                    ),
                                  ),
                                  const Text(
                                    'Tap to take a photo or choose one from your gallery',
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
                            const SnackBar(
                              content: Text('Choose at least one option: self-pickup or delivery.'),
                              backgroundColor: Colors.red,
                            ),
                          );
                          return;
                        }
                        if (offersDelivery && deliveryVehicle == null) {
                          showCenterNotice(context,
                            const SnackBar(
                              content: Text('Delivery needs your delivery vehicle. Choose the vehicle you deliver with.'),
                              backgroundColor: Colors.red,
                            ),
                          );
                          return;
                        }
                        if (offersDelivery && pickupLat == null) {
                          showCenterNotice(context,
                            const SnackBar(
                              content: Text('Delivery needs your farm location. Tap "Select on Map" so the delivery fee can be worked out.'),
                              backgroundColor: Colors.red,
                            ),
                          );
                          return;
                        }
                        if (offersSelfPickup && pickupAddressController.text.trim().isEmpty && pickupLat == null) {
                          showCenterNotice(context, 
                            const SnackBar(
                              content: Text('Self-pickup needs a pickup address. Type it in or select the location on the map.'),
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
                            'price': price,
                            'stock': stock,
                            'tags': tags,
                            'imageUrl': imageUrl,
                            'isFree': isFree,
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
                            _notifications.insert(0, {
                              'id': 'fn-edit-${DateTime.now().millisecondsSinceEpoch}',
                              'title': 'Listing Updated',
                              'message': 'Successfully revised product ${nameController.text} details on the market.',
                              'time': 'Just now',
                              'isRead': false,
                              'type': 'success'
                            });
                          });
                          _loadMarketplaceListings();
                          Navigator.pop(bc);
                          showCenterNotice(this.context, 
                            SnackBar(
                              content: Text('"${nameController.text}" updated successfully!'),
                              backgroundColor: const Color(0xFF059669),
                            ),
                          );
                        } catch (e) {
                          if (!mounted) return;
                          setStateState(() => isSubmitting = false);
                          showCenterNotice(this.context, 
                            SnackBar(
                              content: Text(e is ApiException ? e.message : 'Failed to update listing. Please try again.'),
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
                          : const Text('Save Changes', style: TextStyle(fontWeight: FontWeight.bold)),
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
    
    bool isFree = false;
    bool isLimitedTime = false;
    String durationUnit = 'Hours';
    bool offersSelfPickup = true;
    bool offersDelivery = false;
    String? deliveryVehicle;
    final pickupAddressController = TextEditingController();
    double? pickupLat;
    double? pickupLng;
    String selectedCategory = 'Vegetables';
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
                        const Text(
                          'Post New Harvest Produce',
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
                      decoration: const InputDecoration(
                        labelText: 'Produce/Crop Name',
                        hintText: 'e.g. Traditional Organic Bario Red Rice',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      value: selectedCategory,
                      decoration: const InputDecoration(
                        labelText: 'Category',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: const ['Grains', 'Spices', 'Vegetables', 'Fruits', 'Other']
                          .map((cat) => DropdownMenuItem(value: cat, child: Text(cat)))
                          .toList(),
                      onChanged: (val) {
                        if (val != null) setStateState(() => selectedCategory = val);
                      },
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: priceController,
                            keyboardType: TextInputType.number,
                            enabled: !isFree,
                            decoration: InputDecoration(
                              labelText: isFree ? 'Price (FREE)' : 'Price (RM/kg)',
                              hintText: isFree ? '0.00' : 'e.g. 18.50',
                              border: const OutlineInputBorder(),
                              isDense: true,
                              prefixText: isFree ? null : 'RM ',
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextField(
                            controller: stockController,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Stock (kg)',
                              hintText: 'e.g. 500',
                              border: OutlineInputBorder(),
                              isDense: true,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        SizedBox(
                          height: 24,
                          width: 24,
                          child: Checkbox(
                            value: isFree,
                            activeColor: const Color(0xFF059669),
                            onChanged: (val) {
                              setStateState(() {
                                isFree = val ?? false;
                                if (isFree) {
                                  priceController.text = '0.00';
                                } else if (priceController.text == '0.00' || priceController.text == '0') {
                                  priceController.text = '10.00';
                                }
                              });
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        GestureDetector(
                          onTap: () {
                            setStateState(() {
                              isFree = !isFree;
                              if (isFree) {
                                priceController.text = '0.00';
                              } else if (priceController.text == '0.00' || priceController.text == '0') {
                                priceController.text = '10.00';
                              }
                            });
                          },
                          child: const Text(
                            'Set as FREE Produce (RM 0.00)',
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF059669)),
                          ),
                        ),
                      ],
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
                                  'Limited Time Sales / Post Duration',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12,
                                    color: isLimitedTime ? const Color(0xFF92400E) : const Color(0xFF334155),
                                  ),
                                ),
                              ),
                              Switch(
                                value: isLimitedTime,
                                activeColor: const Color(0xFFD97706),
                                onChanged: (val) {
                                  setStateState(() {
                                    isLimitedTime = val;
                                  });
                                },
                              ),
                            ],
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
                                    decoration: const InputDecoration(
                                      labelText: 'Posting Duration',
                                      hintText: 'e.g. 24 or 3',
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
                                    value: durationUnit,
                                    decoration: const InputDecoration(
                                      labelText: 'Unit',
                                      border: OutlineInputBorder(),
                                      isDense: true,
                                      contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                    ),
                                    items: const [
                                      DropdownMenuItem(value: 'Hours', child: Text('Hours', style: TextStyle(fontSize: 12))),
                                      DropdownMenuItem(value: 'Days', child: Text('Days', style: TextStyle(fontSize: 12))),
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
                              'Item will highlight as a special deal for ${durationController.text.trim()} ${durationUnit}.',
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
                            ? 'Select it on the map: deliveries start here and the fee is based on the road distance.'
                                '${offersSelfPickup ? ' Self-pickup buyers will see this address.' : ''}'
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
                      decoration: const InputDecoration(
                        labelText: 'Add tags (space-separated)',
                        hintText: 'e.g. #organicharvest #localfood #bario',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Crop Display Image (Upload photo)',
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
                                    '✓ $pickedFileName selected!',
                                    style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                                  ),
                                ),
                              )
                            : Column(
                                children: [
                                  const Icon(LucideIcons.camera, color: Color(0xFF059669), size: 28),
                                  const SizedBox(height: 8),
                                  const Text(
                                    'Upload photo from phone camera or gallery',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 11,
                                      color: Color(0xFF334155),
                                    ),
                                  ),
                                  const Text(
                                    'Tap to take a photo or choose one from your gallery',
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
                            const SnackBar(
                              content: Text('Choose at least one option: self-pickup or delivery.'),
                              backgroundColor: Colors.red,
                            ),
                          );
                          return;
                        }
                        if (offersDelivery && deliveryVehicle == null) {
                          showCenterNotice(context,
                            const SnackBar(
                              content: Text('Delivery needs your delivery vehicle. Choose the vehicle you deliver with.'),
                              backgroundColor: Colors.red,
                            ),
                          );
                          return;
                        }
                        if (offersDelivery && pickupLat == null) {
                          showCenterNotice(context,
                            const SnackBar(
                              content: Text('Delivery needs your farm location. Tap "Select on Map" so the delivery fee can be worked out.'),
                              backgroundColor: Colors.red,
                            ),
                          );
                          return;
                        }
                        if (offersSelfPickup && pickupAddressController.text.trim().isEmpty && pickupLat == null) {
                          showCenterNotice(context, 
                            const SnackBar(
                              content: Text('Self-pickup needs a pickup address. Type it in or select the location on the map.'),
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
                        final String farmerName = widget.userName ?? 'My Farm (You)';

                        if (farmerEmail.isEmpty) {
                          showCenterNotice(context, 
                            const SnackBar(
                              content: Text('Could not identify your account. Please log in again.'),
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
                            'price': price,
                            'stock': stock,
                            'tags': tags,
                            'imageUrl': imageUrl,
                            'isFree': isFree,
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
                          final dealSuffix = isLimitedTime ? ', $durVal $durationUnit deal' : '';
                          final priceLabel = isFree ? 'FREE' : 'RM ${price.toStringAsFixed(2)}/kg';

                          if (!mounted) return;
                          setState(() {
                            _myListings.insert(0, listing);
                            _notifications.insert(0, {
                              'id': 'fn-add-${DateTime.now().millisecondsSinceEpoch}',
                              'title': 'Listing Registered',
                              'message': 'Successfully listed ${nameController.text} ($priceLabel$dealSuffix).',
                              'time': 'Just now',
                              'isRead': false,
                              'type': 'success'
                            });
                          });
                          _loadMarketplaceListings();
                          Navigator.pop(bc);
                          showCenterNotice(this.context, 
                            SnackBar(
                              content: Text('${nameController.text} posted successfully!'),
                              backgroundColor: const Color(0xFF059669),
                            ),
                          );
                        } catch (e) {
                          if (!mounted) return;
                          setStateState(() => isSubmitting = false);
                          showCenterNotice(this.context, 
                            SnackBar(
                              content: Text(e is ApiException ? e.message : 'Failed to post listing. Please try again.'),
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
                          : const Text('Post New Produce', style: TextStyle(fontWeight: FontWeight.bold)),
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
                            ? [BoxShadow(color: Colors.black.withOpacity(0.06), blurRadius: 4, offset: const Offset(0, 1))]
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
                            'My Contract (${_myContracts.length})',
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
                            ? [BoxShadow(color: Colors.black.withOpacity(0.06), blurRadius: 4, offset: const Offset(0, 1))]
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
                            'My Order (${_myOrders.length})',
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
                            Text(_ordersError!, textAlign: TextAlign.center, style: const TextStyle(color: Colors.grey)),
                            const SizedBox(height: 8),
                            TextButton(onPressed: _loadOrders, child: const Text('Retry')),
                          ],
                        ),
                      ),
                    )
                  : _contractsSubTabNavIndex == 0
                      ? _buildSalesContractsView()
                      : _buildFarmerOrdersView(),
        ),
      ],
    );
  }

  Widget _buildSalesContractsView() {
    // Contracts that finished every step (Arrived / Picked Up) move to History.
    final active = _myContracts.where((o) => !_isOrderCompleted(o)).toList();
    final completed = _myContracts.where(_isOrderCompleted).toList();

    if (_myContracts.isEmpty) {
      return RefreshIndicator(
        onRefresh: _loadOrders,
        child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16.0),
        children: [
          _buildEarningsCard(),
          const SizedBox(height: 48),
          const Icon(LucideIcons.fileCheck, size: 48, color: Color(0xFFCBD5E1)),
          const SizedBox(height: 12),
          const Text('No Sales Contracts Active', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Color(0xFF0F172A))),
          const SizedBox(height: 6),
          const Text('When a buyer accepts a deal you proposed in chat, or orders your listing, the order appears here.', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: Colors.grey)),
        ],
      ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadOrders,
      child: ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16.0),
      children: [
        _buildEarningsCard(),
        const SizedBox(height: 14),
        Row(
          children: [
            const Expanded(
              child: Text(
                'MY SALES & SUPPLY CONTRACTS',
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
                '${active.length} Active',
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
                const Text('No active contracts', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Color(0xFF0F172A))),
                const SizedBox(height: 4),
                Text(
                  'All ${completed.length} of your contracts are completed. Tap History to see them.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 11, color: Colors.grey),
                ),
              ],
            ),
          ),
        ...active.map((ord) => _buildContractCard(ord)),
      ],
    ),
    );
  }

  /// One sales contract card for "My Contract" and the contract History page.
  /// [update] replaces setState so rating / review taps also rebuild History.
  Widget _buildContractCard(Map<String, dynamic> ord, {void Function(VoidCallback fn)? update}) {
    final void Function(VoidCallback fn) refresh = update ?? setState;
    final isDelivered = _isOrderCompleted(ord);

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
                'CONTRACT #${ord['id']}',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, fontFamily: 'monospace', color: Color(0xFF0F172A)),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: isDelivered ? const Color(0xFFECFDF5) : const Color(0xFFFFFBEB),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  ord['status'],
                  style: TextStyle(
                    color: isDelivered ? const Color(0xFF059669) : const Color(0xFFD97706),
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
                      ord['cropName'],
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Color(0xFF0F172A)),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Buyer: ${ord['buyer'] ?? 'Buyer'} • ${ord['quantity']} ${ord['unit'] ?? 'kg'}',
                      style: const TextStyle(color: Color(0xFF2563EB), fontWeight: FontWeight.w600, fontSize: 11),
                    ),
                  ],
                ),
              ),
              Text(
                'RM ${ord['price'].toStringAsFixed(2)}',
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
                  ord['method'] != null ? ord['address'] : 'Deliver to: ${ord['address']}',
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
                  label: const Text(
                    'View Trade Invoice',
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
                  label: const Text(
                    'Transaction History',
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
                    const Text('⭐ Farm Rating for Buyer logged:', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF166534))),
                    const SizedBox(height: 2),
                    Row(
                      children: List.generate(ord['buyerRating'], (i) => const Icon(Icons.star, color: Colors.amber, size: 14)),
                    ),
                    const SizedBox(height: 4),
                    Text('"${ord['buyerFeedback']}"', style: const TextStyle(fontSize: 10, fontStyle: FontStyle.italic, color: Colors.grey)),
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
                    const Text('Give Rating and Feedback to Buyer', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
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
                      decoration: const InputDecoration(
                        hintText: 'Type your custom feedback here...',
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
                        child: const Text('Submit Review', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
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

  Widget _buildFarmerOrdersView() {
    // Orders that finished every step (Arrived / Picked Up) move to History.
    final active = _myOrders.where((o) => !_isOrderCompleted(o)).toList();
    final completed = _myOrders.where(_isOrderCompleted).toList();

    if (_myOrders.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(LucideIcons.shoppingBag, size: 48, color: Color(0xFFCBD5E1)),
              const SizedBox(height: 12),
              const Text('No Purchase Orders Yet', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Color(0xFF0F172A))),
              const SizedBox(height: 6),
              const Text('Crops and produce you buy from other farmers in the marketplace will be listed here.', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: Colors.grey)),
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
                label: const Text('Browse Crops Marketplace', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
              )
            ],
          ),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.all(16.0),
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'MY PURCHASES FROM OTHER FARMS',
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
                '${active.length} Active',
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
                const Text('No active orders', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Color(0xFF0F172A))),
                const SizedBox(height: 4),
                Text(
                  'All ${completed.length} of your orders are completed. Tap History to see them.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 11, color: Colors.grey),
                ),
              ],
            ),
          ),
        ...active.map((ord) => _buildPurchaseOrderCard(ord)),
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
      label: Text('History ($count)', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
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
                title: Text(asSeller ? 'Contract History' : 'Order History',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
              ),
              body: completed.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(LucideIcons.history, size: 48, color: Color(0xFFCBD5E1)),
                            const SizedBox(height: 12),
                            Text(asSeller ? 'No completed contracts yet' : 'No completed orders yet',
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Color(0xFF0F172A))),
                            const SizedBox(height: 6),
                            Text(
                              '${asSeller ? 'Contracts' : 'Orders'} move here once the buyer confirms receiving or picking them up.',
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontSize: 12, color: Colors.grey),
                            ),
                          ],
                        ),
                      ),
                    )
                  : ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                asSeller ? 'COMPLETED CONTRACTS' : 'COMPLETED ORDERS',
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
                                '${completed.length} Completed • RM ${totalAmount.toStringAsFixed(2)} ${asSeller ? 'earned' : 'spent'}',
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
                                        'Order ${focused['status'] == 'Picked Up' ? 'picked up' : 'received'}: ${focused['cropName']}',
                                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Color(0xFF92400E)),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        asSeller
                                            ? 'How was ${focused['buyer'] ?? 'the buyer'} as a buyer? Leave a rating and feedback below.'
                                            : 'How was your order from ${focused['farmer'] ?? 'the seller'}? Leave a rating and feedback below.',
                                        style: const TextStyle(fontSize: 10, color: Color(0xFFB45309)),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ...completed.map((ord) {
                          void update(VoidCallback fn) {
                            setState(fn);
                            setPage(() {});
                          }

                          return asSeller
                              ? _buildContractCard(ord, update: update)
                              : _buildPurchaseOrderCard(ord, update: update);
                        }),
                      ],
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
                'ORDER #${ord['id']}',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, fontFamily: 'monospace', color: Color(0xFF0F172A)),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: isDelivered ? const Color(0xFFECFDF5) : const Color(0xFFFFFBEB),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  ord['status'],
                  style: TextStyle(
                    color: isDelivered ? const Color(0xFF059669) : const Color(0xFFD97706),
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
                      ord['cropName'],
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Color(0xFF0F172A)),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Purchased from: ${ord['farmer'] ?? 'Other Farmer'} • ${ord['quantity']} ${ord['unit'] ?? 'kg'}',
                      style: const TextStyle(color: Color(0xFF059669), fontWeight: FontWeight.w600, fontSize: 11),
                    ),
                  ],
                ),
              ),
              Text(
                'RM ${ord['price'].toStringAsFixed(2)}',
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
                  ord['method'] != null ? ord['address'] : 'Delivery Address: ${ord['address']}',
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
                  label: const Text(
                    'View Purchase Invoice',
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
                  label: const Text(
                    'Transaction History',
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
          _buildOrderProgress(ord, isSeller: false),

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
                    const Text('⭐ Rating for Seller logged:', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF166534))),
                    const SizedBox(height: 2),
                    Row(
                      children: List.generate(ord['sellerRating'], (i) => const Icon(Icons.star, color: Colors.amber, size: 14)),
                    ),
                    const SizedBox(height: 4),
                    Text('"${ord['sellerFeedback']}"', style: const TextStyle(fontSize: 10, fontStyle: FontStyle.italic, color: Colors.grey)),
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
                    const Text('Give Rating and Feedback to Seller', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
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
                      decoration: const InputDecoration(
                        hintText: 'Type your feedback about the seller here...',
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
                        child: const Text('Submit Review', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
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
                          const Text(
                            'SwkHarvest',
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
                  const Center(
                    child: Text(
                      'OFFICIAL DIGITAL TRADE INVOICE',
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
                          const Text('INVOICE NO', style: TextStyle(fontSize: 8, color: Colors.grey, fontWeight: FontWeight.bold)),
                          Text(orderId, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11, fontFamily: 'monospace')),
                        ],
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          const Text('DATE ISSUED', style: TextStyle(fontSize: 8, color: Colors.grey, fontWeight: FontWeight.bold)),
                          Text(dateStr, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11)),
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
                        const Text('SUPPLIER (SENDER)', style: TextStyle(fontSize: 8, color: Color(0xFF059669), fontWeight: FontWeight.bold)),
                        const SizedBox(height: 2),
                        Text(farmerName, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11)),
                        const Text('Registered Highlands', style: TextStyle(fontSize: 9, color: Colors.grey)),
                        const Divider(height: 12),
                        const Text('RECIPIENT (BUYER)', style: TextStyle(fontSize: 8, color: Color(0xFF1D4ED8), fontWeight: FontWeight.bold)),
                        const SizedBox(height: 2),
                        Text(buyerName, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11)),
                        Text(ord['address'] ?? 'Sarawak Agro Depot', style: const TextStyle(fontSize: 9, color: Colors.grey)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 15),
                  const Text('ORDERED ITEMS', style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Colors.grey)),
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
                            children: const [
                              Expanded(child: Text('Crop Produce', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 9))),
                              Text('Qty', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 9)),
                              SizedBox(width: 40, child: Text('Rate', textAlign: TextAlign.right, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 9))),
                              SizedBox(width: 60, child: Text('Subtotal', textAlign: TextAlign.right, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 9))),
                            ],
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(child: Text(ord['cropName'] ?? '', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w500))),
                              Text('${qty}kg', style: const TextStyle(fontSize: 10)),
                              SizedBox(width: 40, child: Text('RM${unitPrice.toStringAsFixed(2)}', textAlign: TextAlign.right, style: const TextStyle(fontSize: 10))),
                              SizedBox(width: 60, child: Text('RM${itemPrice.toStringAsFixed(2)}', textAlign: TextAlign.right, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold))),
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
                          const Text('GOVERNMENT TAX', style: TextStyle(fontSize: 8, color: Colors.grey, fontWeight: FontWeight.bold)),
                          const Text('SST 0% Exempted', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 10, color: Color(0xFF059669))),
                        ],
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          const Text('TOTAL AMOUNT DUE', style: TextStyle(fontSize: 8, color: Colors.grey, fontWeight: FontWeight.bold)),
                          Text('RM ${itemPrice.toStringAsFixed(2)}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Color(0xFF059669))),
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
                      children: const [
                        Icon(LucideIcons.shieldCheck, size: 12, color: Color(0xFF1D4ED8)),
                        SizedBox(width: 4),
                        Text(
                          'Verified on Sarawak Agro Digital Trust Ledger',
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
                          const SnackBar(
                            content: Text('📥 PDF Invoice downloaded successfully to device downloads!'),
                            backgroundColor: Color(0xFF059669),
                          ),
                        );
                      },
                      icon: const Icon(LucideIcons.download, size: 12),
                      label: const Text('Save Offline Invoice (PDF)', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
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
  bool _canProgress(Map<String, dynamic> ord) => ord['paymentStatus'] == 'paid' || _isCashOrder(ord);

  /// True once the order finished its last step: the buyer confirmed
  /// receiving / picking up the goods, and for cash orders the seller also
  /// confirmed collecting the cash.
  bool _isOrderCompleted(Map<String, dynamic> ord) =>
      ord['status'] == 'Delivered' || ord['status'] == _statusFlow(ord).last;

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
      showCenterNotice(context, SnackBar(content: Text(e.toString()), backgroundColor: Colors.red));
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
      showCenterNotice(context, const SnackBar(content: Text('Could not open the Stripe payment page.'), backgroundColor: Colors.red));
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
        content: Text(paid == true
            ? 'Payment received! The seller can now prepare your order.'
            : 'Payment not completed yet. You can pay any time with Pay Now in My Order.'),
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
    final feeNote = fee > 0 ? ' (after RM ${fee.toStringAsFixed(2)} SwkHarvest escrow fee)' : '';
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
              'RM ${amount.toStringAsFixed(2)} collected by you in cash'
              '${releasedAt != null ? ' • ${_fmtDateTime(releasedAt)}' : ''}',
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
            released
                ? 'RM ${amount.toStringAsFixed(2)} released to you$feeNote'
                    '${releasedAt != null ? ' • ${_fmtDateTime(releasedAt)}' : ''}'
                : 'RM ${amount.toStringAsFixed(2)}$feeNote is held until the buyer confirms '
                    '${_isPickupOrder(ord) ? 'the pickup' : 'receiving the order'}.',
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
                    Text(label, style: const TextStyle(fontSize: 8, fontWeight: FontWeight.bold, color: Color(0xFF94A3B8))),
                  ],
                ),
                const SizedBox(height: 2),
                Text('RM ${amount.toStringAsFixed(2)}', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: color)),
                Text('$count order${count == 1 ? '' : 's'}', style: const TextStyle(fontSize: 9, color: Colors.grey)),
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
              const Expanded(
                child: Text('My Earnings', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF0F172A))),
              ),
              if (_ordersLoadedAt != null)
                Text(
                  'Updated ${_ordersLoadedAt!.hour.toString().padLeft(2, '0')}:'
                  '${_ordersLoadedAt!.minute.toString().padLeft(2, '0')}:'
                  '${_ordersLoadedAt!.second.toString().padLeft(2, '0')}',
                  style: const TextStyle(fontSize: 9, color: Colors.grey),
                ),
              IconButton(
                tooltip: 'Refresh',
                visualDensity: VisualDensity.compact,
                icon: const Icon(LucideIcons.refreshCw, size: 15, color: Color(0xFF059669)),
                onPressed: _loadOrders,
              ),
            ],
          ),
          const SizedBox(height: 2),
          const Text(
            'Online payments are held by SwkHarvest and released to you when the buyer confirms receiving or picking up the goods. '
            'Cash orders count once you confirm the cash was collected.',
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
                    'RM ${cashDue.toStringAsFixed(2)} to collect in cash • $cashCount order${cashCount == 1 ? '' : 's'}',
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

    if (ord['paymentStatus'] == 'paid') {
      final method = (ord['paymentMethod'] ?? '').toString();
      final paidAt = ord['paidAt'] as DateTime?;
      final paidLine = Row(
        children: [
          const Icon(LucideIcons.badgeCheck, size: 14, color: Color(0xFF059669)),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              'Paid RM ${((ord['amountPaid'] as num?) ?? amount).toStringAsFixed(2)}'
              '${method.isNotEmpty ? ' • $method' : ''}'
              '${paidAt != null ? ' • ${_fmtDateTime(paidAt)}' : ''}',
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
                    'Your payment is held by SwkHarvest and released to the seller only after you confirm '
                    '${_isPickupOrder(ord) ? 'the pickup' : 'receiving your order'}.',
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
                    'Cash ${_isPickupOrder(ord) ? 'at pickup' : 'on delivery'}',
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF1E40AF)),
                  ),
                  Text(
                    isSeller
                        ? 'Collect RM ${amount.toStringAsFixed(2)} in cash from the buyer $where, then confirm it here.'
                        : 'Pay RM ${amount.toStringAsFixed(2)} in cash to the seller $where.',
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
                  isSeller ? 'Waiting for buyer payment' : 'Payment pending',
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF92400E)),
                ),
                Text(
                  isSeller
                      ? 'RM ${amount.toStringAsFixed(2)} • You can start preparing once it is paid.'
                      : 'RM ${amount.toStringAsFixed(2)} • Pay securely with Stripe to start your order.',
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
              label: const Text('Pay Now', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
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
              ? 'Only confirm once you have the ${ord['cropName'] ?? 'produce'} and have paid $amount in cash to the seller. '
                  'The seller will then confirm they collected the cash. This cannot be undone.'
              : 'Only confirm once you have the ${ord['cropName'] ?? 'produce'} and checked it. '
                  'Your payment will then be released to the seller. This cannot be undone.',
          cash ? 'Yes, received & paid' : 'Yes, I received it',
        ),
      'Picked Up' when cash => (
          'Confirm pickup and cash payment?',
          'Only confirm once you have collected the ${ord['cropName'] ?? 'produce'} and paid $amount in cash to the seller. '
              'Next you will take a photo as proof.',
          'Yes, picked up & paid',
        ),
      _ when next == _cashStep => (
          'Confirm you collected the cash?',
          'Only confirm once the buyer has paid you $amount in cash. This completes the order and cannot be undone.',
          'Yes, cash collected',
        ),
      _ => null,
    };
    if (confirmText != null) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(confirmText.$1),
          content: Text(confirmText.$2),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Not yet')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF059669), foregroundColor: Colors.white),
              onPressed: () => Navigator.pop(c, true),
              child: Text(confirmText.$3),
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
          content: Text(next == _cashStep
              ? 'Cash payment confirmed. Order completed.'
              : next == 'Received' && cash
                  ? 'Thanks! Order confirmed as received. Waiting for the seller to confirm the cash.'
              : next == 'Received'
              ? 'Thanks! Order confirmed as received. Payment released to the seller.'
              : needsPhoto
                  ? 'Proof photo saved. Order marked as $next.'
                  : 'Order marked as $next.'),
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
        SnackBar(content: Text(e.toString()), backgroundColor: Colors.red),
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
                  Expanded(child: Text(caption ?? 'Proof photo', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold))),
                  TextButton(onPressed: () => Navigator.pop(c), child: const Text('Close')),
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
                isPickup ? 'SELF-PICKUP PROGRESS' : 'DELIVERY PROGRESS',
                style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF64748B), letterSpacing: 0.8),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: proofProvider != null ? const Color(0xFFD1FAE5) : const Color(0xFFFEE2E2),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  proofProvider != null ? 'Photo proof attached' : 'No proof yet',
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
                        flow[i],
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
                title: 'DELIVER TO',
                address: ord['deliveryAddress'].toString(),
                lat: ord['deliveryLat'] as double?,
                lng: ord['deliveryLng'] as double?,
                note: 'Buyer: ${ord['buyer'] ?? 'Buyer'}',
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
                    const Expanded(
                      child: Text(
                        'No delivery address yet. Ask the buyer where to deliver.',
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
                        label: const Text('Chat', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFFB45309))),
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
          if (proofProvider != null) ...[
            const SizedBox(height: 10),
            InkWell(
              onTap: () => _showProofImage(
                context,
                proof!,
                caption: '${isPickup ? 'Pickup' : 'Arrival'} proof • ${ord['proofAt'] != null ? _fmtDateTime(ord['proofAt']) : ''}',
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
                          isPickup ? 'Pickup proof photo' : 'Arrival proof photo',
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.black87),
                        ),
                        Text(
                          '${ord['proofAt'] != null ? _fmtDateTime(ord['proofAt']) : ''} • Tap to view',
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
                    next == _cashStep
                        ? 'Confirm Cash Collected'
                        : next == 'Received'
                        ? (_isCashOrder(ord) ? 'Confirm Received & Cash Paid' : 'Confirm Order Received')
                        : !isSeller
                            ? 'I Have Picked Up (Take Photo Proof)'
                            : nextNeedsPhoto
                                ? 'Mark as $next (Take Photo Proof)'
                                : 'Mark as $next',
                    style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold),
                  ),
                ),
              )
            else
              Text(
                isSeller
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
                            : 'The seller is preparing your order.',
                style: const TextStyle(fontSize: 10, color: Colors.grey),
              ),
            if (!isSeller && ord['status'] == 'Arrived') ...[
              const SizedBox(height: 6),
              Text(
                _isCashOrder(ord)
                    ? 'The seller says your order has arrived (see the photo above). Check the produce, pay the seller '
                        'RM ${((ord['price'] as num?) ?? 0).toDouble().toStringAsFixed(2)} in cash, then confirm.'
                    : 'The seller says your order has arrived (see the photo above). Check the produce, then confirm. '
                        'Your payment stays held until you confirm.',
                style: const TextStyle(fontSize: 10, color: Colors.grey),
              ),
            ],
            if (!isSeller && ord['status'] == 'Ready for Pickup') ...[
              const SizedBox(height: 6),
              const Text(
                'Your order is ready. After you collect it, take a photo of the produce to confirm the pickup.',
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
      'buyerName': ord['buyer'] ?? widget.userName ?? 'You',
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
        Text(text, style: TextStyle(fontSize: 8, color: color, fontWeight: FontWeight.bold));

    Widget detailRow(String title, String value) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: 90, child: Text(title, style: const TextStyle(fontSize: 9, color: Colors.grey))),
              Expanded(child: Text(value, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: Color(0xFF0F172A)))),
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
                      const Row(
                        children: [
                          Icon(LucideIcons.sprout, color: Color(0xFF059669), size: 20),
                          SizedBox(width: 6),
                          Text('SwkHarvest', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Color(0xFF059669))),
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
                  const Center(
                    child: Text(
                      'PURCHASE INVOICE',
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
                          Text(inv['invoiceNo'], style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11, fontFamily: 'monospace')),
                          const SizedBox(height: 6),
                          label('ORDER REF'),
                          Text('#${inv['orderNo']}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11, fontFamily: 'monospace')),
                        ],
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          label('DATE ISSUED'),
                          Text(inv['dateIssued'], style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11)),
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
                              inv['status'],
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
                        Text(inv['sellerName'], style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11)),
                        if (inv['sellerEmail'] != null)
                          Text(inv['sellerEmail'], style: const TextStyle(fontSize: 9, color: Colors.grey)),
                        const Divider(height: 12),
                        label('BILLED TO (YOU)', color: const Color(0xFF1D4ED8)),
                        const SizedBox(height: 2),
                        Text(inv['buyerName'], style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11)),
                        if (inv['buyerEmail'] != null)
                          Text(inv['buyerEmail'], style: const TextStyle(fontSize: 9, color: Colors.grey)),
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
                          child: const Row(
                            children: [
                              Expanded(child: Text('Crop Produce', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 9))),
                              SizedBox(width: 50, child: Text('Qty', textAlign: TextAlign.right, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 9))),
                              SizedBox(width: 70, child: Text('Rate', textAlign: TextAlign.right, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 9))),
                              SizedBox(width: 70, child: Text('Subtotal', textAlign: TextAlign.right, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 9))),
                            ],
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                          child: Row(
                            children: [
                              Expanded(child: Text(inv['item'], style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w500))),
                              SizedBox(width: 50, child: Text('${inv['qty']} ${inv['unit']}', textAlign: TextAlign.right, style: const TextStyle(fontSize: 10))),
                              SizedBox(
                                width: 70,
                                child: Text('RM${rate.toStringAsFixed(2)}/${inv['unit']}', textAlign: TextAlign.right, style: const TextStyle(fontSize: 10)),
                              ),
                              SizedBox(
                                width: 70,
                                child: Text('RM${subtotal.toStringAsFixed(2)}', textAlign: TextAlign.right, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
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
                                    const Expanded(child: Text('Logistics & Escrow Fee', style: TextStyle(fontSize: 10))),
                                    Text('RM${fee.toStringAsFixed(2)}', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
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
                          const Text('SST 0% Exempted', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 10, color: Color(0xFF059669))),
                        ],
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          label('TOTAL PAYABLE'),
                          Text('RM ${total.toStringAsFixed(2)}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Color(0xFF059669))),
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
                            SnackBar(content: Text('Could not create the PDF invoice: $e'), backgroundColor: Colors.red),
                          );
                        }
                      },
                      icon: const Icon(LucideIcons.download, size: 12),
                      label: const Text('Save Invoice (PDF)', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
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
                              const Text(
                                'Transaction & Payment Tracking',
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
                                Text('ORDER #${orderId}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11, fontFamily: 'monospace', color: Color(0xFF64748B))),
                                Text('RM ${itemPrice.toStringAsFixed(2)}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: Color(0xFF059669))),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Text('${ord['cropName']} (${qty}kg)', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Color(0xFF0F172A))),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: isDelivered ? const Color(0xFFFEF3C7) : const Color(0xFFDBEAFE),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    !isPaid
                                        ? (isCash ? 'CASH ${isPickup ? 'AT PICKUP' : 'ON DELIVERY'}' : 'AWAITING PAYMENT')
                                        : isDelivered
                                            ? 'COMPLETED'
                                            : 'PAID',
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
                                        isCash
                                            ? (isPaid ? 'PAYMENT: PAID IN CASH' : 'PAYMENT: CASH ${isPickup ? 'AT PICKUP' : 'ON DELIVERY'}')
                                            : !isPaid
                                            ? 'PAYMENT: AWAITING BUYER PAYMENT'
                                            : isDelivered
                                                ? 'PAYMENT: RELEASED TO SELLER'
                                                : 'PAYMENT: HELD UNTIL ${isPickup ? 'PICKUP' : 'DELIVERY'}',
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
                                    isCash
                                        ? (isPaid
                                            ? 'Order completed! The buyer paid RM ${itemPrice.toStringAsFixed(2)} in cash and both sides confirmed.'
                                            : 'The buyer pays RM ${itemPrice.toStringAsFixed(2)} in cash ${isPickup ? 'at pickup' : 'on delivery'}. '
                                                'The order completes when the buyer confirms receiving the goods and the seller confirms collecting the cash.')
                                        : isDelivered && isPaid
                                        ? 'Order completed! The seller\'s share of RM ${_sellerAmountOf(ord).toStringAsFixed(2)} has been released to them.'
                                        : !isPaid
                                            ? 'RM ${itemPrice.toStringAsFixed(2)} has not been paid yet. The buyer pays securely with Stripe; the order starts once payment is received.'
                                            : 'Payment of RM ${itemPrice.toStringAsFixed(2)} is held by SwkHarvest. The seller receives their share only after the buyer confirms ${isPickup ? 'the pickup' : 'receiving the order'}.',
                                    style: const TextStyle(fontSize: 10, color: Color(0xFF334155), height: 1.35),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 16),
                      const Text('TRANSACTION LEDGER STEPS', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF64748B), letterSpacing: 0.5)),
                      const SizedBox(height: 10),

                      // Ledger timeline step 1
                      _buildTimelineItem(
                        title: isCash ? '1. Payment in Cash' : '1. Payment via Stripe',
                        subtitle: isCash
                            ? (isPaid
                                ? 'RM ${((ord['amountPaid'] as num?) ?? itemPrice).toStringAsFixed(2)} paid in cash'
                                : 'RM ${itemPrice.toStringAsFixed(2)} to be paid in cash ${isPickup ? 'at pickup' : 'on delivery'}')
                            : isPaid
                            ? 'RM ${((ord['amountPaid'] as num?) ?? itemPrice).toStringAsFixed(2)} paid'
                                '${(ord['paymentMethod'] ?? '').toString().isNotEmpty ? ' with ${ord['paymentMethod']}' : ''}'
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
                            'Preparing' => isSeller ? 'Seller is preparing the produce' : 'Seller ($farmerName) is preparing your order',
                            'Ready to Deliver' => 'Produce packed and ready to be sent out',
                            'On the Way' => 'Seller is delivering to ${ord['deliveryAddress'] ?? 'the buyer'}',
                            'Ready for Pickup' => 'Ready for collection at ${(ord['pickupLocation'] ?? '').toString().isNotEmpty ? ord['pickupLocation'] : 'the farm'}',
                            'Arrived' => 'Arrived at ${ord['deliveryAddress'] ?? 'the buyer'} • seller takes a photo as proof',
                            'Cash Collected' => isSeller
                                ? 'You confirm collecting the cash from $buyerName'
                                : 'Seller ($farmerName) confirms collecting your cash',
                            'Received' when isCash => isSeller
                                ? 'Buyer ($buyerName) confirms receiving the order and paying cash'
                                : 'You confirm receiving the order and paying cash',
                            'Received' => isSeller
                                ? 'Buyer ($buyerName) confirms receiving the order • payment released'
                                : 'You confirm receiving the order • payment released to the seller',
                            'Picked Up' => isSeller
                                ? 'Buyer ($buyerName) confirms pickup${isCash ? ' and paying cash' : ''} with a photo'
                                : 'You confirm the pickup${isCash ? ' and paying cash' : ''} with a photo',
                            _ => '',
                          };
                          return _buildTimelineItem(
                            title: '${i + 2}. ${flow[i]}',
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
                                      caption: '${isPickup ? 'Pickup' : 'Arrival'} proof • '
                                          '${ord['proofAt'] != null ? _fmtDateTime(ord['proofAt']) : ''}',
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
                                          const Text('Photo proof • tap to view',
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
                          title: '${flow.length + 2}. Payment Released to Seller',
                          subtitle: switch (state) {
                            'released' => 'RM ${share.toStringAsFixed(2)} released to ${isSeller ? 'you' : 'the seller'} '
                                'after the ${isPickup ? 'pickup' : 'delivery'}',
                            'held' => 'RM ${share.toStringAsFixed(2)} held until the buyer confirms ${isPickup ? 'the pickup' : 'receiving the order'}',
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
                          child: const Text('Close History', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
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
                      Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Color(0xFF0F172A))),
                      const SizedBox(height: 1),
                      Text(subtitle, style: const TextStyle(fontSize: 9, color: Colors.grey)),
                      Text(time, style: const TextStyle(fontSize: 9, color: Color(0xFF94A3B8))),
                      if (extra != null) extra,
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: statusBg,
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: statusColor.withOpacity(0.3)),
                  ),
                  child: Text(
                    statusText,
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
    final String userEmail = widget.userEmail ?? (isBusiness ? 'business@swkharvest.com' : 'farmer@swkharvest.com');
    final String userName = widget.userName ?? (isBusiness ? 'ProRestaurantXXX' : 'Ethan');
    final String userLoc = widget.userLoc ?? (isBusiness ? 'Kuching Commercial Hub' : 'Bario / Limbang Division');
    final String verificationCode = widget.verificationCode ?? (isBusiness ? 'SSM Reg: 202401009876 (1543210-X)' : 'MY-IC: 750412-13-5891');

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
                                    initialsOf(userName),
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
              Text(
                userName,
                textAlign: TextAlign.center,
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 20, color: Color(0xFF0F172A)),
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
                      isBusiness ? 'Business Enterprise Partner' : 'Personal',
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
        const Text(
          'ACCOUNT SPECIFICATIONS',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.grey, letterSpacing: 1.1),
        ),
        const SizedBox(height: 12),
        _buildProfileItem(LucideIcons.mail, 'Email Address', userEmail),
        _buildProfileItem(LucideIcons.mapPin, isBusiness ? 'Company Location / Hub' : 'Divisional Office', userLoc),
        _buildProfileItem(
          isBusiness ? LucideIcons.fileCheck : LucideIcons.shieldCheck,
          isBusiness ? 'SSM Business Credentials' : 'Official Credentials',
          verificationCode,
        ),
        _buildProfileItem(LucideIcons.calendar, 'Member Since', 'January 2025'),
        const SizedBox(height: 12),
        InkWell(
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => FeedbackDirectoryScreen(
                  isFarmer: true,
                  currentUserName: userName,
                ),
              ),
            );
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
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'View Feedback & Ratings Directory',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF166534)),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'View and filter reviews given by trade partners',
                        style: TextStyle(fontSize: 10, color: Color(0xFF15803D)),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.arrow_forward_ios, size: 14, color: Colors.green.shade700),
              ],
            ),
          ),
        ),
        const SizedBox(height: 24),
        ElevatedButton.icon(
          onPressed: _handleLogout,
          icon: const Icon(LucideIcons.logOut, size: 16, color: Colors.white),
          label: const Text('Sign Out', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white)),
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

  Widget _buildProfileItem(IconData icon, String title, String value) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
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
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(fontSize: 10, color: Colors.grey, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _handleLogout() {
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (context) => const LoginScreen()),
      (Route<dynamic> route) => false,
    );
  }
}

class FeedbackDirectoryScreen extends StatefulWidget {
  final bool isFarmer;
  final String currentUserName;
  final String? targetUserName;

  const FeedbackDirectoryScreen({
    super.key,
    required this.isFarmer,
    required this.currentUserName,
    this.targetUserName,
  });

  @override
  State<FeedbackDirectoryScreen> createState() => _FeedbackDirectoryScreenState();
}

class _FeedbackDirectoryScreenState extends State<FeedbackDirectoryScreen> {
  String _timeFilter = 'all'; // 'all', 'today', 'week', 'month', 'selected'
  DateTime? _selectedDate;

  final List<Map<String, dynamic>> _mockReviews = [
    {
      'id': 'rev-1',
      'fromUser': 'Kuching Food Depot',
      'toUser': 'Ethan',
      'role': 'sourcing_partner',
      'rating': 5,
      'comment': 'Exceptional highland Bario red rice cargo! Pristine packaging and swift delivery.',
      'date': '2026-06-22',
    },
    {
      'id': 'rev-2',
      'fromUser': 'Miri Organic Wholesalers',
      'toUser': 'Ethan',
      'role': 'sourcing_partner',
      'rating': 4,
      'comment': 'Good fresh tubers supplied. Slightly delayed transit logistics, but high caliber crop as expected.',
      'date': '2026-06-18',
    },
    {
      'id': 'rev-3',
      'fromUser': 'Borneo Agro Exporters',
      'toUser': 'Douglas Panyau',
      'role': 'sourcing_partner',
      'rating': 5,
      'comment': 'Superb midin ferns, extremely crisp. Highly dependable grower from Limbang.',
      'date': '2026-06-14',
    },
    {
      'id': 'rev-4',
      'fromUser': 'Ethan',
      'toUser': 'Kuching Food Terminal',
      'role': 'farmer',
      'rating': 5,
      'comment': 'Excellent prompt escrow release. Clear delivery terminal coordinates.',
      'date': '2026-06-22',
    },
    {
      'id': 'rev-5',
      'fromUser': 'Douglas Panyau',
      'toUser': 'Miri Organic Wholesalers',
      'role': 'farmer',
      'rating': 5,
      'comment': 'Smooth negotiations, pleasant trading support staff.',
      'date': '2026-05-15',
    },
    {
      'id': 'rev-6',
      'fromUser': 'Ethan',
      'toUser': 'Evelyn Wong',
      'role': 'farmer',
      'rating': 5,
      'comment': 'Very systematic trading partner. Escrow contract authorized instant verification.',
      'date': '2026-06-22',
    },
    {
      'id': 'rev-7',
      'fromUser': 'Douglas Panyau',
      'toUser': 'Evelyn Wong',
      'role': 'farmer',
      'rating': 4,
      'comment': 'Professional procurement, clear logistics advice.',
      'date': '2026-06-16',
    },
    {
      'id': 'rev-8',
      'fromUser': 'Kuching Food Depot',
      'toUser': 'Ethan',
      'role': 'sourcing_partner',
      'rating': 5,
      'comment': 'Premium white pepper of outstanding flavor density. Best organic source as certified by Sarawak Direct.',
      'date': '2026-05-20',
    }
  ];

  @override
  Widget build(BuildContext context) {
    final userReviews = _mockReviews.where((rev) {
      if (widget.targetUserName != null) {
        return rev['toUser'] == widget.targetUserName || rev['fromUser'] == widget.targetUserName;
      }
      if (widget.isFarmer) {
        return rev['toUser'] == 'Ethan' || rev['role'] == 'sourcing_partner';
      } else {
        return rev['toUser'] == 'Evelyn Wong' || rev['toUser'] == 'Kuching Food Terminal' || rev['role'] == 'farmer';
      }
    }).toList();

    final now = DateTime(2026, 6, 22);
    final filteredReviews = userReviews.where((rev) {
      final revDate = DateTime.parse(rev['date']);
      
      if (_timeFilter == 'today') {
        return revDate.year == now.year && revDate.month == now.month && revDate.day == now.day;
      } else if (_timeFilter == 'week') {
        int diffDays = now.difference(revDate).inDays;
        return diffDays >= 0 && diffDays <= 7;
      } else if (_timeFilter == 'month') {
        int diffDays = now.difference(revDate).inDays;
        return diffDays >= 0 && diffDays <= 30;
      } else if (_timeFilter == 'selected' && _selectedDate != null) {
        return revDate.year == _selectedDate!.year && 
               revDate.month == _selectedDate!.month && 
               revDate.day == _selectedDate!.day;
      }
      return true;
    }).toList();

    double avgRating = 0.0;
    if (filteredReviews.isNotEmpty) {
      int sum = 0;
      for (var r in filteredReviews) {
        sum += (r['rating'] as int);
      }
      avgRating = sum / filteredReviews.length;
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF1F5F9),
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF0F172A),
        elevation: 0,
        title: Text(
          widget.targetUserName != null
              ? 'Feedbacks: ${widget.targetUserName}'
              : (widget.isFarmer ? 'Reviews & Feedback' : 'Reviews Directory'),
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1.0),
          child: Divider(color: Colors.grey.shade200, height: 1.0),
        ),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildMetricsHeader(filteredReviews.length, avgRating),
          _buildFilterTabs(context),
          Expanded(
            child: filteredReviews.isEmpty
                ? _buildEmptyState()
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    itemCount: filteredReviews.length,
                    itemBuilder: (context, idx) {
                      return _buildReviewTile(filteredReviews[idx]);
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildMetricsHeader(int count, double avg) {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.all(16),
      margin: const EdgeInsets.only(bottom: 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.isFarmer ? 'MY REPUTATION INDEX' : 'SOURCING TRUST INDEX',
                style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.grey, letterSpacing: 0.8),
              ),
              const SizedBox(height: 4),
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    count > 0 ? avg.toStringAsFixed(1) : '5.0',
                    style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                  ),
                  const SizedBox(width: 4),
                  Row(
                    children: List.generate(5, (index) {
                      return Icon(
                        index < avg.round() ? Icons.star : Icons.star_border,
                        color: Colors.amber,
                        size: 16,
                      );
                    }),
                  ),
                ],
              )
            ],
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFFECFDF5),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xFFA7F3D0)),
            ),
            child: Column(
              children: [
                Text(
                  '$count Reviews',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF047857)),
                ),
                const Text(
                  '100% Legit Logs',
                  style: TextStyle(fontSize: 9, color: Color(0xFF059669)),
                )
              ],
            ),
          )
        ],
      ),
    );
  }

  Widget _buildFilterTabs(BuildContext context) {
    return SizedBox(
      height: 38,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        children: [
          _buildTab('All Time', 'all'),
          _buildTab('Today', 'today'),
          _buildTab('This Week', 'week'),
          _buildTab('This Month', 'month'),
          _buildSelectedTabButton(context),
        ],
      ),
    );
  }

  Widget _buildTab(String label, String filterKey) {
    final isSelected = _timeFilter == filterKey;
    return GestureDetector(
      onTap: () {
        setState(() {
          _timeFilter = filterKey;
        });
      },
      child: Container(
        margin: const EdgeInsets.only(right: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF059669) : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: isSelected ? const Color(0xFF059669) : const Color(0xFFCBD5E1)),
        ),
        child: Center(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.bold,
              color: isSelected ? Colors.white : const Color(0xFF475569),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSelectedTabButton(BuildContext context) {
    String label = 'Select Date...';
    if (_timeFilter == 'selected' && _selectedDate != null) {
      label = '${_selectedDate!.year}-${_selectedDate!.month.toString().padLeft(2, '0')}-${_selectedDate!.day.toString().padLeft(2, '0')}';
    }
    final isSelected = _timeFilter == 'selected';

    return GestureDetector(
      onTap: () async {
        final DateTime? picked = await showDatePicker(
          context: context,
          initialDate: DateTime(2026, 6, 22),
          firstDate: DateTime(2025, 1, 1),
          lastDate: DateTime(2027, 12, 31),
        );
        if (picked != null) {
          setState(() {
            _selectedDate = picked;
            _timeFilter = 'selected';
          });
        }
      },
      child: Container(
        margin: const EdgeInsets.only(right: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF0284C7) : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: isSelected ? const Color(0xFF0284C7) : const Color(0xFFCBD5E1)),
        ),
        child: Row(
          children: [
            Icon(LucideIcons.calendar, size: 12, color: isSelected ? Colors.white : const Color(0xFF475569)),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: isSelected ? Colors.white : const Color(0xFF475569),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(LucideIcons.lineChart, size: 40, color: Colors.grey[400]),
          const SizedBox(height: 12),
          const Text(
            'No reviews found for this time period',
            style: TextStyle(fontWeight: FontWeight.bold, color: Colors.grey, fontSize: 13),
          ),
          const SizedBox(height: 4),
          const Text(
            'Try switching date filters above',
            style: TextStyle(color: Colors.grey, fontSize: 11),
          ),
        ],
      ),
    );
  }

  Widget _buildReviewTile(Map<String, dynamic> rev) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                   Container(
                    width: 28,
                    height: 28,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      color: Color(0xFFF1F5F9),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      rev['fromUser'][0].toString().toUpperCase(),
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Color(0xFF475569)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        rev['fromUser'] ?? 'Trade Partner',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Color(0xFF0F172A)),
                      ),
                      Text(
                        'Role: ${rev['role'] == 'sourcing_partner' ? 'Buyer Terminal' : 'Local Grower'}',
                        style: const TextStyle(fontSize: 9, color: Colors.grey),
                      )
                    ],
                  ),
                ],
              ),
              Row(
                children: List.generate(5, (index) {
                  return Icon(
                    index < (rev['rating'] as int) ? Icons.star : Icons.star_border,
                    color: Colors.amber,
                    size: 12,
                  );
                }),
              )
            ],
          ),
          const SizedBox(height: 10),
          Text(
            '"${rev['comment']}"',
            style: const TextStyle(fontSize: 11.5, fontStyle: FontStyle.italic, color: Color(0xFF334155), height: 1.45),
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFFEFF6FF),
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: const Color(0xFFDBEAFE)),
                ),
                child: const Text(
                  '✓ VERIFIED TRADE LOG',
                  style: TextStyle(fontSize: 8, fontWeight: FontWeight.bold, color: Color(0xFF1D4ED8), letterSpacing: 0.3),
                ),
              ),
              Text(
                rev['date'],
                style: const TextStyle(fontSize: 9.5, color: Colors.grey, fontWeight: FontWeight.bold),
              )
            ],
          )
        ],
      ),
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
    this.title = 'Complete your payment',
    this.message,
    this.waitingText = 'Waiting for payment...',
    this.notYetText = 'Not paid yet - still waiting...',
    this.checkLabel = "I've paid - check now",
    this.laterLabel = 'Pay later',
    this.reopenLabel = 'Open payment page again',
  });

  final double amount;
  final String orderNo;
  final Future<bool> Function() checkPaid;
  final Future<bool> Function() onReopen;
  // Wording, so the same dialog can wait for other Stripe pages too.
  final String title;
  final String? message;
  final String waitingText;
  final String notYetText;
  final String checkLabel;
  final String laterLabel;
  final String reopenLabel;

  @override
  State<_PaymentWaitDialog> createState() => _PaymentWaitDialogState();
}

class _PaymentWaitDialogState extends State<_PaymentWaitDialog> {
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
              widget.title,
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Color(0xFF0F172A)),
            ),
            const SizedBox(height: 6),
            Text(
              widget.message ??
                  'Pay RM ${widget.amount.toStringAsFixed(2)} for order #${widget.orderNo} on the Stripe page that just opened. '
                      'This screen updates automatically once the payment goes through.',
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
                  _notYet ? widget.notYetText : widget.waitingText,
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
              child: Text(widget.checkLabel, style: const TextStyle(fontWeight: FontWeight.bold)),
            ),
            const SizedBox(height: 6),
            TextButton(
              onPressed: () => widget.onReopen(),
              child: Text(widget.reopenLabel, style: const TextStyle(fontSize: 12)),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(widget.laterLabel, style: const TextStyle(fontSize: 12, color: Colors.grey)),
            ),
          ],
        ),
      ),
    );
  }
}
