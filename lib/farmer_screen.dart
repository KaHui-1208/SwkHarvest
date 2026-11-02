import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'chat_screen.dart';
import 'login_screen.dart';
import 'notification_screen.dart';
import 'services/api_service.dart';
import 'user_profile_screen.dart';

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

class _FarmerScreenState extends State<FarmerScreen> {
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
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Profile photo updated'), backgroundColor: Color(0xFF059669)),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString()), backgroundColor: Colors.red),
      );
    } finally {
      if (mounted) setState(() => _isUploadingPhoto = false);
    }
  }

  @override
  void initState() {
    super.initState();
    _loadMyListings();
    _loadMyProfilePhoto();
    _loadMarketplaceListings();
    _loadRequests();
    _loadOrders();
  }

  // Loads this user's orders (sales and purchases) from the backend database.
  Future<void> _loadOrders() async {
    final email = widget.userEmail?.toLowerCase().trim() ?? '';
    if (email.isEmpty) {
      setState(() => _isLoadingOrders = false);
      return;
    }

    setState(() {
      _isLoadingOrders = _myContracts.isEmpty && _myOrders.isEmpty;
      _ordersError = null;
    });

    try {
      final orders = await ApiService.getOrders(email);
      if (!mounted) return;
      setState(() {
        _myContracts = [
          for (final o in orders)
            if (o['sellerEmail'] == email) _orderToCard(o),
        ];
        _myOrders = [
          for (final o in orders)
            if (o['buyerEmail'] == email) _orderToCard(o),
          // Keep marketplace orders placed this session (not saved to the database yet).
          ..._myOrders.where((o) => o['dbId'] == null),
        ];
        _isLoadingOrders = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _ordersError = e.toString();
        _isLoadingOrders = false;
      });
    }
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
      'address': '${isDelivery ? 'Delivery' : 'Self-collection'}${date == null ? '' : ' on ${fmt(date)}'}',
      'date': created == null ? 'Today' : fmt(created),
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
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Sourcing request deleted.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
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

  /// Opens the device's photo gallery, reads the picked image, and returns
  /// it as a `data:` URL (base64) along with the original file name. Returns
  /// null if the user cancelled the picker or the image was too large.
  Future<({String dataUrl, String name})?> _pickListingImage({
    double maxWidth = 1600,
    int imageQuality = 80,
  }) async {
    try {
      final XFile? picked = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: maxWidth,
        maxHeight: maxWidth,
        imageQuality: imageQuality,
      );
      if (picked == null) return null;

      final bytes = await picked.readAsBytes();

      // ~7MB raw cap keeps the base64 payload under the backend's 10MB limit
      if (bytes.lengthInBytes > 7 * 1024 * 1024) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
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
        ScaffoldMessenger.of(context).showSnackBar(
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
      ScaffoldMessenger.of(context).showSnackBar(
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
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('"${crop['name']}" listing deleted.'),
          backgroundColor: Colors.red,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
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
          // Pick up orders created from deals accepted since the last visit.
          if (index == 1) _loadOrders();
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
      ScaffoldMessenger.of(context).showSnackBar(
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
      ScaffoldMessenger.of(context).showSnackBar(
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

  void _showOrderPlacementSheet(BuildContext context, Map<String, dynamic> crop) {
    final qtyController = TextEditingController(text: '50');
    final addressController = TextEditingController(text: 'Kuching Port Cold Warehouse, Block 12');

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (bc) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            double qty = double.tryParse(qtyController.text) ?? 0.0;
            double rawPrice = qty * (crop['price'] as num).toDouble();
            double serviceFee = 20.0;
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

                    TextField(
                      controller: qtyController,
                      keyboardType: TextInputType.number,
                      onChanged: (val) => setSheetState(() {}),
                      decoration: const InputDecoration(
                        labelText: 'Sourcing Quantity (kg)',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 12),

                    TextField(
                      controller: addressController,
                      decoration: const InputDecoration(
                        labelText: 'Delivery Address / Storage Terminal',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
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
                              Text('RM ${serviceFee.toStringAsFixed(2)}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF065F46))),
                            ],
                          ),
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
                      onPressed: () {
                        if (qty <= 0) return;
                        final newOrderId = 'SWK-${3000 + _myOrders.length + 1}';
                        setState(() {
                          _myOrders.insert(0, {
                            'id': newOrderId,
                            'cropName': crop['name'],
                            'quantity': qty.toInt(),
                            'price': totalPrice,
                            'farmer': crop['farmer'],
                            'phoneNumber': '012-8899234',
                            'status': 'Preparing',
                            'address': addressController.text.trim().isEmpty ? 'Kuching Port Cold Warehouse' : addressController.text.trim(),
                            'date': 'Today'
                          });

                          _notifications.insert(0, {
                            'id': 'fn-order-${DateTime.now().millisecondsSinceEpoch}',
                            'title': '📦 Sourcing Order Placed',
                            'message': 'Order #$newOrderId placed for ${qty.toInt()}kg of ${crop['name']}. Contract active.',
                            'time': 'Just now',
                            'isRead': false,
                            'type': 'order'
                          });
                        });
                        Navigator.pop(bc);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('Order #$newOrderId for ${crop['name']} placed successfully! Check My Contracts tab.'),
                            backgroundColor: const Color(0xFF059669),
                          ),
                        );
                      },
                      child: const Text('Confirm Order & Authorize Escrow', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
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
                                      ScaffoldMessenger.of(context).showSnackBar(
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
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Please specify a title for the crop request.')),
                          );
                          return;
                        }
                        if (selectedDurationHours == null) {
                          ScaffoldMessenger.of(context).showSnackBar(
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
                          ScaffoldMessenger.of(this.context).showSnackBar(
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
                        ScaffoldMessenger.of(this.context).showSnackBar(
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
                          ScaffoldMessenger.of(this.context).showSnackBar(
                            SnackBar(content: Text(e.toString()), backgroundColor: Colors.red),
                          );
                          return;
                        }
                        if (!mounted) return;

                        setState(() => req.addAll(updated));

                        if (bc.mounted) Navigator.pop(bc);
                        ScaffoldMessenger.of(this.context).showSnackBar(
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
                        final img = await _pickListingImage();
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
                                    'Tap to choose a photo from your device',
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
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Choose at least one option: self-pickup or delivery.'),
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
                          ScaffoldMessenger.of(this.context).showSnackBar(
                            SnackBar(
                              content: Text('"${nameController.text}" updated successfully!'),
                              backgroundColor: const Color(0xFF059669),
                            ),
                          );
                        } catch (e) {
                          if (!mounted) return;
                          setStateState(() => isSubmitting = false);
                          ScaffoldMessenger.of(this.context).showSnackBar(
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
                        final img = await _pickListingImage();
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
                                    'Tap to choose a photo from your device',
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
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Choose at least one option: self-pickup or delivery.'),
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
                          ScaffoldMessenger.of(context).showSnackBar(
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
                          ScaffoldMessenger.of(this.context).showSnackBar(
                            SnackBar(
                              content: Text('${nameController.text} posted successfully!'),
                              backgroundColor: const Color(0xFF059669),
                            ),
                          );
                        } catch (e) {
                          if (!mounted) return;
                          setStateState(() => isSubmitting = false);
                          ScaffoldMessenger.of(this.context).showSnackBar(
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
    if (_myContracts.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(LucideIcons.fileCheck, size: 48, color: Color(0xFFCBD5E1)),
              const SizedBox(height: 12),
              const Text('No Sales Contracts Active', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Color(0xFF0F172A))),
              const SizedBox(height: 6),
              const Text('When a buyer accepts a deal you proposed in chat, the order appears here.', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: Colors.grey)),
            ],
          ),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.all(16.0),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'MY SALES & SUPPLY CONTRACTS',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.grey, letterSpacing: 1.1),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: const Color(0xFFECFDF5),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '${_myContracts.length} Active',
                style: const TextStyle(fontSize: 10, color: Color(0xFF059669), fontWeight: FontWeight.bold),
              ),
            )
          ],
        ),
        const SizedBox(height: 12),
        ..._myContracts.map((ord) {
          final isDelivered = ord['status'] == 'Delivered';
          final hasProof = ord['deliveryProofImg'] != null;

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
                // --- Contract Delivery Proof Mock Section (Farmer upload) ---
                Container(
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
                          const Text(
                            'CONTRACT DELIVERY PROOF',
                            style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF64748B), letterSpacing: 0.8),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: hasProof ? const Color(0xFFD1FAE5) : const Color(0xFFFEE2E2),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              hasProof ? 'Uploaded' : 'No Proof attached',
                              style: TextStyle(fontSize: 8, fontWeight: FontWeight.bold, color: hasProof ? const Color(0xFF065F46) : const Color(0xFF991B1B)),
                            ),
                          )
                        ],
                      ),
                      const SizedBox(height: 8),
                      if (hasProof) ...[
                        Row(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: Image.network(
                                ord['deliveryProofImg'],
                                width: 50,
                                height: 50,
                                fit: BoxFit.cover,
                              ),
                            ),
                            const SizedBox(width: 10),
                            const Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('Logistics cargo proof attached.', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.black87)),
                                  Text('Waiting for Buyer / Terminal authorization.', style: TextStyle(fontSize: 9, color: Colors.grey)),
                                ],
                              ),
                            )
                          ],
                        )
                      ] else ...[
                        const Text(
                          'Upload cargo dispatch image as Delivery Proof:',
                          style: TextStyle(fontSize: 10, color: Colors.grey),
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF0F172A),
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                                elevation: 0,
                              ),
                              icon: const Icon(LucideIcons.camera, size: 12),
                              label: const Text('Attach Cargo Pic', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
                              onPressed: () {
                                setState(() {
                                  ord['deliveryProofImg'] = 'https://images.unsplash.com/photo-1586528116311-ad8dd3c8310d?auto=format&fit=crop&w=400&q=80';
                                  ord['status'] = 'In Transit';
                                });
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(content: Text('🚚 Delivery proof uploaded! Contract status set to In Transit.')),
                                );
                              },
                            ),
                          ],
                        )
                      ]
                    ],
                  ),
                ),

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
                                  setState(() {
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
                              onPressed: () {
                                final text = ord['tempFeedback'] ?? '';
                                if (text.toString().trim().isEmpty) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(content: Text('⚠️ Please write some feedback before submitting.')),
                                  );
                                  return;
                                }
                                setState(() {
                                  ord['buyerRating'] = ord['tempRating'] ?? 5;
                                  ord['buyerFeedback'] = text;
                                });
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(content: Text('⭐ Rating & feedback sent successfully!')),
                                );
                              },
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
        }),
      ],
    );
  }

  Widget _buildFarmerOrdersView() {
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
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'MY PURCHASES FROM OTHER FARMS',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.grey, letterSpacing: 1.1),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: const Color(0xFFEFF6FF),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '${_myOrders.length} Orders',
                style: const TextStyle(fontSize: 10, color: Color(0xFF2563EB), fontWeight: FontWeight.bold),
              ),
            )
          ],
        ),
        const SizedBox(height: 12),
        ..._myOrders.map((ord) {
          final isDelivered = ord['status'] == 'Delivered';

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
                        onPressed: () => _showInvoiceDialog(context, ord),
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
                                  setState(() {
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
                              onPressed: () {
                                final text = ord['tempFeedback'] ?? '';
                                if (text.toString().trim().isEmpty) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(content: Text('⚠️ Please write some feedback before submitting.')),
                                  );
                                  return;
                                }
                                setState(() {
                                  ord['sellerRating'] = ord['tempRating'] ?? 5;
                                  ord['sellerFeedback'] = text;
                                });
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(content: Text('Review submitted successfully!')),
                                );
                              },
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
        }),
      ],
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
                        ScaffoldMessenger.of(context).showSnackBar(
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
            final bool isDelivered = ord['status'] == 'Delivered';
            final String? pdfName = ord['paymentPdfName'];
            final String? pdfDate = ord['paymentPdfDate'];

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
                                    isDelivered ? 'PENDING RELEASE (POST-DELIVERY)' : 'ESCROW LOCKED',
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

                      // Status Callout Box - Explaining payment release after delivery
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
                                        isDelivered ? 'PAYMENT SCHEDULE: 2-3 DAYS POST-DELIVERY' : 'PAYMENT SCHEDULE: HELD IN ESCROW',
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
                                    isDelivered
                                        ? 'Items delivered successfully! Payment of RM ${itemPrice.toStringAsFixed(2)} is disbursed a few days after delivery to ensure quality inspection.'
                                        : 'Payment of RM ${itemPrice.toStringAsFixed(2)} is held securely. Payment will be released a few days after item delivery is completed.',
                                    style: const TextStyle(fontSize: 10, color: Color(0xFF334155), height: 1.35),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 16),

                      // TRANSACTION PDF TRACKING & UPLOAD/VIEW SECTION
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: pdfName != null ? const Color(0xFFF0FDF4) : const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: pdfName != null ? const Color(0xFFBBF7D0) : const Color(0xFFCBD5E1)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Row(
                                  children: [
                                    Icon(
                                      LucideIcons.fileText,
                                      size: 16,
                                      color: pdfName != null ? const Color(0xFF16A34A) : const Color(0xFF0F172A),
                                    ),
                                    const SizedBox(width: 6),
                                    const Text(
                                      'Buyer Transaction PDF Receipt',
                                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Color(0xFF0F172A)),
                                    ),
                                  ],
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: pdfName != null ? const Color(0xFFDCFCE7) : const Color(0xFFFEF3C7),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    pdfName != null
                                        ? 'BUYER PDF ATTACHED'
                                        : (isSeller ? 'AWAITING BUYER PDF' : 'ACTION REQUIRED'),
                                    style: TextStyle(
                                      fontSize: 8,
                                      fontWeight: FontWeight.bold,
                                      color: pdfName != null ? const Color(0xFF15803D) : const Color(0xFFB45309),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),

                            if (pdfName != null) ...[
                              Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: const Color(0xFF86EFAC)),
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(8),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFDCFCE7),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: const Icon(LucideIcons.fileCheck, size: 20, color: Color(0xFF16A34A)),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            pdfName,
                                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Color(0xFF0F172A)),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            'Uploaded by Buyer (${buyerName}) • ${pdfDate ?? "Today"}',
                                            style: const TextStyle(fontSize: 9, color: Color(0xFF16A34A), fontWeight: FontWeight.w600),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 10),
                              if (isSeller) ...[
                                // In "My Contract" (Farmer is Seller), farmer ONLY VIEWS the PDF uploaded by buyer
                                SizedBox(
                                  width: double.infinity,
                                  child: ElevatedButton.icon(
                                    onPressed: () => _showPdfPreviewModal(context, pdfName, orderId, itemPrice, farmerName, buyerName),
                                    icon: const Icon(LucideIcons.eye, size: 14, color: Colors.white),
                                    label: const Text('View Buyer Transaction PDF', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: const Color(0xFF16A34A),
                                      foregroundColor: Colors.white,
                                      padding: const EdgeInsets.symmetric(vertical: 8),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                                      elevation: 0,
                                    ),
                                  ),
                                ),
                              ] else ...[
                                // In "My Order" (Farmer is Buyer), farmer can view or replace PDF
                                Row(
                                  children: [
                                    Expanded(
                                      child: OutlinedButton.icon(
                                        onPressed: () => _showPdfPreviewModal(context, pdfName, orderId, itemPrice, farmerName, buyerName),
                                        icon: const Icon(LucideIcons.eye, size: 12, color: Color(0xFF16A34A)),
                                        label: const Text('View PDF', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF16A34A))),
                                        style: OutlinedButton.styleFrom(
                                          side: const BorderSide(color: Color(0xFF86EFAC)),
                                          padding: const EdgeInsets.symmetric(vertical: 6),
                                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: ElevatedButton.icon(
                                        onPressed: () {
                                          _showUploadPdfDialog(context, ord, (newPdfName) {
                                            setDialogState(() {});
                                            setState(() {});
                                          });
                                        },
                                        icon: const Icon(LucideIcons.upload, size: 12, color: Colors.white),
                                        label: const Text('Replace PDF', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: const Color(0xFF0F172A),
                                          foregroundColor: Colors.white,
                                          padding: const EdgeInsets.symmetric(vertical: 6),
                                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                                          elevation: 0,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ]
                            ] else ...[
                              if (isSeller) ...[
                                // In "My Contract": Farmer is Seller, waiting for buyer to upload payment PDF
                                Container(
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFFFBEB),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: const Color(0xFFFDE68A)),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          const Icon(LucideIcons.info, size: 14, color: Color(0xFFD97706)),
                                          const SizedBox(width: 6),
                                          Expanded(
                                            child: Text(
                                              'Awaiting buyer (${buyerName}) to upload payment PDF receipt.',
                                              style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFFB45309)),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 4),
                                      const Text(
                                        'In "My Contract", transaction PDF receipt is uploaded by the buyer upon payment release post-delivery. As the seller, you will be able to view the receipt here once uploaded.',
                                        style: TextStyle(fontSize: 9.5, color: Color(0xFF451A03), height: 1.35),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 10),
                                SizedBox(
                                  width: double.infinity,
                                  child: OutlinedButton.icon(
                                    onPressed: () {
                                      _showUploadPdfDialog(context, ord, (newPdfName) {
                                        setDialogState(() {});
                                        setState(() {});
                                      });
                                    },
                                    icon: const Icon(LucideIcons.userCheck, size: 13, color: Color(0xFF2563EB)),
                                    label: Text('Simulate Buyer (${buyerName}) Uploading PDF', style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF2563EB))),
                                    style: OutlinedButton.styleFrom(
                                      side: const BorderSide(color: Color(0xFFBFDBFE)),
                                      backgroundColor: const Color(0xFFEFF6FF),
                                      padding: const EdgeInsets.symmetric(vertical: 8),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                                    ),
                                  ),
                                ),
                              ] else ...[
                                // In "My Order": Farmer is Buyer, who uploads payment PDF
                                const Text(
                                  'Once payment is successfully processed post-delivery, upload a transaction PDF receipt for public & audit tracking.',
                                  style: TextStyle(fontSize: 10, color: Color(0xFF64748B), height: 1.35),
                                ),
                                const SizedBox(height: 10),
                                SizedBox(
                                  width: double.infinity,
                                  child: ElevatedButton.icon(
                                    onPressed: () {
                                      _showUploadPdfDialog(context, ord, (newPdfName) {
                                        setDialogState(() {});
                                        setState(() {});
                                      });
                                    },
                                    icon: const Icon(LucideIcons.uploadCloud, size: 14, color: Colors.white),
                                    label: const Text('Upload Transaction PDF (.pdf)', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: const Color(0xFF2563EB),
                                      foregroundColor: Colors.white,
                                      padding: const EdgeInsets.symmetric(vertical: 10),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                      elevation: 0,
                                    ),
                                  ),
                                ),
                              ]
                            ]
                          ],
                        ),
                      ),

                      const SizedBox(height: 16),
                      const Text('TRANSACTION LEDGER STEPS', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF64748B), letterSpacing: 0.5)),
                      const SizedBox(height: 10),

                      // Ledger timeline step 1
                      _buildTimelineItem(
                        title: '1. Payment Locked in Escrow',
                        subtitle: 'Funds debited via FPX Online Banking',
                        time: '${dateStr} • 09:15 AM',
                        statusText: 'COMPLETED',
                        statusColor: const Color(0xFF059669),
                        statusBg: const Color(0xFFECFDF5),
                        icon: LucideIcons.checkCircle2,
                      ),

                      // Ledger timeline step 2
                      _buildTimelineItem(
                        title: '2. Item Delivery Completed',
                        subtitle: 'Delivered to ${ord['address'] ?? 'Agro Hub'}',
                        time: isDelivered ? '${dateStr} • 11:00 AM' : 'In Progress',
                        statusText: isDelivered ? 'COMPLETED' : 'IN PROGRESS',
                        statusColor: isDelivered ? const Color(0xFF059669) : const Color(0xFF2563EB),
                        statusBg: isDelivered ? const Color(0xFFECFDF5) : const Color(0xFFEFF6FF),
                        icon: isDelivered ? LucideIcons.checkCircle2 : LucideIcons.truck,
                      ),

                      // Ledger timeline step 3
                      _buildTimelineItem(
                        title: '3. Post-Delivery Payment Release',
                        subtitle: isDelivered
                            ? 'Payment processed a few days after successful delivery'
                            : 'Awaiting item delivery completion',
                        time: isDelivered ? '2-3 Days Post Delivery' : 'Pending',
                        statusText: isDelivered ? 'PROCESSING' : 'PENDING',
                        statusColor: const Color(0xFFD97706),
                        statusBg: const Color(0xFFFFFBEB),
                        icon: LucideIcons.clock,
                      ),

                      // Ledger timeline step 4
                      _buildTimelineItem(
                        title: '4. Buyer Transaction PDF Upload',
                        subtitle: pdfName != null
                            ? 'Uploaded by buyer (${buyerName}): ${pdfName}'
                            : (isSeller
                                ? 'Awaiting buyer (${buyerName}) payment PDF upload'
                                : 'Upload transaction PDF for public tracking'),
                        time: pdfDate ?? 'Required after payment',
                        statusText: pdfName != null ? 'TRACKABLE' : (isSeller ? 'AWAITING BUYER' : 'PENDING PDF'),
                        statusColor: pdfName != null ? const Color(0xFF059669) : const Color(0xFFD97706),
                        statusBg: pdfName != null ? const Color(0xFFECFDF5) : const Color(0xFFFFFBEB),
                        icon: pdfName != null ? LucideIcons.fileCheck : LucideIcons.fileText,
                        isLast: true,
                      ),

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

  void _showUploadPdfDialog(BuildContext context, Map<String, dynamic> ord, Function(String) onUploaded) {
    final String orderId = ord['id'] ?? 'SWK-0000';
    final TextEditingController pdfNameController = TextEditingController(text: 'Transaction_Receipt_${orderId}.pdf');

    showDialog(
      context: context,
      builder: (BuildContext uploadContext) {
        return Dialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          child: Container(
            padding: const EdgeInsets.all(20),
            constraints: const BoxConstraints(maxWidth: 380),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(color: const Color(0xFFEFF6FF), borderRadius: BorderRadius.circular(6)),
                      child: const Icon(LucideIcons.filePlus, color: Color(0xFF2563EB), size: 18),
                    ),
                    const SizedBox(width: 8),
                    const Text('Upload Transaction PDF', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                  ],
                ),
                const SizedBox(height: 12),
                const Text(
                  'Upload your official transaction PDF receipt so others can track and verify the post-delivery payment.',
                  style: TextStyle(fontSize: 11, color: Colors.grey, height: 1.35),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: pdfNameController,
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                  decoration: const InputDecoration(
                    labelText: 'PDF Document Name',
                    hintText: 'e.g. Bank_Payment_Slip.pdf',
                    prefixIcon: Icon(LucideIcons.fileText, size: 16),
                    border: OutlineInputBorder(),
                    contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.pop(uploadContext),
                      child: const Text('Cancel', style: TextStyle(fontSize: 11, color: Colors.grey)),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF15803D),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                        elevation: 0,
                      ),
                      onPressed: () {
                        final String fileName = pdfNameController.text.trim().isNotEmpty
                            ? pdfNameController.text.trim()
                            : 'Txn_Receipt_${orderId}.pdf';
                        ord['paymentPdfName'] = fileName;
                        ord['paymentPdfDate'] = 'Today at 03:20 PM';
                        ord['paymentStatus'] = 'Paid & PDF Attached';

                        Navigator.pop(uploadContext);
                        onUploaded(fileName);

                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('📄 Transaction PDF "${fileName}" uploaded and logged for tracking!'),
                            backgroundColor: const Color(0xFF15803D),
                          ),
                        );
                      },
                      icon: const Icon(LucideIcons.check, size: 14),
                      label: const Text('Attach & Confirm PDF', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                    ),
                  ],
                )
              ],
            ),
          ),
        );
      },
    );
  }

  void _showPdfPreviewModal(BuildContext context, String pdfName, String orderId, double price, String seller, String buyer) {
    showDialog(
      context: context,
      builder: (BuildContext previewContext) {
        return Dialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          child: Container(
            padding: const EdgeInsets.all(20),
            constraints: const BoxConstraints(maxWidth: 440),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          const Icon(LucideIcons.fileCheck, color: Color(0xFF16A34A), size: 20),
                          const SizedBox(width: 8),
                          Text(pdfName, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF0F172A))),
                        ],
                      ),
                      IconButton(
                        icon: const Icon(Icons.close, size: 18),
                        onPressed: () => Navigator.pop(previewContext),
                      )
                    ],
                  ),
                  const Divider(),
                  const SizedBox(height: 8),

                  // PDF Viewer Paper Mockup
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFAFAFA),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                      boxShadow: [
                        BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 6, offset: const Offset(0, 2))
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text('SARAWAK HARVEST ESCROW', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 10, color: Color(0xFF059669), letterSpacing: 1)),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(color: const Color(0xFFDCFCE7), borderRadius: BorderRadius.circular(4)),
                              child: const Text('OFFICIAL PDF RECEIPT', style: TextStyle(fontSize: 8, fontWeight: FontWeight.bold, color: Color(0xFF15803D))),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Text('Transaction ID: TXN-${orderId}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11, fontFamily: 'monospace')),
                        const SizedBox(height: 4),
                        Text('Paid Amount: RM ${price.toStringAsFixed(2)}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Color(0xFF059669))),
                        const SizedBox(height: 8),
                        Text('Payer/Buyer: ${buyer}', style: const TextStyle(fontSize: 10, color: Color(0xFF475569))),
                        Text('Recipient/Seller: ${seller}', style: const TextStyle(fontSize: 10, color: Color(0xFF475569))),
                        Text('Settlement Window: 2–3 Days Post-Delivery Completed', style: const TextStyle(fontSize: 9, color: Colors.grey)),
                        const Divider(height: 20),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text('Audit Tracking Hash:', style: TextStyle(fontSize: 8, color: Colors.grey)),
                            Text('0x${orderId.hashCode.toRadixString(16).toUpperCase()}8F22A1', style: const TextStyle(fontSize: 8, fontFamily: 'monospace', fontWeight: FontWeight.bold)),
                          ],
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () {
                            Navigator.pop(previewContext);
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('⬇️ Downloading ${pdfName} to local downloads...')),
                            );
                          },
                          icon: const Icon(LucideIcons.download, size: 14),
                          label: const Text('Download PDF', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0F172A), foregroundColor: Colors.white),
                          onPressed: () => Navigator.pop(previewContext),
                          child: const Text('Close', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                        ),
                      )
                    ],
                  ),
                ],
              ),
            ),
          ),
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
                height: 28,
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
