class LocationHierarchy {
  // Hierarchy: parent -> direct children (normalized lowercased)
  // This is the ONLY place to add new locations. No filtering code needs to change.
  static const Map<String, List<String>> _children = {
    'tanzania': ['dar es salaam', 'arusha', 'dodoma', 'mwanza'],
    'dar es salaam': ['kawe', 'ubungo', 'kinondoni', 'masaki', 'mikocheni', 'kariakoo', 'sinza'],
    'kinondoni': ['kawe', 'masaki', 'mikocheni'], // Kawe is under Kinondoni
    'arusha': [],
    'dodoma': [],
    'mwanza': [],
    'kawe': [],
    'ubungo': [],
    'masaki': [],
    'mikocheni': [],
    'kariakoo': [],
    'sinza': [],
  };

  // Flat list for selector (order matters for UI)
  static const List<String> selectableLocations = [
    'All',
    'Tanzania',
    'Dar es Salaam',
    'Kinondoni',
    'Kawe',
    'Ubungo',
    'Masaki',
    'Mikocheni',
    'Kariakoo',
    'Sinza',
    'Arusha',
    'Dodoma',
    'Mwanza',
  ];

  // Optional geographic bounds for lat/lng filtering (approx)
  static const Map<String, Map<String, double>> _bounds = {
    'tanzania': {'minLat': -12.0, 'maxLat': -1.0, 'minLng': 29.0, 'maxLng': 41.0},
    'dar es salaam': {'minLat': -6.95, 'maxLat': -6.4, 'minLng': 39.0, 'maxLng': 39.6},
    'kawe': {'minLat': -6.80, 'maxLat': -6.65, 'minLng': 39.15, 'maxLng': 39.30},
    'ubungo': {'minLat': -6.85, 'maxLat': -6.75, 'minLng': 39.15, 'maxLng': 39.25},
    'kinondoni': {'minLat': -6.85, 'maxLat': -6.70, 'minLng': 39.20, 'maxLng': 39.30},
    'masaki': {'minLat': -6.80, 'maxLat': -6.75, 'minLng': 39.25, 'maxLng': 39.30},
    'mikocheni': {'minLat': -6.78, 'maxLat': -6.72, 'minLng': 39.22, 'maxLng': 39.28},
    'kariakoo': {'minLat': -6.83, 'maxLat': -6.80, 'minLng': 39.26, 'maxLng': 39.28},
    'sinza': {'minLat': -6.78, 'maxLat': -6.75, 'minLng': 39.20, 'maxLng': 39.26},
    'arusha': {'minLat': -3.45, 'maxLat': -3.30, 'minLng': 36.65, 'maxLng': 36.75},
    'dodoma': {'minLat': -6.20, 'maxLat': -6.10, 'minLng': 35.70, 'maxLng': 35.80},
    'mwanza': {'minLat': -2.60, 'maxLat': -2.45, 'minLng': 32.85, 'maxLng': 32.95},
  };

  static String _normalize(String s) => s.trim().toLowerCase();

  /// Returns selected + all descendants recursively
  static Set<String> getDescendants(String selected) {
    final norm = _normalize(selected);
    if (norm == 'all') return {};
    final result = <String>{norm};
    final queue = <String>[norm];
    while (queue.isNotEmpty) {
      final cur = queue.removeAt(0);
      final children = _children[cur] ?? [];
      for (final child in children) {
        if (result.add(child)) queue.add(child);
      }
    }
    return result;
  }

  /// For Supabase OR filter: list of values to match with ilike
  static List<String> getFilterValues(String selected) {
    if (_normalize(selected) == 'all') return [];
    return getDescendants(selected).toList();
  }

  /// Check if product/business location string matches selected hierarchy
  /// - productLocation: raw location string from DB (e.g. "Kawe, Dar es Salaam")
  /// - selected: selector value (e.g. "Dar es Salaam")
  static bool matches(String? productLocation, String selected) {
    if (_normalize(selected) == 'all') return true;
    if (productLocation == null || productLocation.trim().isEmpty) return false;
    final locLower = productLocation.toLowerCase();
    final allowed = getDescendants(selected);
    for (final token in allowed) {
      // Use word-aware contains: split by comma and trim, or direct substring with boundaries
      // For robustness, check if token appears as substring
      if (locLower.contains(token)) return true;
    }
    return false;
  }

  /// Geographic check for lat/lng (if location string missing but coords exist)
  static bool matchesCoords(double? lat, double? lng, String selected) {
    if (_normalize(selected) == 'all') return true;
    if (lat == null || lng == null) return false;
    final norm = _normalize(selected);
    final bounds = _bounds[norm];
    if (bounds == null) return false;
    return lat >= bounds['minLat']! && lat <= bounds['maxLat']! && lng >= bounds['minLng']! && lng <= bounds['maxLng']!;
  }

  /// Display name for selector (capitalized)
  static String displayName(String raw) => raw;
}
