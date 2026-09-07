import 'package:flutter/material.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'chat_screen.dart';
import 'login_screen.dart';
import 'notification_screen.dart';

class BuyerScreen extends StatefulWidget {
  const BuyerScreen({super.key});

  @override
  State<BuyerScreen> createState() => _BuyerScreenState();
}

class _BuyerScreenState extends State<BuyerScreen> {
  int _bottomNavIndex = 0; // 0: Market, 1: Orders, 2: Messages
  bool _showNotifications = false;

  // Buyer search and filter parameters
  String _searchQuery = '';
  String _selectedCategory = 'All';
  String _selectedLocation = 'All Locations';
  String _selectedTag = 'All';
  String _selectedRating = 'All Ratings';

  // Section tabs for Sourcing Partner (Buyer)
  int _partnerSubsectionIndex = 0; // 0: Browse Crops, 1: Sourcing Requests

  // Global buyer requests (demands) list
  final List<Map<String, dynamic>> _buyerRequests = [
    {
      'id': 'req-1',
      'title': 'Need 500kg Organic Ginger',
      'buyerName': 'Kuching Food Terminal',
      'category': 'Vegetables',
      'location': 'Kuching Division',
      'quantity': '500kg',
      'maxPrice': 8.50,
      'details':
          'Sourcing organic highland ginger from local farms. Prefer Samarahan or Kuching area setup.',
      'tags': ['#organic', '#ginger', '#highvolume'],
      'date': 'Today',
    },
    {
      'id': 'req-2',
      'title': 'Sourcing Premium Black Pepper',
      'buyerName': 'Sarawak Spices Direct',
      'category': 'Spices',
      'location': 'Serian Division',
      'quantity': '200kg',
      'maxPrice': 35.00,
      'details':
          'Sourcing premium, fully sun-dried Sarawak certified black pepper. Needs export documentation.',
      'tags': ['#premium', '#blackpepper'],
      'date': 'Yesterday',
    },
    {
      'id': 'req-3',
      'title': 'Highland Bario White Rice',
      'buyerName': 'Borneo Agro Exporters',
      'category': 'Grains',
      'location': 'Limbang Division',
      'quantity': '1000kg',
      'maxPrice': 20.00,
      'details':
          'Bulk procurement of authentic premium light crop Bario white rice.',
      'tags': ['#bario', '#rice', '#heritage'],
      'date': '3 days ago',
    },
  ];

  final List<Map<String, dynamic>> _buyerSales = [
    {
      'id': 'sale-1',
      'title': 'Excess Sun-dried Sarawak Ginger',
      'category': 'Spices',
      'location': 'Kuching Division',
      'quantity': '100kg',
      'priceCategory': 'Standard',
      'price': 14.50,
      'timeLimitHours': 4,
      'timeLeft': '3h 48m',
      'details':
          'High premium quality Sarawak ginger, sun-dried. Surplus from bulk contract.',
      'date': 'Today',
    },
    {
      'id': 'sale-2',
      'title': 'Overstock Premium Honey Pomelos (Sibu)',
      'category': 'Fruits',
      'location': 'Sibu Division',
      'quantity': '200 units',
      'priceCategory': 'Low Price',
      'price': 2.50,
      'timeLimitHours': 8,
      'timeLeft': '7h 12m',
      'details':
          'Grade A sweet pomelos. Selling off low price due to warehouse capacity limits.',
      'date': 'Today',
    },
  ];

  final List<Map<String, dynamic>> _notifications = [
    {
      'id': 'fn-1',
      'title': 'Sourcing Interest Confirmed',
      'message':
          'Kuching Food Terminal has expressed interest in your Bario Red Rice list.',
      'time': 'Just now',
      'isRead': false,
      'type': 'order',
    },
    {
      'id': 'fn-2',
      'title': 'Market demand is high',
      'message':
          'Miri distributors are actively purchasing pesticide-free local tubers. Check current rates!',
      'time': '2 hours ago',
      'isRead': false,
      'type': 'info',
    },
    {
      'id': 'fn-4',
      'title': 'Governor Link Hub Secure',
      'message':
          'Your MyKAD verification link is active with Sarawak Digital Identity ledger.',
      'time': '1 day ago',
      'isRead': true,
      'type': 'success',
    },
    {
      'id': 'fn-5',
      'title': 'Portal Account Verified',
      'message':
          'Welcome to Sarawak Direct Harvest. Secure trading controls initialized.',
      'time': '2 days ago',
      'isRead': true,
      'type': 'success',
    },
  ];

  // Mock database mirroring the web platform with display images
  final List<Map<String, dynamic>> _cropListings = [
    {
      'id': 'l-1',
      'name': 'Bario Highland Red Rice',
      'farmer': 'Abang Ethan',
      'location': 'Bario / Limbang Division',
      'category': 'Grains',
      'price': 18.5,
      'stock': 450,
      'rating': 4.9,
      'tags': ['#organicharvest', '#heritage', '#bario'],
      'imageUrl':
          'https://images.unsplash.com/photo-1586201375761-83865001e31c?auto=format&fit=crop&w=400&q=80',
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
      'imageUrl':
          'https://images.unsplash.com/photo-1615485290382-441e4d049cb5?auto=format&fit=crop&w=400&q=80',
    },
    {
      'id': 'l-3',
      'name': 'Limbang Sweet Potatoes',
      'farmer': 'Abang Ethan',
      'location': 'Limbang Division',
      'category': 'Vegetables',
      'price': 6.20,
      'stock': 900,
      'rating': 4.6,
      'tags': ['#localgrow', '#sweetpotato'],
      'imageUrl':
          'https://images.unsplash.com/photo-1596003903067-bf5762a5c08e?auto=format&fit=crop&w=400&q=80',
    },
  ];

  // Active mock orders
  final List<Map<String, dynamic>> _myOrders = [
    {
      'id': 'SWK-3024',
      'cropName': 'Bario Highland Red Rice',
      'quantity': 50,
      'price': 925.00,
      'farmer': 'Abang Ethan',
      'phoneNumber': '012-3456789',
      'status': 'Preparing',
      'address': '123, Example Street, Kuching',
      'date': 'Today',
    },
    {
      'id': 'SWK-2945',
      'cropName': 'Genting Highlands Premium Pepper',
      'quantity': 20,
      'price': 680.00,
      'farmer': 'Douglas Panyau',
      'phoneNumber': '012-9876543',
      'status': 'Delivered',
      'address': 'No. 23, Unknown example residences, Kuching',
      'date': '3 days ago',
    },
  ];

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
                icon: const Icon(
                  LucideIcons.bell,
                  size: 18,
                  color: Colors.grey,
                ),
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
                      _notifications
                          .where((n) => n['isRead'] == false)
                          .length
                          .toString(),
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
          ),
        ],
        backgroundColor: Colors.white,
        elevation: 0.5,
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _bottomNavIndex,
        type: BottomNavigationBarType.fixed,
        selectedItemColor: const Color(0xFF059669),
        unselectedItemColor: Colors.grey,
        selectedLabelStyle: const TextStyle(
          fontWeight: FontWeight.w800,
          fontSize: 11,
        ),
        unselectedLabelStyle: const TextStyle(
          fontWeight: FontWeight.w600,
          fontSize: 11,
        ),
        onTap: (index) {
          setState(() {
            _bottomNavIndex = index;
            _showNotifications = false;
          });
        },
        items: const [
          BottomNavigationBarItem(
            icon: Icon(LucideIcons.store),
            label: 'Marketplace',
          ),
          BottomNavigationBarItem(
            icon: Icon(LucideIcons.shoppingBag),
            label: 'My Order',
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
              ? _buildBuyerMarket()
              : _bottomNavIndex == 1
              ? _buildOrderHistory()
              : _bottomNavIndex == 2
              ? const ChatScreen(initialSelectedUser: '')
              : _buildProfileScreen(),
          if (_showNotifications) ...[
            GestureDetector(
              onTap: () => setState(() => _showNotifications = false),
              child: Container(color: Colors.black.withOpacity(0.35)),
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

  Widget _buildBuyerMarket() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Tab switcher for Sourcing Partners (Buyers)
        Container(
          color: Colors.white,
          child: Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: () => setState(() => _partnerSubsectionIndex = 0),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(
                          color: _partnerSubsectionIndex == 0
                              ? const Color(0xFF059669)
                              : Colors.transparent,
                          width: 2.5,
                        ),
                      ),
                    ),
                    child: Text(
                      'Browse Crops',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                        color: _partnerSubsectionIndex == 0
                            ? const Color(0xFF059669)
                            : const Color(0xFF64748B),
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: InkWell(
                  onTap: () => setState(() => _partnerSubsectionIndex = 1),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(
                          color: _partnerSubsectionIndex == 1
                              ? const Color(0xFF059669)
                              : Colors.transparent,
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
                            color: _partnerSubsectionIndex == 1
                                ? const Color(0xFF059669)
                                : const Color(0xFF64748B),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 1.5,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFEF3C7),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            '${_buyerRequests.length}',
                            style: const TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFFB45309),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Expanded(
                child: InkWell(
                  onTap: () => setState(() => _partnerSubsectionIndex = 2),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(
                          color: _partnerSubsectionIndex == 2
                              ? const Color(0xFF059669)
                              : Colors.transparent,
                          width: 2.5,
                        ),
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          'Sell',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                            color: _partnerSubsectionIndex == 2
                                ? const Color(0xFF059669)
                                : const Color(0xFF64748B),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 1.5,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFE0F2FE),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            '${_buyerSales.length}',
                            style: const TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF0369A1),
                            ),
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
          child: _partnerSubsectionIndex == 0
              ? _buildBuyerCropsListing()
              : _partnerSubsectionIndex == 1
              ? _buildBuyerRequestsSection(isFarmerView: false)
              : _buildBuyerSalesSection(),
        ),
      ],
    );
  }

  Widget _buildBuyerCropsListing() {
    final List<String> allTags = ['All'];
    for (var crop in _cropListings) {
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
      'Limbang',
    ];

    final List<String> categories = [
      'All',
      'Grains',
      'Spices',
      'Vegetables',
      'Fruits',
      'Other',
    ];

    final List<String> ratings = ['All Ratings', '4.0+', '4.5+', '4.8+'];

    final filteredCrops = _cropListings.where((crop) {
      final mq = _searchQuery.toLowerCase();
      final pTags = crop['tags'] is List
          ? (crop['tags'] as List)
                .map((t) => t.toString().toLowerCase())
                .toList()
          : <String>[];

      final matchesSearch =
          mq.isEmpty ||
          crop['name'].toString().toLowerCase().contains(mq) ||
          crop['farmer'].toString().toLowerCase().contains(mq) ||
          pTags.any((t) => t.contains(mq));

      final matchesCategory =
          _selectedCategory == 'All' ||
          (crop['category'] != null &&
              crop['category'].toString().toLowerCase() ==
                  _selectedCategory.toLowerCase());

      final matchesLocation =
          _selectedLocation == 'All Locations' ||
          (crop['location'] != null &&
              crop['location'].toString().toLowerCase().contains(
                _selectedLocation.toLowerCase(),
              ));

      final matchesTag =
          _selectedTag == 'All' ||
          pTags.any((t) => t == _selectedTag.toLowerCase());
      final double cropRating = (crop['rating'] ?? 0).toDouble();

      final matchesRating =
          _selectedRating == 'All Ratings' ||
          (_selectedRating == '4.0+' && cropRating >= 4.0) ||
          (_selectedRating == '4.5+' && cropRating >= 4.5) ||
          (_selectedRating == '4.8+' && cropRating >= 4.8);
      return matchesSearch &&
          matchesCategory &&
          matchesLocation &&
          matchesTag &&
          matchesRating;
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          margin: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          padding: const EdgeInsets.all(16.0),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF0F172A), Color(0xFF1E293B)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: const [
              Text(
                'Highland Crop Sourcing Hub',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              SizedBox(height: 4),
              Text(
                'Direct-to-wholesale trade ledger backed by state ID verify processes.',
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
              TextField(
                onChanged: (val) => setState(() => _searchQuery = val),
                decoration: InputDecoration(
                  prefixIcon: const Icon(
                    LucideIcons.search,
                    size: 18,
                    color: Color(0xFF64748B),
                  ),
                  suffixIcon: _searchQuery.isNotEmpty
                      ? IconButton(
                          icon: const Icon(LucideIcons.x, size: 16),
                          onPressed: () => setState(() {
                            _searchQuery = '';
                          }),
                        )
                      : null,
                  hintText: 'Search crop names, farmer, tags...',
                  hintStyle: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF94A3B8),
                  ),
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
                            color: isSelected
                                ? Colors.white
                                : const Color(0xFF475569),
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
                          icon: const Icon(
                            LucideIcons.filter,
                            size: 14,
                            color: Color(0xFF64748B),
                          ),
                          isExpanded: true,
                          style: const TextStyle(
                            fontSize: 12,
                            color: Color(0xFF334155),
                            fontWeight: FontWeight.w600,
                          ),
                          items: divisions.map((div) {
                            return DropdownMenuItem<String>(
                              value: div,
                              child: Text(
                                div == 'All Locations'
                                    ? 'All Divisions'
                                    : '$div Division',
                              ),
                            );
                          }).toList(),
                          onChanged: (val) {
                            if (val != null)
                              setState(() => _selectedLocation = val);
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
                          value: _selectedRating,
                          isExpanded: true,
                          icon: const Icon(
                            Icons.star,
                            color: Colors.amber,
                            size: 16,
                          ),
                          items: ratings.map((rating) {
                            return DropdownMenuItem(
                              value: rating,
                              child: Text(rating),
                            );
                          }).toList(),
                          onChanged: (value) {
                            if (value != null) {
                              setState(() {
                                _selectedRating = value;
                              });
                            }
                          },
                        ),
                      ),
                    ),
                  ),
                  // Expanded(
                  //   child: Container(
                  //     padding: const EdgeInsets.symmetric(horizontal: 10),
                  //     decoration: BoxDecoration(
                  //       color: const Color(0xFFF8FAFC),
                  //       borderRadius: BorderRadius.circular(8),
                  //       border: Border.all(color: const Color(0xFFE2E8F0)),
                  //     ),
                  //     child: DropdownButtonHideUnderline(
                  //       child: DropdownButton<String>(
                  //         value: _selectedTag,
                  //         icon: const Icon(LucideIcons.tag, size: 14, color: Color(0xFF64748B)),
                  //         isExpanded: true,
                  //         style: const TextStyle(fontSize: 12, color: Color(0xFF334155), fontWeight: FontWeight.w600),
                  //         items: allTags.map((tag) {
                  //           return DropdownMenuItem<String>(
                  //             value: tag,
                  //             child: Text(tag == 'All' ? 'All Tags' : tag),
                  //           );
                  //         }).toList(),
                  //         onChanged: (val) {
                  //           if (val != null) setState(() => _selectedTag = val);
                  //         },
                  //       ),
                  //     ),
                  //   ),
                  // ),
                ],
              ),

              if (_searchQuery.isNotEmpty ||
                  _selectedCategory != 'All' ||
                  _selectedLocation != 'All Locations' ||
                  _selectedTag != 'All') ...[
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Filtering matched ${filteredCrops.length} crops',
                      style: const TextStyle(
                        fontSize: 11,
                        color: Color(0xFF64748B),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        padding: EdgeInsets.zero,
                        minimumSize: const Size(50, 20),
                      ),
                      icon: const Icon(
                        LucideIcons.x,
                        size: 12,
                        color: Colors.red,
                      ),
                      label: const Text(
                        'Reset',
                        style: TextStyle(
                          fontSize: 11,
                          color: Colors.red,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      onPressed: () {
                        setState(() {
                          _searchQuery = '';
                          _selectedCategory = 'All';
                          _selectedLocation = 'All Locations';
                          _selectedTag = 'All';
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
          child: filteredCrops.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32.0),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF1F5F9),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            LucideIcons.sliders,
                            size: 36,
                            color: Color(0xFF94A3B8),
                          ),
                        ),
                        const SizedBox(height: 16),
                        const Text(
                          'No crops match filters',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF475569),
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Try adjusting search or removing location limits.',
                          style: TextStyle(
                            fontSize: 11,
                            color: Color(0xFF94A3B8),
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  itemCount: filteredCrops.length,
                  itemBuilder: (context, index) {
                    return _buildCropCard(filteredCrops[index]);
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildCropCard(Map<String, dynamic> crop) {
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
                Container(
                  width: 55,
                  height: 55,
                  decoration: BoxDecoration(
                    color: const Color(0xFFECFDF5),
                    borderRadius: BorderRadius.circular(12),
                    image: crop['imageUrl'] != null
                        ? DecorationImage(
                            image: NetworkImage(crop['imageUrl']),
                            fit: BoxFit.cover,
                          )
                        : null,
                  ),
                  child: crop['imageUrl'] == null
                      ? const Center(
                          child: Icon(
                            LucideIcons.leaf,
                            color: Color(0xFF059669),
                            size: 24,
                          ),
                        )
                      : null,
                ),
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
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 13.5,
                                color: Color(0xFF0F172A),
                              ),
                            ),
                          ),
                          if (crop['tags'] != null && crop['tags'] is List)
                            ...((crop['tags'] as List)
                                .take(2)
                                .map(
                                  (tag) => Container(
                                    margin: const EdgeInsets.only(left: 4),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFD1FAE5),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      tag.toString(),
                                      style: const TextStyle(
                                        color: Color(0xFF065F46),
                                        fontSize: 9,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                )
                                .toList()),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          const Icon(
                            LucideIcons.user,
                            size: 12,
                            color: Colors.grey,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            crop['farmer'],
                            style: const TextStyle(
                              color: Colors.grey,
                              fontSize: 11,
                            ),
                          ),
                          const SizedBox(width: 6),
                          InkWell(
                            onTap: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (context) => FeedbackDirectoryScreen(
                                    isFarmer: false,
                                    currentUserName: 'Evelyn Wong',
                                    targetUserName:
                                        crop['farmer'] ?? 'Abang Ethan',
                                  ),
                                ),
                              );
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFEF3C7),
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(
                                  color: const Color(0xFFFDE68A),
                                ),
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.star,
                                    color: Colors.amber,
                                    size: 10,
                                  ),
                                  const SizedBox(width: 2),
                                  Text(
                                    '${crop['rating'] ?? 4.8} ↗',
                                    style: const TextStyle(
                                      color: Color(0xFF92400E),
                                      fontSize: 9,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          const Icon(
                            LucideIcons.mapPin,
                            size: 12,
                            color: Colors.grey,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            crop['location'].split(' ')[0],
                            style: const TextStyle(
                              color: Colors.grey,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2.5,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          crop['category'] ?? 'Produce',
                          style: const TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF475569),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Text(
                            'RM ${crop['price']}/kg',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                              color: Color(0xFF059669),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Text(
                            '• ${crop['stock']}kg in reserve',
                            style: const TextStyle(
                              color: Colors.grey,
                              fontSize: 11,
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
          const Divider(height: 1, color: Color(0xFFE2E8F0)),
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
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: const Text(
                      'Source Crop Now',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 1,
                  child: OutlinedButton(
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => ChatScreen(
                            initialSelectedUser: crop['farmer'],
                            initialMessage:
                                "Hi ${crop['farmer']}, I'm interested in sourcing your premium ${crop['name']}. Let's discuss transit logistics!",
                          ),
                        ),
                      );
                    },
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF059669),
                      side: const BorderSide(color: Color(0xFFCBD5E1)),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: const Icon(LucideIcons.messageSquare, size: 16),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _showOrderPlacementSheet(
    BuildContext context,
    Map<String, dynamic> crop,
  ) {
    final qtyController = TextEditingController();
    final addressController = TextEditingController();
    final contactController = TextEditingController();
    final postcodeController = TextEditingController();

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
                          'SOURCING CHECKOUT',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF0F172A),
                            letterSpacing: 0.5,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(LucideIcons.x, size: 20),
                          onPressed: () => Navigator.pop(bc),
                        ),
                      ],
                    ),
                    const Divider(),
                    const SizedBox(height: 12),

                    // Crop Summary Card inside sheet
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
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: const Color(0xFFECFDF5),
                              borderRadius: BorderRadius.circular(8),
                              image: crop['imageUrl'] != null
                                  ? DecorationImage(
                                      image: NetworkImage(crop['imageUrl']),
                                      fit: BoxFit.cover,
                                    )
                                  : null,
                            ),
                            child: crop['imageUrl'] == null
                                ? const Center(
                                    child: Icon(
                                      LucideIcons.leaf,
                                      color: Color(0xFF059669),
                                      size: 18,
                                    ),
                                  )
                                : null,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  crop['name'],
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13,
                                    color: Color(0xFF0F172A),
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Grown by: ${crop['farmer']} • ${crop['location'].split(' ')[0]}',
                                  style: const TextStyle(
                                    fontSize: 10,
                                    color: Colors.grey,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Text(
                            'RM ${crop['price']}/kg',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 13,
                              color: Color(0xFF059669),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Quantity Selection Label
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Sourcing Quantity (kg)',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 11,
                            color: Color(0xFF475569),
                          ),
                        ),
                        Text(
                          'Available Reserv: ${crop['stock']}kg',
                          style: const TextStyle(
                            fontSize: 10,
                            color: Colors.grey,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),

                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: qtyController,
                            keyboardType: TextInputType.number,
                            onChanged: (value) {
                              setSheetState(() {
                                // Trigger recalculation
                              });
                            },
                            decoration: const InputDecoration(
                              hintText: 'Enter quantity',
                              border: OutlineInputBorder(),
                              contentPadding: EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),

                    // Quick Quantity chips
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [50, 100, 250, 500].map((quickQty) {
                        final isSelected =
                            qtyController.text == quickQty.toString();
                        return Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 2.0,
                            ),
                            child: GestureDetector(
                              onTap: () {
                                setSheetState(() {
                                  qtyController.text = quickQty.toString();
                                });
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  color: isSelected
                                      ? const Color(0xFFECFDF5)
                                      : Colors.white,
                                  border: Border.all(
                                    color: isSelected
                                        ? const Color(0xFF059669)
                                        : const Color(0xFFCBD5E1),
                                  ),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Center(
                                  child: Text(
                                    '${quickQty}kg',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: isSelected
                                          ? const Color(0xFF065F46)
                                          : const Color(0xFF475569),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 16),

                    // Delivery / Destination Address
                    const Text(
                      'Delivery Location',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 11,
                        color: Color(0xFF475569),
                      ),
                    ),

                    const SizedBox(height: 8),

                    TextField(
                      controller: contactController,
                      decoration: const InputDecoration(
                        labelText: 'Contact Number',
                        hintText: 'e.g. 0123456789',
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                      ),
                    ),

                    const SizedBox(height: 8),

                    TextField(
                      controller: postcodeController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Postcode',
                        hintText: 'e.g. 93350',
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                      ),
                    ),

                    const SizedBox(height: 8),

                    TextField(
                      controller: addressController,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'Address / Landmark',
                        hintText: 'House No, Road Name, Landmark',
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Financial escrow summary breakdown
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Column(
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text(
                                'Sourcing cost',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: Colors.grey,
                                ),
                              ),
                              Text(
                                'RM ${rawPrice.toStringAsFixed(2)}',
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF0F172A),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text(
                                'Transit Safeguard Levy',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: Colors.grey,
                                ),
                              ),
                              Text(
                                'RM ${serviceFee.toStringAsFixed(2)}',
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: Color(0xFF0F172A),
                                ),
                              ),
                            ],
                          ),
                          const Divider(height: 16),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text(
                                'SECURE ESCROW TOTAL',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFF059669),
                                ),
                              ),
                              Text(
                                'RM ${totalPrice.toStringAsFixed(2)}',
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFF059669),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),

                    // Checkout / Place Order button
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF059669),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        elevation: 0,
                      ),
                      onPressed: qty <= 0
                          ? null
                          : () {
                              setState(() {
                                _myOrders.insert(0, {
                                  'id': 'SWK-${_myOrders.length + 3025}',
                                  'cropName': crop['name'],
                                  'quantity': qty,
                                  'price': totalPrice,
                                  'farmer': crop['farmer'],
                                  'status': 'Pending',
                                  'address': addressController.text.isNotEmpty
                                      ? addressController.text
                                      : 'Pending Destination Spec',
                                  'date': 'Today',
                                });

                                _notifications.insert(0, {
                                  'id':
                                      'sn-order-${DateTime.now().millisecondsSinceEpoch}',
                                  'title': 'Sourcing Order Placed',
                                  'message':
                                      'Successfully requested ${qty}kg of ${crop['name']} from farmer ${crop['farmer']} (RM ${totalPrice.toStringAsFixed(2)}).',
                                  'time': 'Just now',
                                  'isRead': false,
                                  'type': 'order',
                                });

                                _bottomNavIndex =
                                    1; // Sourcing contracts / Orders tab
                              });

                              Navigator.pop(bc);
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'Sourcing contract requested for ${qty}kg of ${crop['name']}!',
                                  ),
                                  backgroundColor: const Color(0xFF059669),
                                ),
                              );
                            },
                      child: const Text(
                        'Confirm Sourcing Order',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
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

  Widget _buildBuyerRequestsSection({required bool isFarmerView}) {
    return Container(
      color: const Color(0xFFF8FAFC),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Container(
          //   padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          //   color: const Color(0xFFEFF6FF),
          //   child: Row(
          //     children: const [
          //       Icon(LucideIcons.info, size: 18, color: Color(0xFF2563EB)),
          //       SizedBox(width: 8),
          //       Expanded(
          //         child: Text(
          //           'SOURCING POSTS: Broadcast exact produce requirements to active highland agricultural networks.',
          //           style: TextStyle(
          //             fontSize: 11,
          //             color: Color(0xFF1E40AF),
          //             fontWeight: FontWeight.w500,
          //           ),
          //         ),
          //       ),
          //     ],
          //   ),
          // ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
            child: Row(
              children: [
                const Text(
                  'PUBLISHED DEALS & DEMANDS',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 11,
                    color: Color(0xFF64748B),
                    letterSpacing: 0.5,
                  ),
                ),
                const Spacer(),
                ElevatedButton.icon(
                  onPressed: _showAddRequestSheet,
                  icon: const Icon(
                    LucideIcons.plus,
                    size: 12,
                    color: Colors.white,
                  ),
                  label: const Text(
                    'Post Request',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0F172A),
                    minimumSize: const Size(80, 28),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(6),
                    ),
                    elevation: 0,
                  ),
                ),
              ],
            ),
          ),

          Expanded(
            child: _buyerRequests.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32.0),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            LucideIcons.sliders,
                            size: 36,
                            color: Colors.grey[400],
                          ),
                          const SizedBox(height: 12),
                          const Text(
                            'No sourcing requests found',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: Colors.grey,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    itemCount: _buyerRequests.length,
                    itemBuilder: (context, index) {
                      final req = _buyerRequests[index];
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
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFEFF6FF),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    req['category'] ?? 'Other',
                                    style: const TextStyle(
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w800,
                                      color: Color(0xFF1D4ED8),
                                    ),
                                  ),
                                ),
                                Text(
                                  req['date'] ?? '',
                                  style: const TextStyle(
                                    fontSize: 10,
                                    color: Color(0xFF94A3B8),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Text(
                              req['title'] ?? '',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                                color: Color(0xFF0F172A),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                const Icon(
                                  LucideIcons.user,
                                  size: 12,
                                  color: Colors.grey,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  req['buyerName'] ?? 'Distributor',
                                  style: const TextStyle(
                                    color: Colors.grey,
                                    fontSize: 11,
                                  ),
                                ),
                                const SizedBox(width: 14),
                                const Icon(
                                  LucideIcons.mapPin,
                                  size: 12,
                                  color: Colors.grey,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  req['location'] ?? 'Sarawak',
                                  style: const TextStyle(
                                    color: Colors.grey,
                                    fontSize: 11,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF8FAFC),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                req['details'] ?? '',
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  height: 1.4,
                                  color: Color(0xFF475569),
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'QTY REQUESTED',
                                      style: TextStyle(
                                        fontSize: 8,
                                        fontWeight: FontWeight.bold,
                                        color: Color(0xFF94A3B8),
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      req['quantity'] ?? 'Any',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                        color: Color(0xFF1E293B),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(width: 32),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'TARGET MAX PRICE',
                                      style: TextStyle(
                                        fontSize: 8,
                                        fontWeight: FontWeight.bold,
                                        color: Color(0xFF94A3B8),
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'RM ${req['maxPrice']}/kg',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w800,
                                        color: Color(0xFF059669),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            if (req['tags'] is List)
                              Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                children: (req['tags'] as List)
                                    .map(
                                      (tag) => Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFF1F5F9),
                                          borderRadius: BorderRadius.circular(
                                            4,
                                          ),
                                        ),
                                        child: Text(
                                          tag.toString(),
                                          style: const TextStyle(
                                            fontSize: 9,
                                            color: Color(0xFF64748B),
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                    )
                                    .toList(),
                              ),
                            const SizedBox(height: 14),
                            if (!isFarmerView)
                              Row(
                                children: [
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      onPressed: () =>
                                          _showEditRequestSheet(req),
                                      icon: const Icon(
                                        LucideIcons.edit,
                                        size: 14,
                                        color: Color(0xFF0F172A),
                                      ),
                                      label: const Text(
                                        'Edit Request',
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: Color(0xFF0F172A),
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      style: OutlinedButton.styleFrom(
                                        side: const BorderSide(
                                          color: Color(0xFFCBD5E1),
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            8,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      onPressed: () {
                                        setState(() {
                                          _buyerRequests.removeAt(index);
                                        });
                                        ScaffoldMessenger.of(
                                          context,
                                        ).showSnackBar(
                                          const SnackBar(
                                            content: Text(
                                              'Sourcing request deleted.',
                                            ),
                                          ),
                                        );
                                      },
                                      icon: const Icon(
                                        LucideIcons.trash2,
                                        size: 14,
                                        color: Colors.red,
                                      ),
                                      label: const Text(
                                        'Delete',
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: Colors.red,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      style: OutlinedButton.styleFrom(
                                        side: BorderSide(
                                          color: Colors.red.shade100,
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            8,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              )
                            else
                              SizedBox(
                                height: 34,
                                child: OutlinedButton.icon(
                                  onPressed: () {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text(
                                          'Sourcing request is live. Farmers are actively reviewing your target price.',
                                        ),
                                      ),
                                    );
                                  },
                                  icon: const Icon(
                                    LucideIcons.check,
                                    size: 14,
                                    color: Color(0xFF475569),
                                  ),
                                  label: const Text(
                                    'Deal Request Active',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: Color(0xFF475569),
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  style: OutlinedButton.styleFrom(
                                    side: const BorderSide(
                                      color: Color(0xFFCBD5E1),
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                  ),
                                ),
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

  void _showAddRequestSheet() {
    final titleController = TextEditingController();
    final quantityController = TextEditingController();
    final maxPriceController = TextEditingController();
    final detailsController = TextEditingController();
    final tagsController = TextEditingController();
    String selectedCategory = 'Vegetables';
    String selectedLocation = 'Kuching Division';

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
                          'POST SOURCING DEMAND',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF0F172A),
                          ),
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
                        labelStyle: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                        hintText: 'e.g. Need 400kg Premium Raw White Pepper',
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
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
                              labelStyle: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                              border: OutlineInputBorder(),
                              contentPadding: EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 8,
                              ),
                            ),
                            items:
                                [
                                      'Vegetables',
                                      'Fruits',
                                      'Spices',
                                      'Grains',
                                      'Other',
                                    ]
                                    .map(
                                      (cat) => DropdownMenuItem(
                                        value: cat,
                                        child: Text(
                                          cat,
                                          style: const TextStyle(fontSize: 12),
                                        ),
                                      ),
                                    )
                                    .toList(),
                            onChanged: (val) {
                              if (val != null)
                                setSheetState(() => selectedCategory = val);
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            value: selectedLocation,
                            decoration: const InputDecoration(
                              labelText: 'Sarawak Division',
                              labelStyle: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                              border: OutlineInputBorder(),
                              contentPadding: EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 8,
                              ),
                            ),
                            items:
                                [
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
                                      'Limbang Division',
                                    ]
                                    .map(
                                      (div) => DropdownMenuItem(
                                        value: div,
                                        child: Text(
                                          div.split(' ')[0],
                                          style: const TextStyle(fontSize: 12),
                                        ),
                                      ),
                                    )
                                    .toList(),
                            onChanged: (val) {
                              if (val != null)
                                setSheetState(() => selectedLocation = val);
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
                              contentPadding: EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: maxPriceController,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            decoration: const InputDecoration(
                              labelText: 'Offer Target Max Price (RM/kg)',
                              hintText: 'e.g. 15.00',
                              border: OutlineInputBorder(),
                              contentPadding: EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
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
                        hintText:
                            'Describe organic terms, transport logs, moisture etc.',
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: tagsController,
                      decoration: const InputDecoration(
                        labelText: 'Tags (comma separated)',
                        hintText: 'e.g. #organic, #pepper, #premium',
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF0F172A),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      onPressed: () {
                        if (titleController.text.isEmpty) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Please specify a title for the crop request.',
                              ),
                            ),
                          );
                          return;
                        }

                        final rawTagsAndHash = tagsController.text.trim();
                        List<String> tagsList = [];
                        if (rawTagsAndHash.isNotEmpty) {
                          tagsList = rawTagsAndHash
                              .split(',')
                              .map(
                                (tag) => tag.trim().startsWith('#')
                                    ? tag.trim()
                                    : '#${tag.trim()}',
                              )
                              .where((tag) => tag.length > 1)
                              .toList();
                        } else {
                          tagsList = [
                            '#demand',
                            '#${selectedCategory.toLowerCase()}',
                          ];
                        }

                        final priceVal =
                            double.tryParse(maxPriceController.text) ?? 5.50;

                        setState(() {
                          _buyerRequests.insert(0, {
                            'id':
                                'req-${DateTime.now().millisecondsSinceEpoch}',
                            'title': titleController.text,
                            'buyerName': 'Kuching Food Terminal (Self)',
                            'category': selectedCategory,
                            'location': selectedLocation,
                            'quantity': quantityController.text.isNotEmpty
                                ? quantityController.text
                                : 'Negotiable',
                            'maxPrice': priceVal,
                            'details': detailsController.text.isNotEmpty
                                ? detailsController.text
                                : 'No additional terms described.',
                            'tags': tagsList,
                            'date': 'Just now',
                          });

                          _notifications.insert(0, {
                            'id':
                                'fn-req-${DateTime.now().millisecondsSinceEpoch}',
                            'title': '📋 Sourcing Request Live',
                            'message':
                                'Successfully broadcasted demand for ${titleController.text} (Max limit: RM ${priceVal.toStringAsFixed(2)}/kg).',
                            'time': 'Just now',
                            'isRead': false,
                            'type': 'info',
                          });
                        });

                        Navigator.pop(bc);
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Sourcing request successfully broadcasted over Sarawak harvest networks!',
                            ),
                            backgroundColor: Color(0xFF059669),
                          ),
                        );
                      },
                      child: const Text(
                        'PUBLISH SOURCING DEMAND',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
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

  Widget _buildOrderHistory() {
    return ListView(
      padding: const EdgeInsets.all(16.0),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'MY PURCHASED CROP ORDERS',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 11,
                color: Colors.grey,
                letterSpacing: 1.1,
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: const Color(0xFFECFDF5),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '${_myOrders.length} Contracts',
                style: const TextStyle(
                  fontSize: 10,
                  color: Color(0xFF059669),
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        ..._myOrders.map((ord) {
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
                      'ORDER #${ord['id']}',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                        fontFamily: 'monospace',
                        color: Color(0xFF0F172A),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: isDelivered
                            ? const Color(0xFFECFDF5)
                            : const Color(0xFFFFFBEB),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        ord['status'],
                        style: TextStyle(
                          color: isDelivered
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
                            ord['cropName'],
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                              color: Color(0xFF0F172A),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Sourced from: ${ord['farmer']} • ${ord['quantity']}kg',
                            style: const TextStyle(
                              color: Colors.grey,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      'RM ${ord['price'].toStringAsFixed(2)}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                        color: Color(0xFF059669),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      LucideIcons.mapPin,
                      size: 14,
                      color: Colors.grey,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Delivery to: ${ord['address']}',
                        style: const TextStyle(
                          color: Colors.grey,
                          fontSize: 11,
                        ),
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
                        icon: const Icon(
                          LucideIcons.fileText,
                          size: 13,
                          color: Color(0xFF0F172A),
                        ),
                        label: const Text(
                          'Trade Invoice',
                          style: TextStyle(
                            fontSize: 11,
                            color: Color(0xFF0F172A),
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: Color(0xFFCBD5E1)),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 8),
                        ),
                      ),
                    ),

                    const SizedBox(width: 8),

                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () =>
                            _showTransactionHistoryDialog(context, ord),
                        icon: const Icon(
                          LucideIcons.history,
                          size: 13,
                          color: Color(0xFF059669),
                        ),
                        label: const Text(
                          'History',
                          style: TextStyle(
                            fontSize: 11,
                            color: Color(0xFF059669),
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: Color(0xFF059669)),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 8),
                        ),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 14),
                // --- Delivery Proof Viewer for Buyer ---
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF0FDF4),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFDCFCE7)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'DELIVERY PROOF BY FARMER',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF166534),
                              letterSpacing: 0.8,
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: hasProof
                                  ? const Color(0xFFD1FAE5)
                                  : const Color(0xFFFEF3C7),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              hasProof ? 'Attached' : 'Pending Upload',
                              style: TextStyle(
                                fontSize: 8,
                                fontWeight: FontWeight.bold,
                                color: hasProof
                                    ? const Color(0xFF065F46)
                                    : const Color(0xFFB45309),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      if (hasProof) ...[
                        Row(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: Image.network(
                                ord['deliveryProofImg'] ??
                                    'https://images.unsplash.com/photo-1586528116311-ad8dd3c8310d?auto=format&fit=crop&w=400&q=80',
                                width: 50,
                                height: 50,
                                fit: BoxFit.cover,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Real-time cargo image received.',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  if (!isDelivered)
                                    ElevatedButton(
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: const Color(
                                          0xFF059669,
                                        ),
                                        foregroundColor: Colors.white,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 4,
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            4,
                                          ),
                                        ),
                                        elevation: 0,
                                      ),
                                      onPressed: () {
                                        setState(() {
                                          ord['status'] = 'Delivered';
                                        });
                                        ScaffoldMessenger.of(
                                          context,
                                        ).showSnackBar(
                                          const SnackBar(
                                            content: Text(
                                              'Delivery confirmed! Payment released to farmer successfully.',
                                            ),
                                          ),
                                        );
                                      },
                                      child: const Text(
                                        'Confirm Order & Release Funds',
                                        style: TextStyle(
                                          fontSize: 9,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    )
                                  else
                                    const Text(
                                      'Secured funds transferred ✓',
                                      style: TextStyle(
                                        fontSize: 9,
                                        color: Color(0xFF059669),
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ] else ...[
                        const Text(
                          'Waiting for farmer to upload direct delivery dispatch proof.',
                          style: TextStyle(
                            fontSize: 10,
                            color: Colors.grey,
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                        // Simulation helper to let buyer trigger a proof flow
                        const SizedBox(height: 6),
                        GestureDetector(
                          onTap: () {
                            setState(() {
                              ord['deliveryProofImg'] =
                                  'https://images.unsplash.com/photo-1586528116311-ad8dd3c8310d?auto=format&fit=crop&w=400&q=80';
                            });
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Simulated delivery proof received from Farmer.',
                                ),
                              ),
                            );
                          },
                          child: const Text(
                            'Click to simulate proof receipt',
                            style: TextStyle(
                              fontSize: 9,
                              color: Colors.blueAccent,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),

                // --- Buyer Rating to Farmer Section ---
                if (isDelivered) ...[
                  const SizedBox(height: 12),
                  const Divider(color: Color(0xFFE2E8F0)),
                  if (ord['farmerRating'] != null) ...[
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
                          const Text(
                            '⭐ Your Rating for Farmer logged:',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF166534),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Row(
                            children: List.generate(
                              ord['farmerRating'],
                              (i) => const Icon(
                                Icons.star,
                                color: Colors.amber,
                                size: 14,
                              ),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '"${ord['farmerFeedback']}"',
                            style: const TextStyle(
                              fontSize: 10,
                              fontStyle: FontStyle.italic,
                              color: Colors.grey,
                            ),
                          ),
                        ],
                      ),
                    ),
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
                          const Text(
                            'Give Rating and Feedback to Farmer',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: List.generate(5, (index) {
                              final int currentRatingSelection =
                                  ord['tempRating'] ?? 5;
                              return GestureDetector(
                                onTap: () {
                                  setState(() {
                                    ord['tempRating'] = index + 1;
                                  });
                                },
                                child: Icon(
                                  index < currentRatingSelection
                                      ? Icons.star
                                      : Icons.star_border,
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
                              hintStyle: TextStyle(
                                fontSize: 11,
                                color: Colors.grey,
                              ),
                              filled: true,
                              fillColor: Colors.white,
                              contentPadding: EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 8,
                              ),
                              border: OutlineInputBorder(
                                borderSide: BorderSide(
                                  color: Color(0xFFCBD5E1),
                                ),
                                borderRadius: BorderRadius.all(
                                  Radius.circular(6),
                                ),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderSide: BorderSide(
                                  color: Color(0xFFE2E8F0),
                                ),
                                borderRadius: BorderRadius.all(
                                  Radius.circular(6),
                                ),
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
                                padding: const EdgeInsets.symmetric(
                                  vertical: 8,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                elevation: 0,
                              ),
                              onPressed: () {
                                final text = ord['tempFeedback'] ?? '';
                                if (text.toString().trim().isEmpty) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                        '⚠️ Please write some feedback before submitting.',
                                      ),
                                    ),
                                  );
                                  return;
                                }
                                setState(() {
                                  ord['farmerRating'] = ord['tempRating'] ?? 5;
                                  ord['farmerFeedback'] = text;
                                });
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                      '⭐ Rating & feedback logged! Visible on community listings.',
                                    ),
                                  ),
                                );
                              },
                              child: const Text(
                                'Submit Review',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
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
        final String farmerName = ord['farmer'] ?? 'Abang Ethan';
        final String buyerName = 'Evelyn Wong';
        final String orderId = ord['id'] ?? 'SWK-0000';
        final String dateStr = ord['date'] ?? 'Today';

        return Dialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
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
                          const Icon(
                            LucideIcons.sprout,
                            color: Color(0xFF059669),
                            size: 20,
                          ),
                          const SizedBox(width: 6),
                          const Text(
                            'SwkHarvest',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 16,
                              color: Color(0xFF059669),
                            ),
                          ),
                        ],
                      ),
                      IconButton(
                        icon: const Icon(Icons.close, size: 18),
                        onPressed: () => Navigator.pop(context),
                      ),
                    ],
                  ),
                  const Divider(color: Color(0xFFE2E8F0)),
                  const SizedBox(height: 10),
                  const Center(
                    child: Text(
                      'OFFICIAL DIGITAL TRADE INVOICE',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 13,
                        color: Color(0xFF1E293B),
                        letterSpacing: 0.8,
                      ),
                    ),
                  ),
                  const SizedBox(height: 15),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'INVOICE NO',
                            style: TextStyle(
                              fontSize: 8,
                              color: Colors.grey,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            orderId,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 11,
                              fontFamily: 'monospace',
                            ),
                          ),
                        ],
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          const Text(
                            'DATE ISSUED',
                            style: TextStyle(
                              fontSize: 8,
                              color: Colors.grey,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            dateStr,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 11,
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
                        const Text(
                          'SUPPLIER (SENDER)',
                          style: TextStyle(
                            fontSize: 8,
                            color: Color(0xFF059669),
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          farmerName,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 11,
                          ),
                        ),
                        const Text(
                          'Registered Highlands Farmer Hub',
                          style: TextStyle(fontSize: 9, color: Colors.grey),
                        ),
                        const Divider(height: 12),
                        const Text(
                          'RECIPIENT (BUYER)',
                          style: TextStyle(
                            fontSize: 8,
                            color: Color(0xFF1D4ED8),
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          buyerName,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 11,
                          ),
                        ),
                        Text(
                          ord['address'] ?? 'Sarawak Agro Depot',
                          style: const TextStyle(
                            fontSize: 9,
                            color: Colors.grey,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 15),
                  const Text(
                    'ORDERED ITEMS',
                    style: TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.bold,
                      color: Colors.grey,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    decoration: BoxDecoration(
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Column(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 6,
                          ),
                          color: const Color(0xFFF1F5F9),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: const [
                              Expanded(
                                child: Text(
                                  'Crop Produce',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 9,
                                  ),
                                ),
                              ),
                              Text(
                                'Qty',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 9,
                                ),
                              ),
                              SizedBox(
                                width: 40,
                                child: Text(
                                  'Rate',
                                  textAlign: TextAlign.right,
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 9,
                                  ),
                                ),
                              ),
                              SizedBox(
                                width: 60,
                                child: Text(
                                  'Subtotal',
                                  textAlign: TextAlign.right,
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 9,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 8,
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  ord['cropName'] ?? '',
                                  style: const TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                              Text(
                                '${qty}kg',
                                style: const TextStyle(fontSize: 10),
                              ),
                              SizedBox(
                                width: 40,
                                child: Text(
                                  'RM${unitPrice.toStringAsFixed(2)}',
                                  textAlign: TextAlign.right,
                                  style: const TextStyle(fontSize: 10),
                                ),
                              ),
                              SizedBox(
                                width: 60,
                                child: Text(
                                  'RM${itemPrice.toStringAsFixed(2)}',
                                  textAlign: TextAlign.right,
                                  style: const TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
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
                          const Text(
                            'GOVERNMENT TAX',
                            style: TextStyle(
                              fontSize: 8,
                              color: Colors.grey,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const Text(
                            'SST 0% Exempted',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 10,
                              color: Color(0xFF059669),
                            ),
                          ),
                        ],
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          const Text(
                            'TOTAL AMOUNT DUE',
                            style: TextStyle(
                              fontSize: 8,
                              color: Colors.grey,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            'RM ${itemPrice.toStringAsFixed(2)}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 14,
                              color: Color(0xFF059669),
                            ),
                          ),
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
                        Icon(
                          LucideIcons.shieldCheck,
                          size: 12,
                          color: Color(0xFF1D4ED8),
                        ),
                        SizedBox(width: 4),
                        Text(
                          'Verified on Sarawak Agro Digital Trust Ledger',
                          style: TextStyle(
                            fontSize: 8.5,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF1E40AF),
                          ),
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
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(6),
                        ),
                        elevation: 0,
                      ),
                      onPressed: () {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            backgroundColor: const Color(0xFF059669),
                            content: const Row(
                              children: [
                                Icon(Icons.check_circle, color: Colors.white),
                                SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'PDF Invoice downloaded successfully!',
                                    style: TextStyle(color: Colors.white),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                      icon: const Icon(LucideIcons.download, size: 12),
                      label: const Text(
                        'Save Offline Invoice (PDF)',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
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

  void _showTransactionHistoryDialog(
    BuildContext context,
    Map<String, dynamic> order,
  ) {
    final transactions = [
      {
        'title': 'Order Created',
        'time': order['date'],
        'status': 'Completed',
        'icon': LucideIcons.shoppingCart,
      },
      {
        'title': 'Farmer Accepted Order',
        'status': 'Completed',
        'icon': LucideIcons.checkCircle,
      },
      {
        'title': 'Preparing Produce',
        'time': 'Today',
        'status':
            order['status'] == 'Preparing' || order['status'] == 'Delivered'
            ? 'Completed'
            : 'Pending',
        'icon': LucideIcons.package,
      },
      {
        'title': 'Out for Delivery',
        'time': 'Pending',
        'status': order['status'] == 'Delivered' ? 'Completed' : 'Pending',
        'icon': LucideIcons.truck,
      },
      {
        'title': 'Delivered',
        'time': order['status'] == 'Delivered' ? 'Completed' : 'Pending',
        'status': order['status'] == 'Delivered' ? 'Completed' : 'Pending',
        'icon': LucideIcons.badgeCheck,
      },
      {
        'title': 'Payment Received',
        'status': 'Completed',
        'icon': LucideIcons.wallet,
      },
    ];

    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Transaction History'),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView.separated(
            shrinkWrap: true,
            itemCount: transactions.length,
            separatorBuilder: (_, __) => const Divider(),
            itemBuilder: (context, index) {
              final t = transactions[index];

              final completed = t['status'] == 'Completed';

              return ListTile(
                onTap: t['title'] == 'Payment Received'
                    ? () => _showPaymentReceipt(context, order)
                    : null,
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(
                  backgroundColor: completed
                      ? const Color(0xFFECFDF5)
                      : Colors.grey.shade200,
                  child: Icon(
                    t['icon'] as IconData,
                    color: completed ? const Color(0xFF059669) : Colors.grey,
                    size: 18,
                  ),
                ),
                title: Text(
                  t['title'].toString(),
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
                subtitle: Text(t['time'].toString()),
                trailing: Chip(
                  label: Text(
                    t['status'].toString(),
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  void _showPaymentReceipt(BuildContext context, Map<String, dynamic> order) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text("Payment Receipt"),
        content: const Text("View the successful payment transaction receipt?"),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Close"),
          ),
          ElevatedButton(
            onPressed: () {
              _generatePaymentReceipt(order);
            },
            child: const Text("View Receipt"),
          ),
        ],
      ),
    );
  }

  Future<void> _generatePaymentReceipt(Map<String, dynamic> order) async {
    final pdf = pw.Document();

    pdf.addPage(
      pw.Page(
        build: (context) {
          return pw.Padding(
            padding: const pw.EdgeInsets.all(24),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  'SWKHARVEST',
                  style: pw.TextStyle(
                    fontSize: 24,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),

                pw.Text(
                  'PAYMENT RECEIPT',
                  style: pw.TextStyle(
                    fontSize: 18,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),

                pw.SizedBox(height: 20),

                pw.Divider(),

                pw.Text(
                  'Transaction Status: SUCCESS',
                  style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                ),

                pw.SizedBox(height: 10),

                pw.Text(
                  'Transaction ID: TXN-${DateTime.now().millisecondsSinceEpoch}',
                ),

                pw.Text('Order ID: ${order['id']}'),

                pw.Text('Buyer: Evelyn Wong'),

                pw.Text('Farmer: ${order['farmer']}'),

                pw.Text('Crop: ${order['cropName']}'),

                pw.Text('Quantity: ${order['quantity']} kg'),

                pw.Text('Amount Paid: RM ${order['price'].toStringAsFixed(2)}'),

                pw.Text('Payment Method: FPX Online Banking'),

                pw.Text('Payment Date: ${DateTime.now()}'),

                pw.Divider(),

                pw.SizedBox(height: 20),

                pw.Text(
                  'Thank you for purchasing through SwkHarvest.',
                  style: const pw.TextStyle(fontSize: 12),
                ),
              ],
            ),
          );
        },
      ),
    );

    await Printing.layoutPdf(onLayout: (format) async => pdf.save());
  }

  Widget _buildProfileScreen() {
    const userEmail = 'partner@swkharvest.com';
    const userName = 'Evelyn Wong';
    const userLoc = 'Kuching Division';
    const verificationCode = 'Gov-SSM: 201903234912';

    return ListView(
      padding: const EdgeInsets.all(24.0),
      children: [
        Center(
          child: Column(
            children: [
              Container(
                width: 100,
                height: 100,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFFECFDF5),
                  border: Border.all(color: const Color(0xFF059669), width: 3),
                  image: const DecorationImage(
                    image: NetworkImage(
                      'https://images.unsplash.com/photo-1494790108377-be9c29b29330?auto=format&fit=crop&w=150&q=80',
                    ),
                    fit: BoxFit.cover,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                userName,
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 20,
                  color: Color(0xFF0F172A),
                ),
              ),
              const SizedBox(height: 4),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFECFDF5),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Text(
                  'Business',
                  style: TextStyle(
                    color: Color(0xFF059669),
                    fontWeight: FontWeight.bold,
                    fontSize: 11,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 32),
        const Text(
          'ACCOUNT SPECIFICATIONS',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 11,
            color: Colors.grey,
            letterSpacing: 1.1,
          ),
        ),
        const SizedBox(height: 12),
        _buildProfileItem(LucideIcons.mail, 'Email Address', userEmail),
        _buildProfileItem(LucideIcons.mapPin, 'Divisional Office', userLoc),
        _buildProfileItem(
          LucideIcons.shieldCheck,
          'Official Credentials',
          verificationCode,
        ),
        _buildProfileItem(LucideIcons.calendar, 'Member Since', 'January 2025'),
        const SizedBox(height: 12),
        InkWell(
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => const FeedbackDirectoryScreen(
                  isFarmer: false,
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
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF166534),
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'View and filter reviews given by trade partners',
                        style: TextStyle(
                          fontSize: 10,
                          color: Color(0xFF15803D),
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.arrow_forward_ios,
                  size: 14,
                  color: Colors.green.shade700,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 24),
        ElevatedButton.icon(
          onPressed: _handleLogout,
          icon: const Icon(LucideIcons.logOut, size: 16, color: Colors.white),
          label: const Text(
            'Sign Out',
            style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white),
          ),
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.red.shade600,
            padding: const EdgeInsets.symmetric(vertical: 14),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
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
                style: const TextStyle(
                  fontSize: 10,
                  color: Colors.grey,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF0F172A),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildBuyerSalesSection() {
    return Container(
      color: const Color(0xFFF8FAFC),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Container(
          //   padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          //   color: const Color(0xFFECFDF5),
          //   child: Row(
          //     children: const [
          //       Icon(LucideIcons.store, size: 18, color: Color(0xFF059669)),
          //       SizedBox(width: 8),
          //       Expanded(
          //         child: Text(
          //           'PEER-TO-PEER SALES: Liquidate overstock, secondary items, or contract surplus directly to agricultural hubs.',
          //           style: TextStyle(
          //             fontSize: 11,
          //             color: Color(0xFF047857),
          //             fontWeight: FontWeight.w500,
          //           ),
          //         ),
          //       ),
          //     ],
          //   ),
          // ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
            child: Row(
              children: [
                const Text(
                  'MY SALE LISTINGS',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 11,
                    color: Color(0xFF64748B),
                    letterSpacing: 0.5,
                  ),
                ),
                const Spacer(),
                ElevatedButton.icon(
                  onPressed: _showAddSaleSheet,
                  icon: const Icon(
                    LucideIcons.plus,
                    size: 12,
                    color: Colors.white,
                  ),
                  label: const Text(
                    'Sell Product',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF059669),
                    minimumSize: const Size(80, 28),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(6),
                    ),
                    elevation: 0,
                  ),
                ),
              ],
            ),
          ),

          Expanded(
            child: _buyerSales.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32.0),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF1F5F9),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              LucideIcons.store,
                              size: 36,
                              color: Color(0xFF94A3B8),
                            ),
                          ),
                          const SizedBox(height: 12),
                          const Text(
                            'No products listed for sale',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: Colors.grey,
                            ),
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            'Tap "Sell Product" above to list overstock items with price categories and real-time expiration.',
                            style: TextStyle(
                              fontSize: 11,
                              color: Color(0xFF94A3B8),
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    itemCount: _buyerSales.length,
                    itemBuilder: (context, index) {
                      final sale = _buyerSales[index];
                      final priceCat = sale['priceCategory'] ?? 'Standard';
                      Color catColor;
                      Color catBg;
                      IconData catIcon;

                      if (priceCat == 'Free') {
                        catColor = const Color(0xFF7C3AED);
                        catBg = const Color(0xFFF3E8FF);
                        catIcon = LucideIcons.gift;
                      } else if (priceCat == 'Low Price') {
                        catColor = const Color(0xFFD97706);
                        catBg = const Color(0xFFFEF3C7);
                        catIcon = LucideIcons.trendingDown;
                      } else {
                        catColor = const Color(0xFF059669);
                        catBg = const Color(0xFFD1FAE5);
                        catIcon = LucideIcons.tag;
                      }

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
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: catBg,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(catIcon, size: 10, color: catColor),
                                      const SizedBox(width: 4),
                                      Text(
                                        priceCat,
                                        style: TextStyle(
                                          fontSize: 9.5,
                                          fontWeight: FontWeight.w800,
                                          color: catColor,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFF1F5F9),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        LucideIcons.clock,
                                        size: 10,
                                        color: Color(0xFF64748B),
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        '⌛ ${sale['timeLeft'] ?? 'Expired'}',
                                        style: const TextStyle(
                                          fontSize: 9.5,
                                          fontWeight: FontWeight.bold,
                                          color: Color(0xFF475569),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Text(
                              sale['title'] ?? '',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                                color: Color(0xFF0F172A),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                const Icon(
                                  LucideIcons.package,
                                  size: 12,
                                  color: Colors.grey,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  'Qty: ${sale['quantity']}',
                                  style: const TextStyle(
                                    color: Colors.grey,
                                    fontSize: 11,
                                  ),
                                ),
                                const SizedBox(width: 14),
                                const Icon(
                                  LucideIcons.mapPin,
                                  size: 12,
                                  color: Colors.grey,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  sale['location'] ?? 'Sarawak',
                                  style: const TextStyle(
                                    color: Colors.grey,
                                    fontSize: 11,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF8FAFC),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                sale['details'] ?? '',
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  height: 1.4,
                                  color: Color(0xFF475569),
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'PRODUCT CATEGORY',
                                      style: TextStyle(
                                        fontSize: 8,
                                        fontWeight: FontWeight.bold,
                                        color: Color(0xFF94A3B8),
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      sale['category'] ?? 'Produce',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                        color: Color(0xFF1E293B),
                                      ),
                                    ),
                                  ],
                                ),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    const Text(
                                      'OFFER PRICE',
                                      style: TextStyle(
                                        fontSize: 8,
                                        fontWeight: FontWeight.bold,
                                        color: Color(0xFF94A3B8),
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      sale['price'] == 0
                                          ? 'FREE'
                                          : 'RM ${sale['price'].toStringAsFixed(2)}/kg',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w800,
                                        color: sale['price'] == 0
                                            ? const Color(0xFF7C3AED)
                                            : const Color(0xFF059669),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                            const SizedBox(height: 14),
                            Row(
                              children: [
                                Expanded(
                                  child: OutlinedButton.icon(
                                    onPressed: () => _showEditSaleSheet(sale),
                                    icon: const Icon(
                                      LucideIcons.edit,
                                      size: 14,
                                      color: Color(0xFF0369A1),
                                    ),
                                    label: const Text(
                                      'Edit Product',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: Color(0xFF0369A1),
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    style: OutlinedButton.styleFrom(
                                      side: const BorderSide(
                                        color: Color(0xFFBAE6FD),
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: OutlinedButton.icon(
                                    onPressed: () {
                                      setState(() {
                                        _buyerSales.removeAt(index);
                                      });
                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(
                                        const SnackBar(
                                          content: Text(
                                            'Sale listing taken down.',
                                          ),
                                        ),
                                      );
                                    },
                                    icon: const Icon(
                                      LucideIcons.trash2,
                                      size: 14,
                                      color: Colors.red,
                                    ),
                                    label: const Text(
                                      'Take Down',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: Colors.red,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    style: OutlinedButton.styleFrom(
                                      side: BorderSide(
                                        color: Colors.red.shade100,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                    ),
                                  ),
                                ),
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

  void _showEditSaleSheet(Map<String, dynamic> sale) {
    final titleController = TextEditingController(text: sale['title']);
    final quantityController = TextEditingController(text: sale['quantity']);
    final detailsController = TextEditingController(text: sale['details']);
    final priceController = TextEditingController(
      text: sale['price'].toString(),
    );

    String selectedCategory = sale['category'] ?? 'Vegetables';
    String selectedLocation = sale['location'] ?? 'Kuching Division';
    String selectedPriceCategory = sale['priceCategory'] ?? 'Standard';
    int selectedDurationHours = sale['timeLimitHours'] ?? 4;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (bc) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            void updatePriceField(String priceCat) {
              if (priceCat == 'Free') {
                priceController.text = '0.00';
              } else if (priceCat == 'Low Price') {
                priceController.text = '3.50';
              } else {
                priceController.text = '12.00';
              }
            }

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
                          'EDIT MY PRODUCT LISTING',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF0F172A),
                          ),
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
                        labelText: 'Product Title',
                        labelStyle: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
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
                              labelStyle: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                              border: OutlineInputBorder(),
                              contentPadding: EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 8,
                              ),
                            ),
                            items:
                                [
                                      'Vegetables',
                                      'Fruits',
                                      'Spices',
                                      'Grains',
                                      'Other',
                                    ]
                                    .map(
                                      (cat) => DropdownMenuItem(
                                        value: cat,
                                        child: Text(
                                          cat,
                                          style: const TextStyle(fontSize: 12),
                                        ),
                                      ),
                                    )
                                    .toList(),
                            onChanged: (val) {
                              if (val != null)
                                setSheetState(() => selectedCategory = val);
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            value: selectedLocation,
                            decoration: const InputDecoration(
                              labelText: 'Division Hub',
                              labelStyle: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                              border: OutlineInputBorder(),
                              contentPadding: EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 8,
                              ),
                            ),
                            items:
                                [
                                      'Kuching Division',
                                      'Samarahan Division',
                                      'Serian Division',
                                      'Sibu Division',
                                      'Miri Division',
                                      'Limbang Division',
                                    ]
                                    .map(
                                      (div) => DropdownMenuItem(
                                        value: div,
                                        child: Text(
                                          div.split(' ')[0],
                                          style: const TextStyle(fontSize: 12),
                                        ),
                                      ),
                                    )
                                    .toList(),
                            onChanged: (val) {
                              if (val != null)
                                setSheetState(() => selectedLocation = val);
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
                              labelText: 'Available Quantity',
                              border: OutlineInputBorder(),
                              contentPadding: EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: DropdownButtonFormField<int>(
                            value: selectedDurationHours,
                            decoration: const InputDecoration(
                              labelText: 'Listing Time Limit',
                              border: OutlineInputBorder(),
                              contentPadding: EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 8,
                              ),
                            ),
                            items: [1, 2, 3, 4, 5, 6, 7, 8]
                                .map(
                                  (hr) => DropdownMenuItem(
                                    value: hr,
                                    child: Text(
                                      '$hr hours',
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                  ),
                                )
                                .toList(),
                            onChanged: (val) {
                              if (val != null)
                                setSheetState(
                                  () => selectedDurationHours = val,
                                );
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'SELECT PRICE CATEGORY',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF475569),
                        letterSpacing: 0.5,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: ['Standard', 'Low Price', 'Free'].map((
                        priceCat,
                      ) {
                        final isSelected = selectedPriceCategory == priceCat;
                        Color activeColor;
                        if (priceCat == 'Free')
                          activeColor = const Color(0xFF7C3AED);
                        else if (priceCat == 'Low Price')
                          activeColor = const Color(0xFFD97706);
                        else
                          activeColor = const Color(0xFF059669);

                        return Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: ChoiceChip(
                              label: Text(
                                priceCat,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.bold,
                                  color: isSelected
                                      ? Colors.white
                                      : const Color(0xFF64748B),
                                ),
                              ),
                              selected: isSelected,
                              selectedColor: activeColor,
                              onSelected: (val) {
                                if (val) {
                                  setSheetState(() {
                                    selectedPriceCategory = priceCat;
                                    updatePriceField(priceCat);
                                  });
                                }
                              },
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: priceController,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      enabled: selectedPriceCategory != 'Free',
                      decoration: InputDecoration(
                        labelText: 'Offer Price (RM/kg)',
                        border: const OutlineInputBorder(),
                        filled: selectedPriceCategory == 'Free',
                        fillColor: selectedPriceCategory == 'Free'
                            ? const Color(0xFFF1F5F9)
                            : null,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: detailsController,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'Listing / Transit Details',
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF059669),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      onPressed: () {
                        if (titleController.text.isEmpty) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Please specify a title for the product sale.',
                              ),
                            ),
                          );
                          return;
                        }

                        final priceVal = selectedPriceCategory == 'Free'
                            ? 0.0
                            : (double.tryParse(priceController.text) ?? 5.00);

                        setState(() {
                          final idx = _buyerSales.indexWhere(
                            (s) => s['id'] == sale['id'],
                          );
                          if (idx != -1) {
                            _buyerSales[idx] = {
                              'id': sale['id'],
                              'title': titleController.text,
                              'category': selectedCategory,
                              'location': selectedLocation,
                              'quantity': quantityController.text.isNotEmpty
                                  ? quantityController.text
                                  : 'Negotiable',
                              'priceCategory': selectedPriceCategory,
                              'price': priceVal,
                              'timeLimitHours': selectedDurationHours,
                              'timeLeft': '${selectedDurationHours}h 00m',
                              'details': detailsController.text.isNotEmpty
                                  ? detailsController.text
                                  : 'No additional details listed.',
                              'date': 'Updated just now',
                            };

                            _notifications.insert(0, {
                              'id':
                                  'fn-edit-sale-${DateTime.now().millisecondsSinceEpoch}',
                              'title': '📝 Product Sale Updated',
                              'message':
                                  'Successfully updated details for your sale item: ${titleController.text}.',
                              'time': 'Just now',
                              'isRead': false,
                              'type': 'info',
                            });
                          }
                        });

                        Navigator.pop(bc);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              'Updated "${titleController.text}" successfully!',
                            ),
                            backgroundColor: const Color(0xFF059669),
                          ),
                        );
                      },
                      child: const Text(
                        'UPDATE SALE LISTING',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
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
    final maxPriceController = TextEditingController(
      text: req['maxPrice'].toString(),
    );
    final detailsController = TextEditingController(text: req['details']);

    String initialTags = '';
    if (req['tags'] is List) {
      initialTags = (req['tags'] as List).join(', ');
    }
    final tagsController = TextEditingController(text: initialTags);

    String selectedCategory = req['category'] ?? 'Vegetables';
    String selectedLocation = req['location'] ?? 'Kuching Division';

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
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF0F172A),
                          ),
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
                        labelStyle: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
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
                              labelStyle: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                              border: OutlineInputBorder(),
                              contentPadding: EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 8,
                              ),
                            ),
                            items:
                                [
                                      'Vegetables',
                                      'Fruits',
                                      'Spices',
                                      'Grains',
                                      'Other',
                                    ]
                                    .map(
                                      (cat) => DropdownMenuItem(
                                        value: cat,
                                        child: Text(
                                          cat,
                                          style: const TextStyle(fontSize: 12),
                                        ),
                                      ),
                                    )
                                    .toList(),
                            onChanged: (val) {
                              if (val != null)
                                setSheetState(() => selectedCategory = val);
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            value: selectedLocation,
                            decoration: const InputDecoration(
                              labelText: 'Sarawak Division',
                              labelStyle: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                              border: OutlineInputBorder(),
                              contentPadding: EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 8,
                              ),
                            ),
                            items:
                                [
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
                                      'Limbang Division',
                                    ]
                                    .map(
                                      (div) => DropdownMenuItem(
                                        value: div,
                                        child: Text(
                                          div.split(' ')[0],
                                          style: const TextStyle(fontSize: 12),
                                        ),
                                      ),
                                    )
                                    .toList(),
                            onChanged: (val) {
                              if (val != null)
                                setSheetState(() => selectedLocation = val);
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
                              contentPadding: EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: maxPriceController,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            decoration: const InputDecoration(
                              labelText: 'Offer Target Max Price (RM/kg)',
                              border: OutlineInputBorder(),
                              contentPadding: EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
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
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: tagsController,
                      decoration: const InputDecoration(
                        labelText: 'Tags (comma separated)',
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF0F172A),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      onPressed: () {
                        if (titleController.text.isEmpty) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Please specify a title for the crop request.',
                              ),
                            ),
                          );
                          return;
                        }

                        final rawTagsAndHash = tagsController.text.trim();
                        List<String> tagsList = [];
                        if (rawTagsAndHash.isNotEmpty) {
                          tagsList = rawTagsAndHash
                              .split(',')
                              .map(
                                (tag) => tag.trim().startsWith('#')
                                    ? tag.trim()
                                    : '#${tag.trim()}',
                              )
                              .where((tag) => tag.length > 1)
                              .toList();
                        } else {
                          tagsList = [
                            '#demand',
                            '#${selectedCategory.toLowerCase()}',
                          ];
                        }

                        final priceVal =
                            double.tryParse(maxPriceController.text) ?? 5.50;

                        setState(() {
                          final idx = _buyerRequests.indexWhere(
                            (r) => r['id'] == req['id'],
                          );
                          if (idx != -1) {
                            _buyerRequests[idx] = {
                              'id': req['id'],
                              'title': titleController.text,
                              'buyerName': req['buyerName'],
                              'category': selectedCategory,
                              'location': selectedLocation,
                              'quantity': quantityController.text.isNotEmpty
                                  ? quantityController.text
                                  : 'Negotiable',
                              'maxPrice': priceVal,
                              'details': detailsController.text.isNotEmpty
                                  ? detailsController.text
                                  : 'No additional terms described.',
                              'tags': tagsList,
                              'date': 'Revised just now',
                            };

                            _notifications.insert(0, {
                              'id':
                                  'fn-edit-req-${DateTime.now().millisecondsSinceEpoch}',
                              'title': '📋 Sourcing Request Updated',
                              'message':
                                  'Successfully revised specifications for ${titleController.text}.',
                              'time': 'Just now',
                              'isRead': false,
                              'type': 'info',
                            });
                          }
                        });

                        Navigator.pop(bc);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              'Revised Sourcing request successfully!',
                            ),
                            backgroundColor: const Color(0xFF0F172A),
                          ),
                        );
                      },
                      child: const Text(
                        'UPDATE SOURCING DEMAND',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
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

  void _showAddSaleSheet() {
    final titleController = TextEditingController();
    final quantityController = TextEditingController();
    final detailsController = TextEditingController();
    final priceController = TextEditingController(text: '12.00');

    String selectedCategory = 'Vegetables';
    String selectedLocation = 'Kuching Division';
    String selectedPriceCategory = 'Standard';
    int selectedDurationHours = 4;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (bc) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            void updatePriceField(String priceCat) {
              if (priceCat == 'Free') {
                priceController.text = '0.00';
              } else if (priceCat == 'Low Price') {
                priceController.text = '3.50';
              } else {
                priceController.text = '12.00';
              }
            }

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
                          'SELL EXCESS PRODUCT LISTING',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF0F172A),
                          ),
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
                        labelText: 'Product Title',
                        labelStyle: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                        hintText:
                            'e.g. Premium Highland Sarawak Ginger overstock',
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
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
                              labelStyle: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                              border: OutlineInputBorder(),
                              contentPadding: EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 8,
                              ),
                            ),
                            items:
                                [
                                      'Vegetables',
                                      'Fruits',
                                      'Spices',
                                      'Grains',
                                      'Other',
                                    ]
                                    .map(
                                      (cat) => DropdownMenuItem(
                                        value: cat,
                                        child: Text(
                                          cat,
                                          style: const TextStyle(fontSize: 12),
                                        ),
                                      ),
                                    )
                                    .toList(),
                            onChanged: (val) {
                              if (val != null)
                                setSheetState(() => selectedCategory = val);
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            value: selectedLocation,
                            decoration: const InputDecoration(
                              labelText: 'Division Hub',
                              labelStyle: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                              border: OutlineInputBorder(),
                              contentPadding: EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 8,
                              ),
                            ),
                            items:
                                [
                                      'Kuching Division',
                                      'Samarahan Division',
                                      'Serian Division',
                                      'Sibu Division',
                                      'Miri Division',
                                      'Limbang Division',
                                    ]
                                    .map(
                                      (div) => DropdownMenuItem(
                                        value: div,
                                        child: Text(
                                          div.split(' ')[0],
                                          style: const TextStyle(fontSize: 12),
                                        ),
                                      ),
                                    )
                                    .toList(),
                            onChanged: (val) {
                              if (val != null)
                                setSheetState(() => selectedLocation = val);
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
                              labelText: 'Available Quantity',
                              hintText: 'e.g. 100kg',
                              border: OutlineInputBorder(),
                              contentPadding: EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: DropdownButtonFormField<int>(
                            value: selectedDurationHours,
                            decoration: const InputDecoration(
                              labelText: 'Listing Time Limit',
                              border: OutlineInputBorder(),
                              contentPadding: EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 8,
                              ),
                            ),
                            items: [1, 2, 3, 4, 5, 6, 7, 8]
                                .map(
                                  (hr) => DropdownMenuItem(
                                    value: hr,
                                    child: Text(
                                      '$hr hours',
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                  ),
                                )
                                .toList(),
                            onChanged: (val) {
                              if (val != null)
                                setSheetState(
                                  () => selectedDurationHours = val,
                                );
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'SELECT PRICE CATEGORY',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF475569),
                        letterSpacing: 0.5,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: ['Standard', 'Low Price', 'Free'].map((
                        priceCat,
                      ) {
                        final isSelected = selectedPriceCategory == priceCat;
                        Color activeColor;
                        if (priceCat == 'Free')
                          activeColor = const Color(0xFF7C3AED);
                        else if (priceCat == 'Low Price')
                          activeColor = const Color(0xFFD97706);
                        else
                          activeColor = const Color(0xFF059669);

                        return Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: ChoiceChip(
                              label: Text(
                                priceCat,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.bold,
                                  color: isSelected
                                      ? Colors.white
                                      : const Color(0xFF64748B),
                                ),
                              ),
                              selected: isSelected,
                              selectedColor: activeColor,
                              onSelected: (val) {
                                if (val) {
                                  setSheetState(() {
                                    selectedPriceCategory = priceCat;
                                    updatePriceField(priceCat);
                                  });
                                }
                              },
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: priceController,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      enabled: selectedPriceCategory != 'Free',
                      decoration: InputDecoration(
                        labelText: 'Offer Price (RM/kg)',
                        hintText: 'e.g. 10.00',
                        border: const OutlineInputBorder(),
                        filled: selectedPriceCategory == 'Free',
                        fillColor: selectedPriceCategory == 'Free'
                            ? const Color(0xFFF1F5F9)
                            : null,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: detailsController,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'Listing / Transit Details',
                        hintText:
                            'e.g. surplus from recent Kuching depot contract. Must self-collect.',
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF059669),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      onPressed: () {
                        if (titleController.text.isEmpty) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Please specify a title for the product sale.',
                              ),
                            ),
                          );
                          return;
                        }

                        final priceVal = selectedPriceCategory == 'Free'
                            ? 0.0
                            : (double.tryParse(priceController.text) ?? 5.00);

                        setState(() {
                          _buyerSales.insert(0, {
                            'id':
                                'sale-${DateTime.now().millisecondsSinceEpoch}',
                            'title': titleController.text,
                            'category': selectedCategory,
                            'location': selectedLocation,
                            'quantity': quantityController.text.isNotEmpty
                                ? quantityController.text
                                : 'Negotiable',
                            'priceCategory': selectedPriceCategory,
                            'price': priceVal,
                            'timeLimitHours': selectedDurationHours,
                            'timeLeft': '${selectedDurationHours}h 00m',
                            'details': detailsController.text.isNotEmpty
                                ? detailsController.text
                                : 'No additional details listed.',
                            'date': 'Just now',
                          });

                          _notifications.insert(0, {
                            'id':
                                'fn-sale-${DateTime.now().millisecondsSinceEpoch}',
                            'title': '🛍️ Product Listing Live',
                            'message':
                                'Successfully listed your surplus ${titleController.text} under peer sale network for ${selectedDurationHours} hours.',
                            'time': 'Just now',
                            'isRead': false,
                            'type': 'success',
                          });
                        });

                        Navigator.pop(bc);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              'Listed "${titleController.text}" successfully for sale!',
                            ),
                            backgroundColor: const Color(0xFF059669),
                          ),
                        );
                      },
                      child: const Text(
                        'PUBLISH SALE LISTING',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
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
  State<FeedbackDirectoryScreen> createState() =>
      _FeedbackDirectoryScreenState();
}

class _FeedbackDirectoryScreenState extends State<FeedbackDirectoryScreen> {
  String _timeFilter = 'all'; // 'all', 'today', 'week', 'month', 'selected'
  DateTime? _selectedDate;

  final List<Map<String, dynamic>> _mockReviews = [
    {
      'id': 'rev-1',
      'fromUser': 'Kuching Food Depot',
      'toUser': 'Abang Ethan',
      'role': 'sourcing_partner',
      'rating': 5,
      'comment':
          'Exceptional highland Bario red rice cargo! Pristine packaging and swift delivery.',
      'date': '2026-06-22',
    },
    {
      'id': 'rev-2',
      'fromUser': 'Miri Organic Wholesalers',
      'toUser': 'Abang Ethan',
      'role': 'sourcing_partner',
      'rating': 4,
      'comment':
          'Good fresh tubers supplied. Slightly delayed transit logistics, but high caliber crop as expected.',
      'date': '2026-06-18',
    },
    {
      'id': 'rev-3',
      'fromUser': 'Borneo Agro Exporters',
      'toUser': 'Douglas Panyau',
      'role': 'sourcing_partner',
      'rating': 5,
      'comment':
          'Superb midin ferns, extremely crisp. Highly dependable grower from Limbang.',
      'date': '2026-06-14',
    },
    {
      'id': 'rev-4',
      'fromUser': 'Abang Ethan',
      'toUser': 'Kuching Food Terminal',
      'role': 'farmer',
      'rating': 5,
      'comment':
          'Excellent prompt escrow release. Clear delivery terminal coordinates.',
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
      'fromUser': 'Abang Ethan',
      'toUser': 'Evelyn Wong',
      'role': 'farmer',
      'rating': 5,
      'comment':
          'Very systematic trading partner. Escrow contract authorized instant verification.',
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
      'toUser': 'Abang Ethan',
      'role': 'sourcing_partner',
      'rating': 5,
      'comment':
          'Premium white pepper of outstanding flavor density. Best organic source as certified by Sarawak Direct.',
      'date': '2026-05-20',
    },
  ];

  @override
  Widget build(BuildContext context) {
    final userReviews = _mockReviews.where((rev) {
      if (widget.targetUserName != null) {
        return rev['toUser'] == widget.targetUserName ||
            rev['fromUser'] == widget.targetUserName;
      }
      if (widget.isFarmer) {
        return rev['toUser'] == 'Abang Ethan' ||
            rev['role'] == 'sourcing_partner';
      } else {
        return rev['toUser'] == 'Evelyn Wong' ||
            rev['toUser'] == 'Kuching Food Terminal' ||
            rev['role'] == 'farmer';
      }
    }).toList();

    final now = DateTime(2026, 6, 22);
    final filteredReviews = userReviews.where((rev) {
      final revDate = DateTime.parse(rev['date']);

      if (_timeFilter == 'today') {
        return revDate.year == now.year &&
            revDate.month == now.month &&
            revDate.day == now.day;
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
              : (widget.isFarmer
                    ? 'Farm Reviews & Feedback'
                    : 'Buyer Reviews Directory'),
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
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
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
                widget.isFarmer
                    ? 'MY REPUTATION INDEX'
                    : 'SOURCING TRUST INDEX',
                style: const TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  color: Colors.grey,
                  letterSpacing: 0.8,
                ),
              ),
              const SizedBox(height: 4),
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    count > 0 ? avg.toStringAsFixed(1) : '5.0',
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF0F172A),
                    ),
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
              ),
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
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                    color: Color(0xFF047857),
                  ),
                ),
                const Text(
                  '100% Legit Logs',
                  style: TextStyle(fontSize: 9, color: Color(0xFF059669)),
                ),
              ],
            ),
          ),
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
          border: Border.all(
            color: isSelected
                ? const Color(0xFF059669)
                : const Color(0xFFCBD5E1),
          ),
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
      label =
          '${_selectedDate!.year}-${_selectedDate!.month.toString().padLeft(2, '0')}-${_selectedDate!.day.toString().padLeft(2, '0')}';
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
          border: Border.all(
            color: isSelected
                ? const Color(0xFF0284C7)
                : const Color(0xFFCBD5E1),
          ),
        ),
        child: Row(
          children: [
            Icon(
              LucideIcons.calendar,
              size: 12,
              color: isSelected ? Colors.white : const Color(0xFF475569),
            ),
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
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: Colors.grey,
              fontSize: 13,
            ),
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
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 11,
                        color: Color(0xFF475569),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        rev['fromUser'] ?? 'Trade Partner',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                          color: Color(0xFF0F172A),
                        ),
                      ),
                      Text(
                        'Role: ${rev['role'] == 'sourcing_partner' ? 'Buyer Terminal' : 'Local Grower'}',
                        style: const TextStyle(fontSize: 9, color: Colors.grey),
                      ),
                    ],
                  ),
                ],
              ),
              Row(
                children: List.generate(5, (index) {
                  return Icon(
                    index < (rev['rating'] as int)
                        ? Icons.star
                        : Icons.star_border,
                    color: Colors.amber,
                    size: 12,
                  );
                }),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            '"${rev['comment']}"',
            style: const TextStyle(
              fontSize: 11.5,
              fontStyle: FontStyle.italic,
              color: Color(0xFF334155),
              height: 1.45,
            ),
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
                  style: TextStyle(
                    fontSize: 8,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF1D4ED8),
                    letterSpacing: 0.3,
                  ),
                ),
              ),
              Text(
                rev['date'],
                style: const TextStyle(
                  fontSize: 9.5,
                  color: Colors.grey,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
