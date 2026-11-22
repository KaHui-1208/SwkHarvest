// Sarawak divisions, shared by listings, requests, profiles and addresses.

/// The 12 divisions of Sarawak, as saved in listing / request locations.
const List<String> kSarawakDivisions = [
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
];

/// Matches a saved location like "Kuching", "Kuching Division" or
/// "Bario / Limbang Division" to one of [kSarawakDivisions]; null if none.
String? matchSarawakDivision(String? location) {
  final loc = (location ?? '').toLowerCase();
  if (loc.isEmpty) return null;
  for (final div in kSarawakDivisions) {
    if (loc.contains(div.replaceAll(' Division', '').toLowerCase())) return div;
  }
  return null;
}
