import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';
import 'widgets/center_notice.dart';
import 'l10n/app_lang.dart';

const _green = Color(0xFF059669);

// Kuching — where the map opens when the device location isn't available.
const _defaultCenter = LatLng(1.5533, 110.3592);

const _osmTiles = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';
const _userAgentPackage = 'com.example.swk_harvest';

/// A spot chosen on the map.
class PickedLocation {
  final double lat;
  final double lng;
  final String label;

  const PickedLocation({required this.lat, required this.lng, this.label = ''});
}

/// Opens the location in Google Maps (app if installed, otherwise the website).
Future<void> openInGoogleMaps(double lat, double lng) async {
  final uri = Uri.parse('https://www.google.com/maps/search/?api=1&query=$lat,$lng');
  await launchUrl(uri, mode: LaunchMode.externalApplication);
}

// OpenStreetMap's free geocoder (Nominatim). Its usage policy asks apps to
// identify themselves; browsers don't allow setting User-Agent, so only send
// it on mobile/desktop.
Map<String, String> get _nominatimHeaders => kIsWeb ? {} : {'User-Agent': '$_userAgentPackage (chat location picker)'};

Future<String> _reverseGeocode(LatLng p) async {
  try {
    final res = await http
        .get(
          Uri.parse('https://nominatim.openstreetmap.org/reverse?format=jsonv2&zoom=18'
              '&lat=${p.latitude}&lon=${p.longitude}'),
          headers: _nominatimHeaders,
        )
        .timeout(const Duration(seconds: 10));
    if (res.statusCode != 200) return '';
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    return (body['display_name'] ?? '').toString();
  } catch (_) {
    return '';
  }
}

Future<List<Map<String, dynamic>>> _searchPlaces(String query) async {
  try {
    final res = await http
        .get(
          Uri.parse('https://nominatim.openstreetmap.org/search?format=jsonv2&limit=6&countrycodes=my'
              '&q=${Uri.encodeQueryComponent(query)}'),
          headers: _nominatimHeaders,
        )
        .timeout(const Duration(seconds: 10));
    if (res.statusCode != 200) return [];
    final list = jsonDecode(res.body);
    return list is List ? list.whereType<Map<String, dynamic>>().toList() : [];
  } catch (_) {
    return [];
  }
}

/// Full-screen map: drag the map under the centre pin, then send that spot.
/// Pops with a [PickedLocation], or null if cancelled.
class LocationPickerScreen extends StatefulWidget {
  const LocationPickerScreen({
    super.key,
    this.title = 'Send location',
    this.confirmLabel = 'Send pinned location',
    this.currentLocationLabel = 'Send your current location',
  });

  /// Wording, so the picker can be reused outside chat (e.g. a pickup point).
  final String title;
  final String confirmLabel;
  final String currentLocationLabel;

  @override
  State<LocationPickerScreen> createState() => _LocationPickerScreenState();
}

class _LocationPickerScreenState extends State<LocationPickerScreen> {
  final MapController _map = MapController();
  final TextEditingController _searchCtrl = TextEditingController();

  LatLng _center = _defaultCenter;
  String _address = '';
  bool _isResolving = false;
  bool _isLocating = false;
  bool _isSendingCurrent = false;
  // Last GPS fix from the device, shown as a blue dot and sendable directly.
  Position? _myPosition;
  Timer? _debounce;
  int _lookupId = 0;

  List<Map<String, dynamic>> _results = [];
  bool _isSearching = false;

  @override
  void initState() {
    super.initState();
    _resolveAddress();
    // Jump to the device location once the map has been laid out.
    WidgetsBinding.instance.addPostFrameCallback((_) => _goToMyLocation(silent: true));
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _onMapMoved(MapCamera camera, bool hasGesture) {
    _center = camera.center;
    if (hasGesture && _results.isNotEmpty) setState(() => _results = []);
    // Look up the address once the map stops moving.
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 700), _resolveAddress);
    if (!_isResolving) setState(() => _isResolving = true);
  }

  Future<void> _resolveAddress() async {
    final id = ++_lookupId;
    setState(() => _isResolving = true);
    final address = await _reverseGeocode(_center);
    if (!mounted || id != _lookupId) return; // a newer lookup is running
    setState(() {
      _address = address;
      _isResolving = false;
    });
  }

  /// Gets the device position, asking for permission if needed. Returns null
  /// (and shows why, unless [silent]) when it isn't available.
  Future<Position?> _fetchMyPosition({bool silent = false}) async {
    String? problem;
    Position? pos;
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        problem = 'Turn on location services to use your current location.';
      } else {
        var permission = await Geolocator.checkPermission();
        if (permission == LocationPermission.denied) {
          permission = await Geolocator.requestPermission();
        }
        if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) {
          problem = 'Location permission was denied.';
        } else {
          pos = await Geolocator.getCurrentPosition(
            locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
          ).timeout(const Duration(seconds: 15));
        }
      }
    } catch (_) {
      problem = 'Could not get your current location.';
    }
    if (!mounted) return null;
    if (pos != null) setState(() => _myPosition = pos);
    if (problem != null && !silent) {
      showCenterNotice(context, SnackBar(content: Text(tr(problem))));
    }
    return pos;
  }

  Future<void> _goToMyLocation({bool silent = false}) async {
    setState(() => _isLocating = true);
    final pos = await _fetchMyPosition(silent: silent);
    if (!mounted) return;
    setState(() => _isLocating = false);
    if (pos != null) _map.move(LatLng(pos.latitude, pos.longitude), 17);
  }

  // Sends the device's GPS position as-is, regardless of where the pin is.
  Future<void> _sendCurrentLocation() async {
    setState(() => _isSendingCurrent = true);
    // Refresh the fix so we don't send a stale one.
    final pos = await _fetchMyPosition() ?? _myPosition;
    if (!mounted) return;
    if (pos == null) {
      setState(() => _isSendingCurrent = false);
      return;
    }
    final point = LatLng(pos.latitude, pos.longitude);
    final label = await _reverseGeocode(point);
    if (!mounted) return;
    Navigator.pop(context, PickedLocation(lat: point.latitude, lng: point.longitude, label: label));
  }

  Future<void> _search(String query) async {
    final q = query.trim();
    if (q.isEmpty) return;
    FocusScope.of(context).unfocus();
    setState(() => _isSearching = true);
    final results = await _searchPlaces(q);
    if (!mounted) return;
    setState(() {
      _results = results;
      _isSearching = false;
    });
    if (results.isEmpty) {
      showCenterNotice(context, SnackBar(content: Text(tr('No places found.'))));
    }
  }

  void _pickResult(Map<String, dynamic> r) {
    final lat = double.tryParse(r['lat']?.toString() ?? '');
    final lon = double.tryParse(r['lon']?.toString() ?? '');
    if (lat == null || lon == null) return;
    setState(() => _results = []);
    _map.move(LatLng(lat, lon), 17);
  }

  void _send() {
    Navigator.pop(
      context,
      PickedLocation(lat: _center.latitude, lng: _center.longitude, label: _address),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFFC4EFBD),
        surfaceTintColor: const Color(0xFFC4EFBD),
        foregroundColor: const Color(0xFF0F172A),
        title: Text(tr(widget.title), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
      ),
      body: Stack(
        children: [
          FlutterMap(
            mapController: _map,
            options: MapOptions(
              initialCenter: _defaultCenter,
              initialZoom: 14,
              onPositionChanged: _onMapMoved,
              onTap: (_, point) => _map.move(point, _map.camera.zoom),
            ),
            children: [
              TileLayer(urlTemplate: _osmTiles, userAgentPackageName: _userAgentPackage),
              if (_myPosition != null) ...[
                CircleLayer(
                  circles: [
                    CircleMarker(
                      point: LatLng(_myPosition!.latitude, _myPosition!.longitude),
                      radius: _myPosition!.accuracy,
                      useRadiusInMeter: true,
                      color: const Color(0x222196F3),
                      borderColor: const Color(0x552196F3),
                      borderStrokeWidth: 1,
                    ),
                  ],
                ),
                MarkerLayer(
                  markers: [
                    Marker(
                      point: LatLng(_myPosition!.latitude, _myPosition!.longitude),
                      width: 18,
                      height: 18,
                      child: Container(
                        decoration: BoxDecoration(
                          color: const Color(0xFF2196F3),
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 3),
                          boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 4)],
                        ),
                      ),
                    ),
                  ],
                ),
              ],
              SimpleAttributionWidget(source: Text(tr('OpenStreetMap contributors'))),
            ],
          ),

          // Fixed pin in the middle: the map moves underneath it.
          const IgnorePointer(
            child: Center(
              child: Padding(
                padding: EdgeInsets.only(bottom: 40),
                child: Icon(Icons.location_pin, size: 48, color: Colors.red),
              ),
            ),
          ),

          // Search box + results
          Positioned(
            top: 12,
            left: 12,
            right: 12,
            child: Column(
              children: [
                Material(
                  elevation: 3,
                  borderRadius: BorderRadius.circular(12),
                  child: TextField(
                    controller: _searchCtrl,
                    textInputAction: TextInputAction.search,
                    onSubmitted: _search,
                    decoration: InputDecoration(
                      hintText: tr('Search a place in Malaysia'),
                      prefixIcon: const Icon(LucideIcons.search, size: 18),
                      suffixIcon: _isSearching
                          ? const Padding(
                              padding: EdgeInsets.all(12),
                              child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                            )
                          : IconButton(
                              icon: const Icon(LucideIcons.arrowRight, size: 18),
                              onPressed: () => _search(_searchCtrl.text),
                            ),
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                  ),
                ),
                if (_results.isNotEmpty)
                  Material(
                    elevation: 3,
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      margin: const EdgeInsets.only(top: 6),
                      constraints: const BoxConstraints(maxHeight: 260),
                      child: ListView.separated(
                        shrinkWrap: true,
                        padding: EdgeInsets.zero,
                        itemCount: _results.length,
                        separatorBuilder: (_, _) => const Divider(height: 1),
                        itemBuilder: (context, i) => ListTile(
                          dense: true,
                          leading: const Icon(LucideIcons.mapPin, size: 18, color: _green),
                          title: Text(
                            tr((_results[i]['display_name'] ?? '').toString()),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12.5),
                          ),
                          onTap: () => _pickResult(_results[i]),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),

          // My-location button
          Positioned(
            right: 12,
            bottom: 240,
            child: FloatingActionButton.small(
              heroTag: 'my-location',
              backgroundColor: Colors.white,
              foregroundColor: _green,
              onPressed: _isLocating ? null : () => _goToMyLocation(),
              child: _isLocating
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(LucideIcons.locateFixed),
            ),
          ),

          // Selected address + send
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: SafeArea(
              top: false,
              child: Container(
                margin: const EdgeInsets.all(12),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: const [BoxShadow(color: Color(0x22000000), blurRadius: 10, offset: Offset(0, 2))],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Send the device's GPS position directly.
                    InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: _isSendingCurrent ? null : _sendCurrentLocation,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(
                          children: [
                            Container(
                              width: 36,
                              height: 36,
                              decoration: const BoxDecoration(color: Color(0xFFE3F2FD), shape: BoxShape.circle),
                              child: _isSendingCurrent
                                  ? const Padding(
                                      padding: EdgeInsets.all(10),
                                      child: CircularProgressIndicator(strokeWidth: 2),
                                    )
                                  : const Icon(LucideIcons.locateFixed, size: 18, color: Color(0xFF2196F3)),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    tr(widget.currentLocationLabel),
                                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Color(0xFF0F172A)),
                                  ),
                                  Text(
                                    tr(_myPosition != null
                                        ? trf('Accurate to {0} m', [_myPosition!.accuracy.round()])
                                        : 'Uses your device GPS'),
                                    style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const Divider(height: 20),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(LucideIcons.mapPin, color: Colors.red, size: 20),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            tr(_isResolving
                                ? 'Finding address...'
                                : (_address.isNotEmpty ? _address : 'Pinned location')),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 13, color: Color(0xFF0F172A)),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _green,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      onPressed: _send,
                      icon: const Icon(LucideIcons.send, size: 16),
                      label: Text(tr(widget.confirmLabel), style: const TextStyle(fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Small non-interactive map preview used inside a chat bubble.
class LocationPreview extends StatelessWidget {
  final double lat;
  final double lng;
  final double width;
  final double height;

  const LocationPreview({
    super.key,
    required this.lat,
    required this.lng,
    this.width = 230,
    this.height = 130,
  });

  @override
  Widget build(BuildContext context) {
    final point = LatLng(lat, lng);
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: SizedBox(
        width: width,
        height: height,
        child: IgnorePointer(
          child: FlutterMap(
            options: MapOptions(
              initialCenter: point,
              initialZoom: 15,
              interactionOptions: const InteractionOptions(flags: InteractiveFlag.none),
            ),
            children: [
              TileLayer(urlTemplate: _osmTiles, userAgentPackageName: _userAgentPackage),
              MarkerLayer(
                markers: [
                  Marker(
                    point: point,
                    width: 36,
                    height: 36,
                    alignment: Alignment.topCenter,
                    child: const Icon(Icons.location_pin, color: Colors.red, size: 36),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
