import 'package:flutter/material.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'chat_screen.dart';
import 'login_screen.dart';
import 'notification_screen.dart';

class FarmerScreen extends StatefulWidget {
  const FarmerScreen({super.key});

  @override
  State<FarmerScreen> createState() => _FarmerScreenState();
}

class _FarmerScreenState extends State<FarmerScreen> {
  int _bottomNavIndex = 0; // 0: Crops, 1: Orders, 2: Messages
  bool _showNotifications = false;

  // Section tabs for Farmers
  int _farmerSubsectionIndex = 0; // 0: My Harvest Listings, 1: Sourcing Requests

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
      'details': 'Sourcing organic highland ginger from local farms. Prefer Samarahan or Kuching area setup.',
      'tags': ['#organic', '#ginger', '#highvolume'],
      'rating': 4.9,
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
      'rating': 4.8,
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
      'rating': 4.7,
      'date': '3 days ago'
    }
  ];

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
      'imageUrl': 'https://images.unsplash.com/photo-1586201375761-83865001e31c?auto=format&fit=crop&w=400&q=80',
    },
    {
      'id': 'l-2',
      'name': 'Premium Pepper',
      'farmer': 'Douglas Panyau',
      'location': 'Serian Division',
      'category': 'Spices',
      'price': 34.0,
      'stock': 120,
      'rating': 4.8,
      'tags': ['#premium', '#blackpepper', '#handpicked'],
      'imageUrl': 'https://images.unsplash.com/photo-1615485290382-441e4d049cb5?auto=format&fit=crop&w=400&q=80',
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
      'imageUrl': 'https://images.unsplash.com/photo-1596003903067-bf5762a5c08e?auto=format&fit=crop&w=400&q=80',
    }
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
      'date': 'Today'
    },
    {
      'id': 'SWK-2945',
      'cropName': 'Premium Pepper',
      'quantity': 20,
      'price': 680.00,
      'farmer': 'Douglas Panyau',
      'phoneNumber': '012-9876543',
      'status': 'Delivered',
      'address': 'No. 23, Unknown example residences, Kuching',
      'date': '3 days ago'
    }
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
        },
        items: const [
          BottomNavigationBarItem(
            icon: Icon(LucideIcons.sprout),
            label: 'My Crops',
          ),
          BottomNavigationBarItem(
            icon: Icon(LucideIcons.shoppingBag),
            label: 'My contracts',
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
                      ? const ChatScreen(initialSelectedUser: '')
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
                      'My Harvest Listings',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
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
                          'Sourcing Requests',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                            color: _farmerSubsectionIndex == 1 ? const Color(0xFF059669) : const Color(0xFF64748B),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFEF3C7),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            '${_buyerRequests.length}',
                            style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFFB45309)),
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
              : _buildBuyerRequestsSection(isFarmerView: true),
        ),
      ],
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
        ..._cropListings.where((c) => c['farmer'].contains('My Farm') || c['farmer'].contains('Abang Ethan')).map((myCrop) {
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
                    Container(
                      width: 50,
                      height: 50,
                      margin: const EdgeInsets.only(right: 12),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(8),
                        color: const Color(0xFFECFDF5),
                        image: myCrop['imageUrl'] != null
                            ? DecorationImage(
                                image: NetworkImage(myCrop['imageUrl']),
                                fit: BoxFit.cover,
                              )
                            : null,
                      ),
                      child: myCrop['imageUrl'] == null ? const Icon(LucideIcons.leaf, color: Color(0xFF059669)) : null,
                    ),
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
                              Text('RM ${myCrop['price']}/kg', style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF059669))),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text('Stock remaining: ${myCrop['stock']} kg (Drying / Storage silos)', style: const TextStyle(color: Colors.grey, fontSize: 11)),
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
                        onPressed: () {
                          setState(() {
                            _cropListings.removeWhere((c) => c['id'] == myCrop['id']);
                          });
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('"${myCrop['name']}" listing deleted.'),
                              backgroundColor: Colors.red,
                            ),
                          );
                        },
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
              child: _buildStatItem('Completed Orders', '1', const Color(0xFFFEF3C7), const Color(0xFFD97706)),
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
          //           'FARMERS LEDGER: Check active requirements posted directly by Sarawak high-volume distributors.',
          //           style: TextStyle(fontSize: 11, color: Color(0xFF1E40AF), fontWeight: FontWeight.w500),
          //         ),
          //       ),
          //     ],
          //   ),
          // ),

          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
            child: Row(
              children: const [
                Text(
                  'PUBLISHED DEALS & DEMANDS',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Color(0xFF64748B), letterSpacing: 0.5),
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
                          Icon(LucideIcons.sliders, size: 36, color: Colors.grey[400]),
                          const SizedBox(height: 12),
                          const Text('No sourcing requests found', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.grey)),
                        ],
                      ),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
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
                                Text(
                                  req['date'] ?? '',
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
                                const Icon(LucideIcons.user, size: 12, color: Colors.grey),
                                const SizedBox(width: 4),
                                Text(req['buyerName'] ?? 'Distributor', style: const TextStyle(color: Colors.grey, fontSize: 11)),
                                const SizedBox(width: 6),
                                InkWell(
                                  onTap: () {
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (context) => FeedbackDirectoryScreen(
                                          isFarmer: true,
                                          currentUserName: 'Abang Ethan',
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
                                          '${req['rating'] ?? 4.8} ↗',
                                          style: const TextStyle(color: Color(0xFF92400E), fontSize: 9, fontWeight: FontWeight.bold),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 14),
                                const Icon(LucideIcons.mapPin, size: 12, color: Colors.grey),
                                const SizedBox(width: 4),
                                Text(req['location'] ?? 'Sarawak', style: const TextStyle(color: Colors.grey, fontSize: 11)),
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
                                    Text('RM ${req['maxPrice']}/kg', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFF059669))),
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
                            SizedBox(
                              height: 38,
                              child: ElevatedButton.icon(
                                onPressed: () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (context) => ChatScreen(
                                        initialSelectedUser: req['buyerName'] ?? 'Kuching Food Terminal',
                                        initialMessage: "Hi ${req['buyerName'] ?? 'Partner'}, I saw your active Sarawak Sourcing Request for '${req['title']}'. We have high-quality, fully sun-dried stocks available for logistics transit. Let's arrange dispatch!",
                                      ),
                                    ),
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

  void _showEditHarvestListingSheet(Map<String, dynamic> crop) {
    final nameController = TextEditingController(text: crop['name']);
    final priceController = TextEditingController(text: crop['price'].toString());
    final stockController = TextEditingController(text: crop['stock'].toString());
    
    String initialTags = '';
    if (crop['tags'] is List) {
      initialTags = (crop['tags'] as List).join(' ');
    }
    final tagsController = TextEditingController(text: initialTags);
    
    String selectedImageUrl = crop['imageUrl'] ?? '';
    bool isCustomImageUploaded = selectedImageUrl.isNotEmpty;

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
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: priceController,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Price (RM/kg)',
                              border: OutlineInputBorder(),
                              isDense: true,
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
                    const SizedBox(height: 12),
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
                      onTap: () {
                        setStateState(() {
                          isCustomImageUploaded = true;
                          selectedImageUrl = 'https://images.unsplash.com/photo-1596547609652-9cf5d8d76921?auto=format&fit=crop&w=400&q=80';
                        });
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('📷 Image uploaded successfully from phone gallery! (Simulated)'),
                            backgroundColor: Color(0xFF059669),
                          ),
                        );
                      },
                      child: Container(
                        height: isCustomImageUploaded ? 140 : null,
                        padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFCBD5E1), style: BorderStyle.solid),
                          image: isCustomImageUploaded && selectedImageUrl.isNotEmpty
                              ? DecorationImage(image: NetworkImage(selectedImageUrl), fit: BoxFit.cover)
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
                                  child: const Text(
                                    '✓ custom_crop_photo.jpg selected!',
                                    style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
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
                                    'Tap to mock files-picker dialog',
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
                      onPressed: () {
                        if (nameController.text.trim().isEmpty) return;
                        final double price = double.tryParse(priceController.text) ?? crop['price'];
                        final int stock = int.tryParse(stockController.text) ?? crop['stock'];
                        final List<String> tags = tagsController.text
                            .split(' ')
                            .where((t) => t.trim().isNotEmpty)
                            .toList();

                        setState(() {
                          final idx = _cropListings.indexWhere((c) => c['id'] == crop['id']);
                          if (idx != -1) {
                            _cropListings[idx] = {
                              'id': crop['id'],
                              'name': nameController.text,
                              'farmer': crop['farmer'],
                              'location': crop['location'] ?? 'Kuching Division',
                              'price': price,
                              'stock': stock,
                              'rating': crop['rating'] ?? 5.0,
                              'tags': tags,
                              'imageUrl': selectedImageUrl.isNotEmpty ? selectedImageUrl : crop['imageUrl'],
                            };

                            _notifications.insert(0, {
                              'id': 'fn-edit-${DateTime.now().millisecondsSinceEpoch}',
                              'title': '🌾 Listing Updated',
                              'message': 'Successfully revised product ${nameController.text} details on the market.',
                              'time': 'Just now',
                              'isRead': false,
                              'type': 'success'
                            });
                          }
                        });
                        Navigator.pop(bc);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('"${nameController.text}" updated successfully!'),
                            backgroundColor: const Color(0xFF059669),
                          ),
                        );
                      },
                      child: const Text('Save Changes', style: TextStyle(fontWeight: FontWeight.bold)),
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
    String selectedImageUrl = '';
    bool isCustomImageUploaded = false;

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
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: priceController,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Price (RM/kg)',
                              hintText: 'e.g. 18.50',
                              border: OutlineInputBorder(),
                              isDense: true,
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
                    const SizedBox(height: 12),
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
                      onTap: () {
                        setStateState(() {
                          isCustomImageUploaded = true;
                          selectedImageUrl = 'https://images.unsplash.com/photo-1596547609652-9cf5d8d76921?auto=format&fit=crop&w=400&q=80';
                        });
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('📷 Image uploaded successfully from phone gallery! (Simulated)'),
                            backgroundColor: Color(0xFF059669),
                          ),
                        );
                      },
                      child: Container(
                        height: isCustomImageUploaded ? 140 : null,
                        padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFCBD5E1), style: BorderStyle.solid),
                          image: isCustomImageUploaded && selectedImageUrl.isNotEmpty
                              ? DecorationImage(image: NetworkImage(selectedImageUrl), fit: BoxFit.cover)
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
                                  child: const Text(
                                    '✓ custom_crop_photo.jpg selected!',
                                    style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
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
                                    'Tap to mock files-picker dialog',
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
                      onPressed: () {
                        if (nameController.text.trim().isEmpty) return;
                        final double price = double.tryParse(priceController.text) ?? 10.0;
                        final int stock = int.tryParse(stockController.text) ?? 200;
                        final List<String> tags = tagsController.text
                            .split(' ')
                            .where((t) => t.trim().isNotEmpty)
                            .toList();

                        setState(() {
                          _cropListings.insert(0, {
                            'id': 'l-${_cropListings.length + 1}',
                            'name': nameController.text,
                            'farmer': 'My Farm (You)',
                            'location': 'Kuching Division',
                            'price': price,
                            'stock': stock,
                            'rating': 5.0,
                            'tags': tags,
                            'imageUrl': selectedImageUrl.isNotEmpty
                                ? selectedImageUrl
                                : 'https://images.unsplash.com/photo-1596547609652-9cf5d8d76921?auto=format&fit=crop&w=400&q=80',
                          });
                          _notifications.insert(0, {
                            'id': 'fn-add-${DateTime.now().millisecondsSinceEpoch}',
                            'title': '🌾 Listing Registered',
                            'message': 'Successfully listed ${nameController.text} with ${stock}kg available at RM ${price.toStringAsFixed(2)}/kg.',
                            'time': 'Just now',
                            'isRead': false,
                            'type': 'success'
                          });
                        });
                        Navigator.pop(bc);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('${nameController.text} posted successfully!'),
                            backgroundColor: const Color(0xFF059669),
                          ),
                        );
                      },
                      child: const Text('Publish Harvest to Marketplace', style: TextStyle(fontWeight: FontWeight.bold)),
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
    return ListView(
      padding: const EdgeInsets.all(16.0),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'MY PURCHASED CROP ORDERS',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.grey, letterSpacing: 1.1),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: const Color(0xFFECFDF5),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '${_myOrders.length} Contracts',
                style: const TextStyle(fontSize: 10, color: Color(0xFF059669), fontWeight: FontWeight.bold),
              ),
            )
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
                            'Sourced by: Sourcing Partner • ${ord['quantity']}kg',
                            style: const TextStyle(color: Colors.grey, fontSize: 11),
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
                        'Delivery to: ${ord['address']}',
                        style: const TextStyle(color: Colors.grey, fontSize: 11),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),

                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      LucideIcons.phone,
                      size: 14,
                      color: Colors.grey,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Phone: ${ord['phoneNumber']}',
                        style: const TextStyle(
                          color: Colors.grey,
                          fontSize: 11,
                        ),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () => _showInvoiceDialog(context, ord),
                    icon: const Icon(LucideIcons.fileText, size: 13, color: Color(0xFF0F172A)),
                    label: const Text(
                      'View Trade Invoice',
                      style: TextStyle(fontSize: 11, color: Color(0xFF0F172A), fontWeight: FontWeight.bold),
                    ),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: Color(0xFFCBD5E1)),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      padding: const EdgeInsets.symmetric(vertical: 8),
                    ),
                  ),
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
                                  Text('Logistics cargo proof attached.', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.black)),
                                  Text('Waiting for Sourcing Partner authorization.', style: TextStyle(fontSize: 9, color: Colors.grey)),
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
                                  const SnackBar(content: Text('Delivery proof uploaded! Contract status set to In Transit.')),
                                );
                              },
                            ),
                          ],
                        )
                      ]
                    ],
                  ),
                ),

                // --- Farmer Rating to Buyer Section ---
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
                                    const SnackBar(content: Text('Please write some feedback before submitting.')),
                                  );
                                  return;
                                }
                                setState(() {
                                  ord['buyerRating'] = ord['tempRating'] ?? 5;
                                  ord['buyerFeedback'] = text;
                                });
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(content: Text('Rating & feedback sent successfully!')),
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
        final String farmerName = ord['farmer'] ?? 'Abang Ethan';
        final String buyerName = 'Kuching Food Terminal';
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
                            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: Color(0xFF059669)),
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
                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: Color(0xFF1E293B), letterSpacing: 0.8),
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
                        const Text('Registered Highlands Farmer Hub', style: TextStyle(fontSize: 9, color: Colors.grey)),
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
                          Text('RM ${itemPrice.toStringAsFixed(2)}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: Color(0xFF059669))),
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
                          SnackBar(
                            backgroundColor: const Color(0xFF059669),
                            behavior: SnackBarBehavior.floating,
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

  Widget _buildProfileScreen() {
    const userEmail = 'farmer@swkharvest.com';
    const userName = 'Abang Ethan';
    const userLoc = 'Bario / Limbang Division';
    const verificationCode = 'MY-IC: 750412-13-5891';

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
                    image: NetworkImage('https://images.unsplash.com/photo-1507003211169-0a1dd7228f2d?auto=format&fit=crop&w=150&q=80'),
                    fit: BoxFit.cover,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                userName,
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 20, color: Color(0xFF0F172A)),
              ),
              const SizedBox(height: 4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFFECFDF5),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Text(
                  'Farmer Partner',
                  style: TextStyle(color: Color(0xFF059669), fontWeight: FontWeight.bold, fontSize: 11),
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
        _buildProfileItem(LucideIcons.mapPin, 'Divisional Office', userLoc),
        _buildProfileItem(LucideIcons.shieldCheck, 'Official Credentials', verificationCode),
        _buildProfileItem(LucideIcons.calendar, 'Member Since', 'January 2025'),
        const SizedBox(height: 12),
        InkWell(
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => const FeedbackDirectoryScreen(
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
      'toUser': 'Abang Ethan',
      'role': 'sourcing_partner',
      'rating': 5,
      'comment': 'Exceptional highland Bario red rice cargo! Pristine packaging and swift delivery.',
      'date': '2026-06-22',
    },
    {
      'id': 'rev-2',
      'fromUser': 'Miri Organic Wholesalers',
      'toUser': 'Abang Ethan',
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
      'fromUser': 'Abang Ethan',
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
      'fromUser': 'Abang Ethan',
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
      'toUser': 'Abang Ethan',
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
        return rev['toUser'] == 'Abang Ethan' || rev['role'] == 'sourcing_partner';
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
              : (widget.isFarmer ? 'Farm Reviews & Feedback' : 'Buyer Reviews Directory'),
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
                    style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: Color(0xFF0F172A)),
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
