import 'package:flutter/material.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'chat_screen.dart';
import 'login_screen.dart';
import 'notification_screen.dart';

class MarketplaceScreen extends StatefulWidget {
  final String? initialUserRole; // 'personal' / 'farmer' OR 'business' / 'partner'
  final String? initialUserName;

  const MarketplaceScreen({
    super.key,
    this.initialUserRole,
    this.initialUserName,
  });

  @override
  State<MarketplaceScreen> createState() => _MarketplaceScreenState();
}

class _MarketplaceScreenState extends State<MarketplaceScreen> {
  // Main Bottom Nav Index: 0: Marketplace, 1: My Order, 2: Message, 3: Profile, 4: Notification
  int _bottomNavIndex = 0;

  // Marketplace Sub-Tabs: 0: Browse Crops, 1: Sell Harvest, 2: Request
  int _marketplaceSubIndex = 0;

  // Request Toggle inside Marketplace: 0: Requests from Others, 1: My Requests
  int _requestToggleIndex = 0;

  // My Order Sub-Tabs: 0: MY PURCHASED, 1: ORDER FROM OTHERS
  int _orderSubIndex = 0;

  // Filters for Browse Crops
  String _searchQuery = '';
  String _selectedCategory = 'All';
  String _selectedLocation = 'All Locations';

  // Current logged in profile state ('personal' or 'business')
  late String _accountType; // 'personal' or 'business'
  late String _userName;

  // Controllers for Sell Harvest form
  final _sellCropNameController = TextEditingController();
  final _sellCategoryController = TextEditingController(text: 'Grains');
  final _sellPriceController = TextEditingController();
  final _sellStockController = TextEditingController();
  final _sellLocationController = TextEditingController(text: 'Kuching Division');
  final _sellDescController = TextEditingController();
  bool _showSellForm = false;

  // Controllers for My Requests form
  final _reqTitleController = TextEditingController();
  final _reqCategoryController = TextEditingController(text: 'Vegetables');
  final _reqQtyController = TextEditingController();
  final _reqMaxPriceController = TextEditingController();
  final _reqLocationController = TextEditingController(text: 'Kuching Division');
  final _reqDetailsController = TextEditingController();
  bool _showRequestForm = false;

  // Global buyer/sourcing requests list
  final List<Map<String, dynamic>> _allRequests = [
    {
      'id': 'req-1',
      'title': 'Need 500kg Organic Ginger',
      'buyerName': 'Kuching Food Terminal',
      'category': 'Vegetables',
      'location': 'Kuching Division',
      'quantity': '500kg',
      'maxPrice': 8.50,
      'details': 'Sourcing organic highland ginger from local farms. Prefer Samarahan or Kuching area setup.',
      'tags': ['#organic', '#ginger', '#highvolume'],
      'isMyRequest': false,
      'date': 'Today'
    },
    {
      'id': 'req-2',
      'title': 'Sourcing Premium Black Pepper',
      'buyerName': 'Sarawak Spices Direct',
      'category': 'Spices',
      'location': 'Serian Division',
      'quantity': '200kg',
      'maxPrice': 35.00,
      'details': 'Sourcing premium, fully sun-dried Sarawak certified black pepper. Needs export documentation.',
      'tags': ['#premium', '#blackpepper'],
      'isMyRequest': false,
      'date': 'Yesterday'
    },
    {
      'id': 'req-3',
      'title': 'Highland Bario White Rice',
      'buyerName': 'Borneo Agro Exporters',
      'category': 'Grains',
      'location': 'Limbang Division',
      'quantity': '1000kg',
      'maxPrice': 20.00,
      'details': 'Bulk procurement of authentic premium light crop Bario white rice.',
      'tags': ['#bario', '#rice', '#heritage'],
      'isMyRequest': false,
      'date': '3 days ago'
    },
    {
      'id': 'req-4',
      'title': 'Looking for Fresh Sweet Potatoes',
      'buyerName': 'My Personal Request',
      'category': 'Vegetables',
      'location': 'Samarahan Division',
      'quantity': '150kg',
      'maxPrice': 6.00,
      'details': 'Seeking Grade A sweet potatoes for local community distribution.',
      'tags': ['#sweetpotato', '#local'],
      'isMyRequest': true,
      'date': 'Just now'
    }
  ];

  // Crop listings database
  final List<Map<String, dynamic>> _cropListings = [
    {
      'id': 'l-1',
      'name': 'Bario Highland Red Rice',
      'farmer': 'Abang Johari',
      'location': 'Bario / Limbang Division',
      'category': 'Grains',
      'price': 18.5,
      'stock': 450,
      'rating': 4.9,
      'tags': ['#organicharvest', '#heritage', '#bario'],
      'imageUrl': 'https://images.unsplash.com/photo-1586201375761-83865001e31c?auto=format&fit=crop&w=400&q=80',
      'isMyListing': true,
    },
    {
      'id': 'l-2',
      'name': 'Genting Highlands Premium Pepper',
      'farmer': 'Douglas Panyau',
      'location': 'Serian Division',
      'category': 'Spices',
      'price': 34.0,
      'stock': 120,
      'rating': 4.8,
      'tags': ['#premium', '#blackpepper', '#handpicked'],
      'imageUrl': 'https://images.unsplash.com/photo-1615485290382-441e4d049cb5?auto=format&fit=crop&w=400&q=80',
      'isMyListing': false,
    },
    {
      'id': 'l-3',
      'name': 'Limbang Sweet Potatoes',
      'farmer': 'Abang Johari',
      'location': 'Limbang Division',
      'category': 'Vegetables',
      'price': 6.20,
      'stock': 900,
      'rating': 4.6,
      'tags': ['#localgrow', '#sweetpotato'],
      'imageUrl': 'https://images.unsplash.com/photo-1596003903067-bf5762a5c08e?auto=format&fit=crop&w=400&q=80',
      'isMyListing': true,
    },
    {
      'id': 'l-4',
      'name': 'Fresh Organic Ginger',
      'farmer': 'Dayang Nur',
      'location': 'Kuching Division',
      'category': 'Vegetables',
      'price': 9.00,
      'stock': 300,
      'rating': 4.7,
      'tags': ['#ginger', '#fresh'],
      'imageUrl': 'https://images.unsplash.com/photo-1615485290382-441e4d049cb5?auto=format&fit=crop&w=400&q=80',
      'isMyListing': false,
    }
  ];

  // MY PURCHASED: Items I buy
  final List<Map<String, dynamic>> _myPurchasedOrders = [
    {
      'id': 'SWK-8012',
      'cropName': 'Genting Highlands Premium Pepper',
      'seller': 'Douglas Panyau',
      'quantity': 25,
      'totalPrice': 850.00,
      'status': 'In Transit',
      'address': 'Kuching Food Terminal Warehouse, Lane 4',
      'date': 'Today',
      'imageUrl': 'https://images.unsplash.com/photo-1615485290382-441e4d049cb5?auto=format&fit=crop&w=400&q=80'
    },
    {
      'id': 'SWK-8015',
      'cropName': 'Fresh Organic Ginger',
      'seller': 'Dayang Nur',
      'quantity': 100,
      'totalPrice': 900.00,
      'status': 'Delivered',
      'address': 'Simpang Tiga Mart Depot, Kuching',
      'date': '2 days ago',
      'imageUrl': 'https://images.unsplash.com/photo-1615485290382-441e4d049cb5?auto=format&fit=crop&w=400&q=80'
    }
  ];

  // ORDERS FROM OTHERS: People who buy my things
  final List<Map<String, dynamic>> _ordersFromOthers = [
    {
      'id': 'SWK-3024',
      'cropName': 'Bario Highland Red Rice',
      'buyer': 'Kuching Wholesale Hub',
      'quantity': 50,
      'totalEarnings': 925.00,
      'status': 'Preparing',
      'address': 'Kuching Port Cold Warehouse, Block 12',
      'date': 'Today',
      'imageUrl': 'https://images.unsplash.com/photo-1586201375761-83865001e31c?auto=format&fit=crop&w=400&q=80'
    },
    {
      'id': 'SWK-3019',
      'cropName': 'Limbang Sweet Potatoes',
      'buyer': 'Sibu Agro Distribution',
      'quantity': 200,
      'totalEarnings': 1240.00,
      'status': 'Delivered',
      'address': 'Sibu Express Logistics Center, Dock B',
      'date': '3 days ago',
      'imageUrl': 'https://images.unsplash.com/photo-1596003903067-bf5762a5c08e?auto=format&fit=crop&w=400&q=80'
    }
  ];

  @override
  void initState() {
    super.initState();
    // Normalize user role / account type
    final role = widget.initialUserRole?.toLowerCase() ?? 'personal';
    if (role == 'business' || role == 'partner' || role == 'sourcing_partner') {
      _accountType = 'business';
      _userName = widget.initialUserName ?? 'Evelyn Wong (Sarawak Spices Enterprise)';
    } else {
      _accountType = 'personal';
      _userName = widget.initialUserName ?? 'Abang Johari';
    }
  }

  void _addNewSellListing() {
    if (_sellCropNameController.text.trim().isEmpty || _sellPriceController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please fill in Crop Name and Price per kg')),
      );
      return;
    }

    setState(() {
      _cropListings.insert(0, {
        'id': 'l-${DateTime.now().millisecondsSinceEpoch}',
        'name': _sellCropNameController.text.trim(),
        'farmer': _userName,
        'location': _sellLocationController.text,
        'category': _sellCategoryController.text,
        'price': double.tryParse(_sellPriceController.text) ?? 10.0,
        'stock': int.tryParse(_sellStockController.text) ?? 100,
        'rating': 5.0,
        'tags': ['#localgrow', '#freshharvest'],
        'imageUrl': 'https://images.unsplash.com/photo-1586201375761-83865001e31c?auto=format&fit=crop&w=400&q=80',
        'isMyListing': true,
      });

      _sellCropNameController.clear();
      _sellPriceController.clear();
      _sellStockController.clear();
      _sellDescController.clear();
      _showSellForm = false;
    });

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('🎉 Your harvest crop listing is live on Sarawak Marketplace!'),
        backgroundColor: Color(0xFF059669),
      ),
    );
  }

  void _addNewRequest() {
    if (_reqTitleController.text.trim().isEmpty || _reqQtyController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please fill in Request Title and Quantity')),
      );
      return;
    }

    setState(() {
      _allRequests.insert(0, {
        'id': 'req-${DateTime.now().millisecondsSinceEpoch}',
        'title': _reqTitleController.text.trim(),
        'buyerName': _userName,
        'category': _reqCategoryController.text,
        'location': _reqLocationController.text,
        'quantity': _reqQtyController.text.trim(),
        'maxPrice': double.tryParse(_reqMaxPriceController.text) ?? 10.0,
        'details': _reqDetailsController.text.trim(),
        'tags': ['#sourcing', '#demand'],
        'isMyRequest': true,
        'date': 'Just now',
      });

      _reqTitleController.clear();
      _reqQtyController.clear();
      _reqMaxPriceController.clear();
      _reqDetailsController.clear();
      _showRequestForm = false;
    });

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('✅ New sourcing request published successfully!'),
        backgroundColor: Color(0xFF059669),
      ),
    );
  }

  void _showBuyModal(Map<String, dynamic> crop) {
    int qty = 10;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            final double total = qty * (crop['price'] as double);
            return Padding(
              padding: EdgeInsets.only(
                top: 20,
                left: 20,
                right: 20,
                bottom: MediaQuery.of(context).viewInsets.bottom + 20,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Buy ${crop['name']}',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                      ),
                      IconButton(
                        icon: const Icon(LucideIcons.x, size: 20),
                        onPressed: () => Navigator.pop(context),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text('Farmer / Seller: ${crop['farmer']}'),
                  Text('Price: RM ${(crop['price'] as double).toStringAsFixed(2)} / kg'),
                  const SizedBox(height: 16),
                  const Text('QUANTITY (KG)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.grey)),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      IconButton(
                        onPressed: qty > 1 ? () => setModalState(() => qty -= 5) : null,
                        icon: const Icon(LucideIcons.minusCircle),
                      ),
                      Text('$qty kg', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                      IconButton(
                        onPressed: () => setModalState(() => qty += 5),
                        icon: const Icon(LucideIcons.plusCircle, color: Color(0xFF059669)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('TOTAL AMOUNT:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                      Text(
                        'RM ${total.toStringAsFixed(2)}',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: Color(0xFF059669)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton(
                      onPressed: () {
                        Navigator.pop(context);
                        setState(() {
                          _myPurchasedOrders.insert(0, {
                            'id': 'SWK-${1000 + _myPurchasedOrders.length}',
                            'cropName': crop['name'],
                            'seller': crop['farmer'],
                            'quantity': qty,
                            'totalPrice': total,
                            'status': 'Preparing',
                            'address': 'Delivery Depot Kuching Division',
                            'date': 'Just now',
                            'imageUrl': crop['imageUrl']
                          });
                        });
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('🎉 Purchase order created for ${crop['name']}! Added to "MY PURCHASED".'),
                            backgroundColor: const Color(0xFF059669),
                          ),
                        );
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF059669),
                        foregroundColor: Colors.white,
                      ),
                      child: const Text('Confirm & Place Order', style: TextStyle(fontWeight: FontWeight.bold)),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0.5,
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: const Color(0xFFECFDF5),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(LucideIcons.sprout, color: Color(0xFF059669), size: 18),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'SwkHarvest Marketplace',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: Color(0xFF0F172A)),
                ),
                Text(
                  _accountType == 'personal' ? 'Personal Account Mode (IC Verified)' : 'Business Account Mode (SSM Verified)',
                  style: const TextStyle(fontSize: 10, color: Colors.grey),
                ),
              ],
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(LucideIcons.bell, color: Color(0xFF0F172A)),
            onPressed: () => setState(() => _bottomNavIndex = 4),
          ),
          IconButton(
            icon: const Icon(LucideIcons.logOut, color: Colors.grey, size: 18),
            onPressed: () {
              Navigator.pushReplacement(
                context,
                MaterialPageRoute(builder: (context) => const LoginScreen()),
              );
            },
          ),
        ],
      ),
      body: _buildCurrentTabBody(),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _bottomNavIndex,
        onTap: (idx) => setState(() => _bottomNavIndex = idx),
        type: BottomNavigationBarType.fixed,
        selectedItemColor: const Color(0xFF059669),
        unselectedItemColor: Colors.grey,
        selectedLabelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11),
        unselectedLabelStyle: const TextStyle(fontSize: 10),
        items: const [
          BottomNavigationBarItem(
            icon: Icon(LucideIcons.store),
            label: 'Marketplace',
          ),
          BottomNavigationBarItem(
            icon: Icon(LucideIcons.packageCheck),
            label: 'My Order',
          ),
          BottomNavigationBarItem(
            icon: Icon(LucideIcons.messageSquare),
            label: 'Message',
          ),
          BottomNavigationBarItem(
            icon: Icon(LucideIcons.user),
            label: 'PROFILE',
          ),
          BottomNavigationBarItem(
            icon: Icon(LucideIcons.bell),
            label: 'Notification',
          ),
        ],
      ),
    );
  }

  Widget _buildCurrentTabBody() {
    switch (_bottomNavIndex) {
      case 0:
        return _buildMarketplaceTab();
      case 1:
        return _buildMyOrdersTab();
      case 2:
        return ChatScreen(
          initialSelectedUser: 'Abang Johari',
        );
      case 3:
        return _buildProfileTab();
        case 4:
        return NotificationScreen(notifications: [], onMarkAllRead: () {  }, onMarkAsRead: (String p1) {  }, onClose: () {  },);
      default:
        return _buildMarketplaceTab();
    }
  }

  // ==========================================
  // TAB 0: MARKETPLACE (Browse Crops, Sell Harvest, Request)
  // ==========================================
  Widget _buildMarketplaceTab() {
    return Column(
      children: [
        // Marketplace Sub-Tab Bar
        Container(
          color: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() => _marketplaceSubIndex = 0),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      decoration: BoxDecoration(
                        color: _marketplaceSubIndex == 0 ? Colors.white : Colors.transparent,
                        borderRadius: BorderRadius.circular(8),
                        boxShadow: _marketplaceSubIndex == 0
                            ? [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 4)]
                            : null,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            LucideIcons.sprout,
                            size: 14,
                            color: _marketplaceSubIndex == 0 ? const Color(0xFF059669) : Colors.grey,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Browse Crops',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: _marketplaceSubIndex == 0 ? const Color(0xFF0F172A) : Colors.grey,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() => _marketplaceSubIndex = 1),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      decoration: BoxDecoration(
                        color: _marketplaceSubIndex == 1 ? Colors.white : Colors.transparent,
                        borderRadius: BorderRadius.circular(8),
                        boxShadow: _marketplaceSubIndex == 1
                            ? [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 4)]
                            : null,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.agriculture,
                            size: 14,
                            color: _marketplaceSubIndex == 1 ? const Color(0xFF059669) : Colors.grey,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Sell Harvest',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: _marketplaceSubIndex == 1 ? const Color(0xFF0F172A) : Colors.grey,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() => _marketplaceSubIndex = 2),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      decoration: BoxDecoration(
                        color: _marketplaceSubIndex == 2 ? Colors.white : Colors.transparent,
                        borderRadius: BorderRadius.circular(8),
                        boxShadow: _marketplaceSubIndex == 2
                            ? [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 4)]
                            : null,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            LucideIcons.fileText,
                            size: 14,
                            color: _marketplaceSubIndex == 2 ? const Color(0xFF059669) : Colors.grey,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Request',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: _marketplaceSubIndex == 2 ? const Color(0xFF0F172A) : Colors.grey,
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

        // Sub-Tab Content Area
        Expanded(
          child: _buildMarketplaceSubContent(),
        ),
      ],
    );
  }

  Widget _buildMarketplaceSubContent() {
    if (_marketplaceSubIndex == 0) {
      return _buildBrowseCropsSubView();
    } else if (_marketplaceSubIndex == 1) {
      return _buildSellHarvestSubView();
    } else {
      return _buildRequestSubView();
    }
  }

  // Sub-View 0: Browse Crops
  Widget _buildBrowseCropsSubView() {
    final filtered = _cropListings.where((crop) {
      final nameMatches = (crop['name'] as String).toLowerCase().contains(_searchQuery.toLowerCase());
      final catMatches = _selectedCategory == 'All' || crop['category'] == _selectedCategory;
      final locMatches = _selectedLocation == 'All Locations' || (crop['location'] as String).contains(_selectedLocation);
      return nameMatches && catMatches && locMatches;
    }).toList();

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Search & Filter Box
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Column(
              children: [
                TextField(
                  onChanged: (val) => setState(() => _searchQuery = val),
                  decoration: const InputDecoration(
                    hintText: 'Search crops e.g. Bario Rice, Pepper...',
                    prefixIcon: Icon(LucideIcons.search, size: 18),
                    isDense: true,
                    border: InputBorder.none,
                  ),
                ),
                const Divider(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: ['All', 'Grains', 'Spices', 'Vegetables', 'Fruits'].map((cat) {
                            final isSel = _selectedCategory == cat;
                            return Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: ChoiceChip(
                                label: Text(cat, style: TextStyle(fontSize: 11, color: isSel ? Colors.white : Colors.black87)),
                                selected: isSel,
                                selectedColor: const Color(0xFF059669),
                                backgroundColor: const Color(0xFFF1F5F9),
                                onSelected: (_) => setState(() => _selectedCategory = cat),
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Crop Listings Grid
          if (filtered.isEmpty) ...[
            const Center(
              child: Padding(
                padding: EdgeInsets.all(32.0),
                child: Text('No crop produce matched your search filters.'),
              ),
            ),
          ] else ...[
            ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: filtered.length,
              itemBuilder: (context, idx) {
                final crop = filtered[idx];
                return Card(
                  margin: const EdgeInsets.only(bottom: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: const BorderSide(color: Color(0xFFE2E8F0)),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(12.0),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Image.network(
                            crop['imageUrl'],
                            width: 80,
                            height: 80,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => Container(
                              width: 80,
                              height: 80,
                              color: const Color(0xFFECFDF5),
                              child: const Icon(LucideIcons.sprout, color: Color(0xFF059669)),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                crop['name'],
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'By ${crop['farmer']} • ${crop['location']}',
                                style: const TextStyle(fontSize: 11, color: Colors.grey),
                              ),
                              const SizedBox(height: 6),
                              Row(
                                children: [
                                  Text(
                                    'RM ${(crop['price'] as double).toStringAsFixed(2)} / kg',
                                    style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF059669), fontSize: 13),
                                  ),
                                  const SizedBox(width: 10),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFF1F5F9),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text('${crop['stock']} kg stock', style: const TextStyle(fontSize: 10)),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Expanded(
                                    child: OutlinedButton(
                                      onPressed: () {
                                        setState(() => _bottomNavIndex = 2); // Go to messages
                                      },
                                      style: OutlinedButton.styleFrom(
                                        padding: const EdgeInsets.symmetric(vertical: 6),
                                        minimumSize: Size.zero,
                                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                      ),
                                      child: const Text('Chat', style: TextStyle(fontSize: 11)),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: ElevatedButton(
                                      onPressed: () => _showBuyModal(crop),
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: const Color(0xFF059669),
                                        foregroundColor: Colors.white,
                                        padding: const EdgeInsets.symmetric(vertical: 6),
                                        minimumSize: Size.zero,
                                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                      ),
                                      child: const Text('Buy Now', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ],
        ],
      ),
    );
  }

  // Sub-View 1: Sell Harvest
  Widget _buildSellHarvestSubView() {
    final myCropListings = _cropListings.where((c) => c['isMyListing'] == true).toList();

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Banner / Header to sell
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF047857), Color(0xFF059669)],
              ),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '🌾 Sell Your Harvest Directly',
                        style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'List fresh produce for buyers across all 12 Sarawak divisions.',
                        style: TextStyle(color: Color(0xFFD1FAE5), fontSize: 11),
                      ),
                      const SizedBox(height: 12),
                      ElevatedButton.icon(
                        onPressed: () => setState(() => _showSellForm = !_showSellForm),
                        icon: Icon(_showSellForm ? LucideIcons.minus : LucideIcons.plus, size: 16),
                        label: Text(_showSellForm ? 'Close Form' : 'Post New Crop Listing'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: const Color(0xFF047857),
                          textStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Collapsible Form to Sell
          if (_showSellForm) ...[
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('NEW HARVEST LISTING', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Color(0xFF059669))),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _sellCropNameController,
                    decoration: const InputDecoration(
                      labelText: 'Crop / Produce Name *',
                      hintText: 'e.g. Bario Red Rice, Fresh Ginger',
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _sellPriceController,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Price (RM per kg) *',
                            hintText: '18.50',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextFormField(
                          controller: _sellStockController,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Stock (kg) *',
                            hintText: '500',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _sellLocationController,
                    decoration: const InputDecoration(
                      labelText: 'Harvest Location / Division',
                      hintText: 'Limbang Division',
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    height: 44,
                    child: ElevatedButton(
                      onPressed: _addNewSellListing,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF059669),
                        foregroundColor: Colors.white,
                      ),
                      child: const Text('Publish Harvest to Marketplace', style: TextStyle(fontWeight: FontWeight.bold)),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],

          // My Active Crop Listings
          const Text('MY ACTIVE HARVEST LISTINGS', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Colors.grey)),
          const SizedBox(height: 8),

          if (myCropListings.isEmpty) ...[
            const Center(child: Text('You have no active sell listings yet.')),
          ] else ...[
            ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: myCropListings.length,
              itemBuilder: (context, idx) {
                final crop = myCropListings[idx];
                return Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: const BorderSide(color: Color(0xFFE2E8F0))),
                  child: ListTile(
                    leading: ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: Image.network(crop['imageUrl'], width: 50, height: 50, fit: BoxFit.cover),
                    ),
                    title: Text(crop['name'], style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                    subtitle: Text('RM ${(crop['price'] as double).toStringAsFixed(2)} / kg • ${crop['stock']} kg in stock'),
                    trailing: IconButton(
                      icon: const Icon(LucideIcons.trash2, color: Colors.red, size: 18),
                      onPressed: () {
                        setState(() => _cropListings.removeWhere((c) => c['id'] == crop['id']));
                      },
                    ),
                  ),
                );
              },
            ),
          ],
        ],
      ),
    );
  }

  // Sub-View 2: Request (View request from others, my request for an item)
  Widget _buildRequestSubView() {
    return Column(
      children: [
        // Toggle Bar inside Request Sub-Tab
        Container(
          color: const Color(0xFFF8FAFC),
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Expanded(
                child: GestureDetector(
                  onTap: () => setState(() => _requestToggleIndex = 0),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    decoration: BoxDecoration(
                      color: _requestToggleIndex == 0 ? const Color(0xFF059669) : Colors.white,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFFCBD5E1)),
                    ),
                    child: Center(
                      child: Text(
                        'Requests from Others',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: _requestToggleIndex == 0 ? Colors.white : const Color(0xFF0F172A),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: GestureDetector(
                  onTap: () => setState(() => _requestToggleIndex = 1),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    decoration: BoxDecoration(
                      color: _requestToggleIndex == 1 ? const Color(0xFF059669) : Colors.white,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFFCBD5E1)),
                    ),
                    child: Center(
                      child: Text(
                        'My Requests',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: _requestToggleIndex == 1 ? Colors.white : const Color(0xFF0F172A),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),

        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: _requestToggleIndex == 0
                ? _buildRequestsFromOthersList()
                : _buildMyRequestsListAndForm(),
          ),
        ),
      ],
    );
  }

  Widget _buildRequestsFromOthersList() {
    final otherReqs = _allRequests.where((r) => r['isMyRequest'] == false).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'SOURCING DEMANDS FROM BUYERS & PARTNERS',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.grey),
        ),
        const SizedBox(height: 10),
        ListView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: otherReqs.length,
          itemBuilder: (context, idx) {
            final req = otherReqs[idx];
            return Card(
              margin: const EdgeInsets.only(bottom: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: const BorderSide(color: Color(0xFFE2E8F0)),
              ),
              child: Padding(
                padding: const EdgeInsets.all(14.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            req['title'],
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: const Color(0xFFECFDF5),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            'Max RM ${(req['maxPrice'] as double).toStringAsFixed(2)}/kg',
                            style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF047857)),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Requested by ${req['buyerName']} • ${req['location']}',
                      style: const TextStyle(fontSize: 11, color: Colors.grey),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      req['details'],
                      style: const TextStyle(fontSize: 12, color: Color(0xFF334155)),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Quantity: ${req['quantity']}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11)),
                        ElevatedButton.icon(
                          onPressed: () {
                            setState(() => _bottomNavIndex = 2); // go to chat
                          },
                          icon: const Icon(LucideIcons.messageSquare, size: 14),
                          label: const Text('Fulfill Request'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF059669),
                            foregroundColor: Colors.white,
                            textStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _buildMyRequestsListAndForm() {
    final myReqs = _allRequests.where((r) => r['isMyRequest'] == true).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'MY REQUESTS FOR ITEMS',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.grey),
            ),
            OutlinedButton.icon(
              onPressed: () => setState(() => _showRequestForm = !_showRequestForm),
              icon: Icon(_showRequestForm ? LucideIcons.minus : LucideIcons.plus, size: 14),
              label: Text(_showRequestForm ? 'Close' : 'Post Request', style: const TextStyle(fontSize: 11)),
            ),
          ],
        ),
        const SizedBox(height: 10),

        if (_showRequestForm) ...[
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('POST SOURCING DEMAND', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Color(0xFF059669))),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _reqTitleController,
                  decoration: const InputDecoration(labelText: 'Title / Item Needed *', isDense: true, border: OutlineInputBorder()),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _reqQtyController,
                        decoration: const InputDecoration(labelText: 'Quantity Needed *', hintText: '200kg', isDense: true, border: OutlineInputBorder()),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        controller: _reqMaxPriceController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Max Price (RM/kg)', hintText: '12.00', isDense: true, border: OutlineInputBorder()),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _reqDetailsController,
                  decoration: const InputDecoration(labelText: 'Details / Specifications', isDense: true, border: OutlineInputBorder()),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _addNewRequest,
                    style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF059669), foregroundColor: Colors.white),
                    child: const Text('Post Sourcing Request'),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],

        if (myReqs.isEmpty) ...[
          const Center(child: Text('You have not posted any sourcing requests yet.')),
        ] else ...[
          ListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: myReqs.length,
            itemBuilder: (context, idx) {
              final req = myReqs[idx];
              return Card(
                margin: const EdgeInsets.only(bottom: 10),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: const BorderSide(color: Color(0xFFE2E8F0))),
                child: ListTile(
                  title: Text(req['title'], style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                  subtitle: Text('Need: ${req['quantity']} • Max RM ${(req['maxPrice'] as double).toStringAsFixed(2)}/kg'),
                  trailing: IconButton(
                    icon: const Icon(LucideIcons.trash2, color: Colors.red, size: 18),
                    onPressed: () {
                      setState(() => _allRequests.removeWhere((r) => r['id'] == req['id']));
                    },
                  ),
                ),
              );
            },
          ),
        ],
      ],
    );
  }

  // ==========================================
  // TAB 1: MY ORDER (MY PURCHASED and ORDER from other)
  // ==========================================
  Widget _buildMyOrdersTab() {
    return Column(
      children: [
        // Sub-Tab Toggle Bar for Orders
        Container(
          color: Colors.white,
          padding: const EdgeInsets.all(12),
          child: Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() => _orderSubIndex = 0),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      decoration: BoxDecoration(
                        color: _orderSubIndex == 0 ? Colors.white : Colors.transparent,
                        borderRadius: BorderRadius.circular(8),
                        boxShadow: _orderSubIndex == 0 ? [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 4)] : null,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(LucideIcons.shoppingBag, size: 14, color: _orderSubIndex == 0 ? const Color(0xFF059669) : Colors.grey),
                          const SizedBox(width: 6),
                          Text(
                            'MY PURCHASED (Items I Buy)',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: _orderSubIndex == 0 ? const Color(0xFF0F172A) : Colors.grey,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() => _orderSubIndex = 1),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      decoration: BoxDecoration(
                        color: _orderSubIndex == 1 ? Colors.white : Colors.transparent,
                        borderRadius: BorderRadius.circular(8),
                        boxShadow: _orderSubIndex == 1 ? [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 4)] : null,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(LucideIcons.packageCheck, size: 14, color: _orderSubIndex == 1 ? const Color(0xFF059669) : Colors.grey),
                          const SizedBox(width: 6),
                          Text(
                            'ORDER FROM OTHERS',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: _orderSubIndex == 1 ? const Color(0xFF0F172A) : Colors.grey,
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
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: _orderSubIndex == 0 ? _buildMyPurchasedView() : _buildOrdersFromOthersView(),
          ),
        ),
      ],
    );
  }

  // MY PURCHASED View
  Widget _buildMyPurchasedView() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('PURCHASES & ORDERS PLACED BY ME', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.grey)),
        const SizedBox(height: 10),
        if (_myPurchasedOrders.isEmpty) ...[
          const Center(child: Text('No purchased orders placed yet.')),
        ] else ...[
          ListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _myPurchasedOrders.length,
            itemBuilder: (context, idx) {
              final ord = _myPurchasedOrders[idx];
              return Card(
                margin: const EdgeInsets.only(bottom: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: const BorderSide(color: Color(0xFFE2E8F0))),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(ord['id'], style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Colors.grey)),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: const Color(0xFFECFDF5),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(ord['status'], style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF047857))),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(ord['cropName'], style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                      Text('Seller: ${ord['seller']} • Qty: ${ord['quantity']} kg', style: const TextStyle(fontSize: 11, color: Colors.grey)),
                      const SizedBox(height: 6),
                      Text('Total: RM ${(ord['totalPrice'] as double).toStringAsFixed(2)}', style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF059669), fontSize: 13)),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () => setState(() => _bottomNavIndex = 2),
                              child: const Text('Chat Seller', style: TextStyle(fontSize: 11)),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ],
    );
  }

  // ORDER FROM OTHERS View
  Widget _buildOrdersFromOthersView() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('ORDERS RECEIVED FROM OTHER BUYERS', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.grey)),
        const SizedBox(height: 10),
        if (_ordersFromOthers.isEmpty) ...[
          const Center(child: Text('No orders received from others yet.')),
        ] else ...[
          ListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _ordersFromOthers.length,
            itemBuilder: (context, idx) {
              final ord = _ordersFromOthers[idx];
              return Card(
                margin: const EdgeInsets.only(bottom: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: const BorderSide(color: Color(0xFFE2E8F0))),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(ord['id'], style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Colors.grey)),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: const Color(0xFFEFF6FF),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(ord['status'], style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF1D4ED8))),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(ord['cropName'], style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                      Text('Buyer: ${ord['buyer']} • Qty: ${ord['quantity']} kg', style: const TextStyle(fontSize: 11, color: Colors.grey)),
                      const SizedBox(height: 6),
                      Text('Earnings: RM ${(ord['totalEarnings'] as double).toStringAsFixed(2)}', style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF059669), fontSize: 13)),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () => setState(() => _bottomNavIndex = 2),
                              child: const Text('Chat Buyer', style: TextStyle(fontSize: 11)),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ],
    );
  }

  // ==========================================
  // TAB 3: PROFILE (Personal or Business based on Login)
  // ==========================================
  Widget _buildProfileTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Profile mode switch banner
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Profile Mode: ${_accountType.toUpperCase()}',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                ),
                TextButton.icon(
                  onPressed: () {
                    setState(() {
                      _accountType = _accountType == 'personal' ? 'business' : 'personal';
                    });
                  },
                  icon: const Icon(LucideIcons.refreshCw, size: 14),
                  label: Text('Switch to ${_accountType == "personal" ? "Business" : "Personal"}'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          if (_accountType == 'personal') ...[
            _buildPersonalProfileView(),
          ] else ...[
            _buildBusinessProfileView(),
          ],
        ],
      ),
    );
  }

  Widget _buildPersonalProfileView() {
    return Column(
      children: [
        // Personal Header Card
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Column(
            children: [
              CircleAvatar(
                radius: 36,
                backgroundColor: const Color(0xFFECFDF5),
                child: const Icon(LucideIcons.userCheck, size: 36, color: Color(0xFF059669)),
              ),
              const SizedBox(height: 12),
              Text(_userName, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
              const SizedBox(height: 4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFFECFDF5),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Text(
                  'Personal Account (Individual Farmer / Buyer)',
                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF047857)),
                ),
              ),
              const SizedBox(height: 16),
              // Verification MyKAD Banner
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFF0FDF4),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFBBF7D0)),
                ),
                child: Row(
                  children: const [
                    Icon(LucideIcons.shieldCheck, color: Color(0xFF16A34A), size: 20),
                    SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('MYKAD IC VERIFIED', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Color(0xFF15803D))),
                          Text('MyKAD No: 880412-13-5411 • Soil Clearance Active', style: TextStyle(fontSize: 10, color: Color(0xFF166534))),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Personal Stats
        Row(
          children: [
            Expanded(child: _buildStatCard('Active Listings', '2', LucideIcons.sprout)),
            const SizedBox(width: 10),
            Expanded(child: _buildStatCard('Purchases', '3', LucideIcons.shoppingBag)),
            const SizedBox(width: 10),
            Expanded(child: _buildStatCard('Rating', '4.9 ★', LucideIcons.star)),
          ],
        ),
      ],
    );
  }

  Widget _buildBusinessProfileView() {
    return Column(
      children: [
        // Business Header Card
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Column(
            children: [
              CircleAvatar(
                radius: 36,
                backgroundColor: const Color(0xFFEFF6FF),
                child: const Icon(LucideIcons.building, size: 36, color: Color(0xFF1D4ED8)),
              ),
              const SizedBox(height: 12),
              Text(_userName, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
              const SizedBox(height: 4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFFEFF6FF),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Text(
                  'Business Account (Enterprise Sourcing Partner)',
                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF1E40AF)),
                ),
              ),
              const SizedBox(height: 16),
              // Verification SSM Banner
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFEFF6FF),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFBFDBFE)),
                ),
                child: Row(
                  children: const [
                    Icon(LucideIcons.building, color: Color(0xFF2563EB), size: 20),
                    SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('SSM BUSINESS REGISTRATION VERIFIED', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Color(0xFF1E40AF))),
                          Text('SSM No: 202401098221 • Sarawak Agrotech Wholesale Clearance', style: TextStyle(fontSize: 10, color: Color(0xFF1E3A8A))),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Business Stats
        Row(
          children: [
            Expanded(child: _buildStatCard('Bulk Purchases', '12', LucideIcons.packageCheck)),
            const SizedBox(width: 10),
            Expanded(child: _buildStatCard('Sourcing Reqs', '4', LucideIcons.fileText)),
            const SizedBox(width: 10),
            Expanded(child: _buildStatCard('Rating', '4.8 ★', LucideIcons.star)),
          ],
        ),
      ],
    );
  }

  Widget _buildStatCard(String label, String value, IconData icon) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        children: [
          Icon(icon, size: 20, color: const Color(0xFF059669)),
          const SizedBox(height: 6),
          Text(value, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          Text(label, style: const TextStyle(fontSize: 10, color: Colors.grey)),
        ],
      ),
    );
  }
}
