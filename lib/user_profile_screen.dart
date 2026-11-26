import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'feedback_directory_screen.dart';
import 'services/api_service.dart';
import 'l10n/app_lang.dart';

const _green = Color(0xFF059669);

/// Caches public profiles per email for the app session so avatars don't
/// re-download on every rebuild or poll.
class ProfileCache {
  static final Map<String, Future<Map<String, dynamic>>> _cache = {};

  static Future<Map<String, dynamic>> get(String email) {
    final key = email.toLowerCase().trim();
    return _cache.putIfAbsent(key, () async {
      try {
        return await ApiService.getUserProfile(key);
      } catch (_) {
        _cache.remove(key); // retry next time instead of caching the failure
        return <String, dynamic>{};
      }
    });
  }

  /// Forget a profile, e.g. after the user changes their photo.
  static void invalidate(String email) => _cache.remove(email.toLowerCase().trim());
}

/// Turns a stored `data:image/...;base64,...` photo into an image, or null.
ImageProvider? profilePhotoProvider(String? value) {
  if (value == null || value.isEmpty) return null;
  if (!value.startsWith('data:')) return NetworkImage(value);
  final comma = value.indexOf(',');
  try {
    return MemoryImage(base64Decode(comma == -1 ? value : value.substring(comma + 1)));
  } catch (_) {
    return null;
  }
}

String initialsOf(String name) {
  final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
  if (parts.isEmpty) return '?';
  if (parts.length == 1) return parts.first.substring(0, parts.first.length >= 2 ? 2 : 1).toUpperCase();
  return (parts[0][0] + parts[1][0]).toUpperCase();
}

Color avatarColorFor(String key) {
  const palette = [
    Color(0xFF059669), Color(0xFF0284C7), Color(0xFF7C3AED),
    Color(0xFFD97706), Color(0xFFDB2777), Color(0xFF0F766E),
  ];
  return palette[key.hashCode.abs() % palette.length];
}

/// Circular profile picture for a user, falling back to coloured initials.
class UserAvatar extends StatelessWidget {
  final String email;
  final String name;
  final double radius;
  final VoidCallback? onTap;

  const UserAvatar({
    super.key,
    required this.email,
    required this.name,
    this.radius = 24,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final avatar = FutureBuilder<Map<String, dynamic>>(
      future: email.isEmpty ? null : ProfileCache.get(email),
      builder: (context, snap) {
        final photo = profilePhotoProvider(snap.data?['profilePhoto']?.toString());
        return CircleAvatar(
          radius: radius,
          backgroundColor: photo == null ? avatarColorFor(email.isNotEmpty ? email : name) : const Color(0xFFE2E8F0),
          backgroundImage: photo,
          child: photo == null
              ? Text(
                  tr(initialsOf(name)),
                  style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white, fontSize: radius * 0.6),
                )
              : null,
        );
      },
    );
    if (onTap == null) return avatar;
    return GestureDetector(onTap: onTap, child: avatar);
  }
}

/// Opens [UserProfileScreen] for [email].
void openUserProfile(BuildContext context, {required String email, required String name}) {
  if (email.isEmpty) return;
  Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => UserProfileScreen(email: email, name: name)),
  );
}

/// Read-only public profile of another user.
class UserProfileScreen extends StatefulWidget {
  final String email;
  final String name;

  const UserProfileScreen({super.key, required this.email, required this.name});

  @override
  State<UserProfileScreen> createState() => _UserProfileScreenState();
}

class _UserProfileScreenState extends State<UserProfileScreen> {
  Map<String, dynamic>? _profile;
  List<Map<String, dynamic>> _listings = [];
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        ApiService.getUserProfile(widget.email),
        ApiService.getMyListings(widget.email),
      ]);
      if (!mounted) return;
      setState(() {
        _profile = results[0] as Map<String, dynamic>;
        _listings = results[1] as List<Map<String, dynamic>>;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
    }
  }

  void _viewPhotoFullScreen(ImageProvider photo) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white),
          body: Center(child: InteractiveViewer(child: Image(image: photo))),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF0F172A),
        elevation: 0.5,
        title: Text(tr('Profile'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator(color: _green));
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(tr(_error!), textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFF475569))),
              const SizedBox(height: 12),
              OutlinedButton(onPressed: _load, child: Text(tr('Retry'))),
            ],
          ),
        ),
      );
    }

    final p = _profile ?? {};
    final name = (p['name'] ?? widget.name).toString();
    final photo = profilePhotoProvider(p['profilePhoto']?.toString());
    final isFarmer = p['role'] != 'partner';
    final isBusiness = p['accountType'] == 'business';
    final verified = p['verified'] == true;
    final entity = (p['entityName'] ?? '').toString();
    final division = (p['division'] ?? '').toString();
    final since = DateTime.tryParse((p['memberSince'] ?? '').toString());
    final rating = (p['rating'] as num?)?.toDouble();
    final ratingCount = (p['ratingCount'] as num?)?.toInt() ?? 0;

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Center(
          child: GestureDetector(
            onTap: photo == null ? null : () => _viewPhotoFullScreen(photo),
            child: CircleAvatar(
              radius: 56,
              backgroundColor: photo == null ? avatarColorFor(widget.email) : const Color(0xFFE2E8F0),
              backgroundImage: photo,
              child: photo == null
                  ? Text(tr(initialsOf(name)), style: const TextStyle(fontSize: 34, fontWeight: FontWeight.bold, color: Colors.white))
                  : null,
            ),
          ),
        ),
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Flexible(
              child: Text(
                tr(name),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 21, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
              ),
            ),
            if (verified) ...[
              const SizedBox(width: 6),
              const Icon(LucideIcons.badgeCheck, size: 20, color: Color(0xFF0284C7)),
            ],
          ],
        ),
        const SizedBox(height: 4),
        Text(tr(widget.email), textAlign: TextAlign.center, style: const TextStyle(color: Colors.grey, fontSize: 12.5)),
        const SizedBox(height: 12),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 6,
          children: [
            _pill(isFarmer ? LucideIcons.sprout : LucideIcons.shoppingBag, isFarmer ? 'Farmer' : 'Buyer'),
            _pill(isBusiness ? LucideIcons.building2 : LucideIcons.user, isBusiness ? 'Business' : 'Personal'),
          ],
        ),
        const SizedBox(height: 24),
        const Divider(color: Color(0xFFE2E8F0)),
        if (entity.isNotEmpty) _infoRow(LucideIcons.building, 'Company', entity),
        if (division.isNotEmpty) _infoRow(LucideIcons.mapPin, 'Division', '$division Division'),
        _infoRow(LucideIcons.shieldCheck, 'Identity', verified ? 'Verified' : 'Not verified yet'),
        if (since != null)
          _infoRow(LucideIcons.calendar, 'Member since', '${since.day}/${since.month}/${since.year}'),
        const Divider(color: Color(0xFFE2E8F0)),
        // Rating from completed orders; tap to read the reviews.
        InkWell(
          onTap: () => openFeedbackDirectory(
            context,
            // Another user's profile: shows the reviews they received.
            viewerEmail: '',
            userEmail: widget.email,
            userName: name,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(
              children: [
                const Icon(Icons.star, size: 18, color: Colors.amber),
                const SizedBox(width: 12),
                Text(tr('Rating'), style: TextStyle(color: Color(0xFF64748B), fontSize: 13)),
                const Spacer(),
                Text(
                  tr(rating == null
                      ? 'No reviews yet'
                      : trf('{0} ★ ({1} review{2})', [rating.toStringAsFixed(1), ratingCount, ratingCount == 1 ? '' : 's'])),
                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: Color(0xFF0F172A)),
                ),
                const SizedBox(width: 4),
                const Icon(LucideIcons.chevronRight, size: 16, color: Color(0xFF94A3B8)),
              ],
            ),
          ),
        ),
        const Divider(color: Color(0xFFE2E8F0)),
        const SizedBox(height: 12),
        Text(
          trf('Listings ({0})', [_listings.length]),
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Color(0xFF0F172A)),
        ),
        const SizedBox(height: 8),
        if (_listings.isEmpty)
          Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Text(tr('No listings posted.'), style: TextStyle(color: Colors.grey, fontSize: 12)),
          )
        else
          ..._listings.map(_listingTile),
      ],
    );
  }

  Widget _pill(IconData icon, String label) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: const Color(0xFFECFDF5),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xFFA7F3D0)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13, color: _green),
            const SizedBox(width: 5),
            Text(tr(label), style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: Color(0xFF047857))),
          ],
        ),
      );

  Widget _infoRow(IconData icon, String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            Icon(icon, size: 18, color: const Color(0xFF64748B)),
            const SizedBox(width: 12),
            Text(tr(label), style: const TextStyle(color: Color(0xFF64748B), fontSize: 13)),
            const Spacer(),
            Flexible(
              child: Text(
                tr(value),
                textAlign: TextAlign.right,
                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: Color(0xFF0F172A)),
              ),
            ),
          ],
        ),
      );

  Widget _listingTile(Map<String, dynamic> l) {
    final img = profilePhotoProvider(l['imageUrl']?.toString());
    final free = l['isFree'] == true || (l['price'] as num?) == 0;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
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
              image: img == null ? null : DecorationImage(image: img, fit: BoxFit.cover),
            ),
            child: img == null ? const Icon(LucideIcons.leaf, color: _green, size: 20) : null,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tr((l['name'] ?? '').toString()),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                ),
                const SizedBox(height: 2),
                Text(
                  trf('{0} • {1}kg', [free ? 'FREE' : 'RM ${l['price']}/kg', l['stock'] ?? 0]),
                  style: const TextStyle(color: Colors.grey, fontSize: 11.5),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
